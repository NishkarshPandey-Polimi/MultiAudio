
//
//  AudioDeviceManager.swift
//  MultiAudio
//

import Foundation
import CoreAudio


// MARK: - Audio Device Type

enum AudioDeviceType: String {

    case bluetooth = "Bluetooth"
    case builtIn = "Built-in"
    case usb = "USB"
    case virtual = "Virtual"
    case aggregate = "Aggregate"
    case unknown = "Unknown"

    var icon: String {

        switch self {

        case .bluetooth:
            return "headphones"

        case .builtIn:
            return "laptopcomputer"

        case .usb:
            return "cable.connector"

        case .virtual, .aggregate:
            return "waveform"

        case .unknown:
            return "speaker.wave.2"

        }

    } // End of icon

} // End of AudioDeviceType enum


// MARK: - Audio Device Model

struct AudioDevice: Identifiable {

    let id: AudioDeviceID
    let name: String
    let type: AudioDeviceType

    var isSelectable: Bool {
        type != .aggregate && type != .virtual
    } // End of isSelectable

} // End of AudioDevice struct


// MARK: - Audio Device Errors

enum AudioDeviceError: LocalizedError {

    case insufficientDevices
    case deviceUIDUnavailable(AudioDeviceID)
    case coreAudioError(String, OSStatus)
    case alreadyActive

    var errorDescription: String? {

        switch self {

        case .insufficientDevices:
            return "Select at least two audio devices."

        case .deviceUIDUnavailable(let id):
            return "Could not retrieve UID for device \(id)."

        case .coreAudioError(let operation, let status):
            return "\(operation) failed. OSStatus: \(status)"

        case .alreadyActive:
            return "MultiAudio is already active."

        }

    } // End of errorDescription

} // End of AudioDeviceError enum


// MARK: - Audio Device Manager

class AudioDeviceManager {

    // MARK: - Properties

    private var aggregateDeviceID: AudioDeviceID?
    private var originalOutputDeviceID: AudioDeviceID?

    private let aggregateDeviceUID =
        "com.personal.multiaudio.\(UUID().uuidString)"

    var isActive: Bool {
        aggregateDeviceID != nil
    } // End of isActive


    // MARK: - Retrieve Output Devices

