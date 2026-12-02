
//
//  AudioVolumeManager.swift
//  MultiAudio
//

import Foundation
import CoreAudio


// MARK: - Audio Volume Errors

enum AudioVolumeError: LocalizedError {

    case volumeNotSupported(AudioDeviceID)
    case coreAudioError(String, OSStatus)

    var errorDescription: String? {

        switch self {

        case .volumeNotSupported(let id):
            return "Volume control is not supported for device \(id)."

        case .coreAudioError(let operation, let status):
            return "\(operation) failed. OSStatus: \(status)"

        }

    } // End of errorDescription

} // End of AudioVolumeError enum


// MARK: - Audio Volume Manager

class AudioVolumeManager {

    // MARK: - Volume Property Address

    private func volumeAddress(
        element: AudioObjectPropertyElement
    ) -> AudioObjectPropertyAddress {

        return AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: element
        )

    } // End of volumeAddress()


    // MARK: - Check Writable Volume Property

    private func isVolumeWritable(
        deviceID: AudioDeviceID,
        element: AudioObjectPropertyElement
    ) -> Bool {

        var address = volumeAddress(element: element)

        guard AudioObjectHasProperty(
            deviceID,
            &address
        ) else {
            return false
        }

        var isSettable: DarwinBoolean = false

        let status = AudioObjectIsPropertySettable(
            deviceID,
            &address,
            &isSettable
        )

        return status == noErr && isSettable.boolValue

    } // End of isVolumeWritable()


    // MARK: - Retrieve Writable Volume Elements

    private func getVolumeElements(
        deviceID: AudioDeviceID
    ) -> [AudioObjectPropertyElement] {

        // Prefer the device's master volume property

        if isVolumeWritable(
            deviceID: deviceID,
            element: kAudioObjectPropertyElementMain
        ) {
            return [kAudioObjectPropertyElementMain]
        }

        // Otherwise, check the left and right channels

        let channels: [AudioObjectPropertyElement] = [1, 2]

        return channels.filter {
            isVolumeWritable(
                deviceID: deviceID,
                element: $0
            )
        }

    } // End of getVolumeElements()


    // MARK: - Check Volume Support

    func supportsVolume(
        deviceID: AudioDeviceID
    ) -> Bool {

        return !getVolumeElements(
            deviceID: deviceID
        ).isEmpty

    } // End of supportsVolume()


    // MARK: - Read Channel Volume

    private func readVolume(
        deviceID: AudioDeviceID,
        element: AudioObjectPropertyElement
    ) throws -> Float32 {

        var address = volumeAddress(element: element)

        var volume: Float32 = 0

        var size = UInt32(
            MemoryLayout<Float32>.size
        )

        let status = AudioObjectGetPropertyData(
            deviceID,
            &address,
            0,
            nil,
            &size,
            &volume
        )

        guard status == noErr else {

            throw AudioVolumeError.coreAudioError(
                "Read volume",
                status
            )

        }

        return volume

    } // End of readVolume()


    // MARK: - Get Device Volume

    func getVolume(
        deviceID: AudioDeviceID
    ) throws -> Float32 {

        let elements = getVolumeElements(
            deviceID: deviceID
        )

        guard !elements.isEmpty else {

            throw AudioVolumeError.volumeNotSupported(
                deviceID
            )

        }

        let volumes = try elements.map {
            try readVolume(
                deviceID: deviceID,
                element: $0
            )
        }

        // Average the volume of available channels

        return volumes.reduce(0, +) /
            Float32(volumes.count)

    } // End of getVolume()


    // MARK: - Write Channel Volume

    private func writeVolume(
        deviceID: AudioDeviceID,
        element: AudioObjectPropertyElement,
        volume: Float32
    ) throws {

        var address = volumeAddress(element: element)

        // Core Audio expects a value between 0 and 1

        var safeVolume = min(max(volume, 0), 1)

        let size = UInt32(
            MemoryLayout<Float32>.size
        )

        let status = AudioObjectSetPropertyData(
            deviceID,
            &address,
            0,
            nil,
            size,
            &safeVolume
        )

        guard status == noErr else {

            throw AudioVolumeError.coreAudioError(
                "Set volume",
                status
            )

        }

    } // End of writeVolume()


    // MARK: - Set Device Volume

    func setVolume(
        deviceID: AudioDeviceID,
        volume: Float32
    ) throws {

        let elements = getVolumeElements(
            deviceID: deviceID
        )

        guard !elements.isEmpty else {

            throw AudioVolumeError.volumeNotSupported(
                deviceID
            )

        }

        for element in elements {

            try writeVolume(
                deviceID: deviceID,
                element: element,
                volume: volume
            )

        }

    } // End of setVolume()

} // End of AudioVolumeManager class