    func getOutputDevices() -> [AudioDevice] {

        var propertyAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var dataSize: UInt32 = 0

        let status = AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject),
            &propertyAddress,
            0,
            nil,
            &dataSize
        )

        guard status == noErr else {
            return []
        }

        let deviceCount = Int(dataSize) /
            MemoryLayout<AudioDeviceID>.size

        guard deviceCount > 0 else {
            return []
        }

        var deviceIDs = [AudioDeviceID](
            repeating: 0,
            count: deviceCount
        )

        let result = deviceIDs.withUnsafeMutableBufferPointer {
            buffer in

            AudioObjectGetPropertyData(
                AudioObjectID(kAudioObjectSystemObject),
                &propertyAddress,
                0,
                nil,
                &dataSize,
                buffer.baseAddress!
            )
        }

        guard result == noErr else {
            return []
        }

        return deviceIDs
            .filter { hasOutput(deviceID: $0) }
            .map {
                AudioDevice(
                    id: $0,
                    name: getDeviceName(deviceID: $0),
                    type: getDeviceType(deviceID: $0)
                )
            }

    } // End of getOutputDevices()


    // MARK: - Check Output Capability

    private func hasOutput(
        deviceID: AudioDeviceID
    ) -> Bool {

        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )

        var size: UInt32 = 0

        let status = AudioObjectGetPropertyDataSize(
            deviceID,
            &address,
            0,
            nil,
            &size
        )

        return status == noErr && size > 0

    } // End of hasOutput()


    // MARK: - Retrieve Device Name

    private func getDeviceName(
        deviceID: AudioDeviceID
    ) -> String {

        var address = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var name: CFString = "" as CFString
        var size = UInt32(MemoryLayout<CFString>.size)

        let status = withUnsafeMutablePointer(to: &name) {
            pointer in

            AudioObjectGetPropertyData(
                deviceID,
                &address,
                0,
                nil,
                &size,
                pointer
            )
        }

        return status == noErr
            ? name as String
            : "Unknown Device"

    } // End of getDeviceName()


    // MARK: - Retrieve Device UID

    private func getDeviceUID(
        deviceID: AudioDeviceID
    ) throws -> String {

        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceUID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var uid: CFString = "" as CFString
        var size = UInt32(MemoryLayout<CFString>.size)

        let status = withUnsafeMutablePointer(to: &uid) {
            pointer in

            AudioObjectGetPropertyData(
                deviceID,
                &address,
                0,
                nil,
                &size,
                pointer
            )
        }

        guard status == noErr else {
            throw AudioDeviceError.deviceUIDUnavailable(
                deviceID
            )
        }

        return uid as String

    } // End of getDeviceUID()


    // MARK: - Retrieve Device Type

    private func getDeviceType(
        deviceID: AudioDeviceID
    ) -> AudioDeviceType {

        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyTransportType,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var transportType: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)

        let status = AudioObjectGetPropertyData(
            deviceID,
            &address,
            0,
            nil,
            &size,
            &transportType
        )

        guard status == noErr else {
            return .unknown
        }

        switch transportType {

        case kAudioDeviceTransportTypeBluetooth,
             kAudioDeviceTransportTypeBluetoothLE:
            return .bluetooth

        case kAudioDeviceTransportTypeBuiltIn:
            return .builtIn

        case kAudioDeviceTransportTypeUSB:
            return .usb

        case kAudioDeviceTransportTypeVirtual:
            return .virtual

        case kAudioDeviceTransportTypeAggregate:
            return .aggregate

        default:
            return .unknown

        }

    } // End of getDeviceType()


    // MARK: - Get Default Audio Output

    func getDefaultOutputDevice() throws -> AudioDeviceID {

        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var deviceID: AudioDeviceID = 0
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)

        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &deviceID
        )

        guard status == noErr else {

            throw AudioDeviceError.coreAudioError(
                "Get default output",
                status
            )

        }

        return deviceID

    } // End of getDefaultOutputDevice()


    // MARK: - Set Default Audio Output

    func setDefaultOutputDevice(
        _ deviceID: AudioDeviceID
    ) throws {

        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var id = deviceID
        let size = UInt32(MemoryLayout<AudioDeviceID>.size)

        let status = AudioObjectSetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            size,
            &id
        )

        guard status == noErr else {

            throw AudioDeviceError.coreAudioError(
                "Set default output",
                status
            )

        }

    } // End of setDefaultOutputDevice()


    // MARK: - Enable MultiAudio

    func enableMultiAudio(
        deviceIDs: [AudioDeviceID]
    ) throws {

        // Prevent creating multiple aggregate devices

        guard aggregateDeviceID == nil else {
            throw AudioDeviceError.alreadyActive
        }

        // Require at least two distinct devices

        guard Set(deviceIDs).count >= 2 else {
            throw AudioDeviceError.insufficientDevices
        }

        // Remember the current system output

        let originalID = try getDefaultOutputDevice()

        // Retrieve persistent device UIDs

        let deviceUIDs = try deviceIDs.map {
            try getDeviceUID(deviceID: $0)
        }

        // First device becomes the primary device

        let primaryDeviceUID = deviceUIDs[0]

        // Enable drift correction for secondary devices

        let subDevices: [[String: Any]] =
            deviceUIDs.enumerated().map { index, uid in

                [
                    kAudioSubDeviceUIDKey: uid,

                    kAudioSubDeviceDriftCompensationKey:
                        index == 0 ? 0 : 1
                ]

            }

        // Configure the Multi-Output Device

        let description: [String: Any] = [

            kAudioAggregateDeviceNameKey:
                "MultiAudio Output",

            kAudioAggregateDeviceUIDKey:
                aggregateDeviceUID,

            kAudioAggregateDeviceSubDeviceListKey:
                subDevices,

            kAudioAggregateDeviceMainSubDeviceKey:
                primaryDeviceUID,

            kAudioAggregateDeviceIsStackedKey:
                1,

            kAudioAggregateDeviceIsPrivateKey:
                0

        ]

        var newDeviceID: AudioDeviceID = 0

        // Create the virtual audio device

        let status = AudioHardwareCreateAggregateDevice(
            description as CFDictionary,
            &newDeviceID
        )

        guard status == noErr else {

            throw AudioDeviceError.coreAudioError(
                "Create multi-output device",
                status
            )

        }

        // Store the created device and original output

        aggregateDeviceID = newDeviceID
        originalOutputDeviceID = originalID

        // Switch macOS audio output to MultiAudio

        do {

            try setDefaultOutputDevice(newDeviceID)

        } catch {

            // Remove the aggregate device if switching fails

            let cleanupStatus =
                AudioHardwareDestroyAggregateDevice(
                    newDeviceID
                )

            if cleanupStatus == noErr {

                aggregateDeviceID = nil
                originalOutputDeviceID = nil

            }

            throw error

        }

    } // End of enableMultiAudio()


    // MARK: - Disable MultiAudio

    func disableMultiAudio() throws {

        guard let deviceID = aggregateDeviceID else {
            return
        }

        let availableDevices = getOutputDevices()

        // Restore the original output if still available

        if let originalID = originalOutputDeviceID,
           availableDevices.contains(
                where: { $0.id == originalID }
           ) {

            try setDefaultOutputDevice(originalID)

        } else if let fallback = availableDevices.first(
            where: { $0.type == .builtIn }
        ) {

            // Fall back to the MacBook speakers

            try setDefaultOutputDevice(fallback.id)

        }

        // Destroy the virtual MultiAudio device

        let status = AudioHardwareDestroyAggregateDevice(
            deviceID
        )

        guard status == noErr else {

            throw AudioDeviceError.coreAudioError(
                "Destroy multi-output device",
                status
            )

        }

        // Reset the manager state

        aggregateDeviceID = nil
        originalOutputDeviceID = nil

    } // End of disableMultiAudio()

} // End of AudioDeviceManager class
