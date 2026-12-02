
//
//  ContentView.swift
//  MultiAudio
//

import SwiftUI
import CoreAudio


// MARK: - Content View

struct ContentView: View {

    // MARK: - Managers

    @State private var audioManager = AudioDeviceManager()

    private let volumeManager = AudioVolumeManager()


    // MARK: - Device State

    @State private var devices: [AudioDevice] = []

    @State private var selectedDevices: Set<AudioDeviceID> = []

    @State private var isMultiAudioActive = false

    @State private var errorMessage: String?


    // MARK: - Volume State

    @State private var deviceVolumes: [AudioDeviceID: Double] = [:]

    @State private var supportedVolumeDevices: Set<AudioDeviceID> = []

    @State private var masterVolume: Double = 0


    // MARK: - Controllable Selected Devices

    private var controllableSelectedDevices: Set<AudioDeviceID> {

        return selectedDevices.intersection(
            supportedVolumeDevices
        )

    } // End of controllableSelectedDevices


    // MARK: - Main View

    var body: some View {

        VStack(alignment: .leading, spacing: 16) {

            headerView

            Divider()

            if isMultiAudioActive {

                masterVolumeView

                Divider()

            }

            deviceListView

            Divider()

            footerView

        }
        .padding()
        .frame(minWidth: 450, minHeight: 450)
        .onAppear {
            loadDevices()
        }
        .alert(
            "MultiAudio Error",
            isPresented: Binding(
                get: { errorMessage != nil },
                set: {
                    if !$0 {
                        errorMessage = nil
                    }
                }
            )
        ) {

            Button("OK", role: .cancel) {
                errorMessage = nil
            }

        } message: {

            Text(errorMessage ?? "")

        }

    } // End of body


    // MARK: - Header View

    private var headerView: some View {

        HStack {

            Text("MultiAudio")
                .font(.title2)
                .bold()

            if isMultiAudioActive {

                Circle()
                    .fill(.green)
                    .frame(width: 8, height: 8)

                Text("Active")
                    .font(.caption)
                    .foregroundStyle(.green)

            }

            Spacer()

            Button("Refresh") {
                loadDevices()
            }

        }

    } // End of headerView


    // MARK: - Master Volume View

    private var masterVolumeView: some View {

        VStack(alignment: .leading, spacing: 10) {

            Text("Master Volume")
                .font(.headline)

            HStack(spacing: 12) {

                Button {

                    setMasterVolume(0)

                } label: {

                    Image(systemName: "speaker.slash.fill")

                }
                .buttonStyle(.plain)
                .help("Mute controllable devices")
                .disabled(controllableSelectedDevices.isEmpty)

                Slider(
                    value: Binding(
                        get: { masterVolume },
                        set: { newValue in
                            setMasterVolume(newValue)
                        }
                    ),
                    in: 0...1
                )
                .disabled(controllableSelectedDevices.isEmpty)

                Image(systemName: "speaker.wave.3.fill")

                Text("\(Int(masterVolume * 100))%")
                    .monospacedDigit()
                    .frame(width: 45, alignment: .trailing)

            }

            if controllableSelectedDevices.count <
                selectedDevices.count {

                Text("Some devices do not support volume control.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

            }

        }

    } // End of masterVolumeView


    // MARK: - Device List View

    private var deviceListView: some View {

        VStack(alignment: .leading, spacing: 8) {

            Text("Available Output Devices")
                .font(.headline)

            List(devices) { device in

                deviceRow(device: device)

            }

        }

    } // End of deviceListView


    // MARK: - Individual Device Row

    private func deviceRow(
        device: AudioDevice
    ) -> some View {

        VStack(alignment: .leading, spacing: 10) {

            HStack(spacing: 12) {

                Image(systemName: device.type.icon)
                    .font(.title2)
                    .frame(width: 32)

                VStack(alignment: .leading, spacing: 4) {

                    Text(device.name)

                    Text(device.type.rawValue)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                }

                Spacer()

                Toggle(
                    "",
                    isOn: Binding(
                        get: {
                            selectedDevices.contains(device.id)
                        },
                        set: { isSelected in

                            toggleDevice(
                                device.id,
                                isSelected: isSelected
                            )

                        }
                    )
                )
                .toggleStyle(.checkbox)
                .labelsHidden()
                .disabled(
                    !device.isSelectable || isMultiAudioActive
                )

            }

            // Show volume controls for selected devices

            if selectedDevices.contains(device.id) {

                deviceVolumeView(device: device)

            }

        }
        .padding(.vertical, 6)

    } // End of deviceRow()


    // MARK: - Individual Device Volume View

    private func deviceVolumeView(
        device: AudioDevice
    ) -> some View {

        HStack(spacing: 12) {

            if supportedVolumeDevices.contains(device.id) {

                Image(systemName: "speaker.wave.2")
                    .foregroundStyle(.secondary)

                Slider(
                    value: Binding(
                        get: {
                            deviceVolumes[device.id] ?? 0
                        },
                        set: { newValue in

                            setDeviceVolume(
                                deviceID: device.id,
                                volume: newValue
                            )

                        }
                    ),
                    in: 0...1
                )

                Text(
                    "\(Int((deviceVolumes[device.id] ?? 0) * 100))%"
                )
                .monospacedDigit()
                .font(.caption)
                .frame(width: 45, alignment: .trailing)

            } else {

                Image(systemName: "speaker.slash")
                    .foregroundStyle(.secondary)

                Text("Hardware volume control unavailable")
                    .font(.caption)
                    .foregroundStyle(.secondary)

            }

        }
        .padding(.leading, 44)

    } // End of deviceVolumeView()


    // MARK: - Footer View

    private var footerView: some View {

        HStack {

            Text("\(selectedDevices.count) devices selected")
                .font(.caption)
                .foregroundStyle(.secondary)

            Spacer()

            Button(
                isMultiAudioActive
                    ? "Disable MultiAudio"
                    : "Enable MultiAudio"
            ) {

                toggleMultiAudio()

            }
            .buttonStyle(.borderedProminent)
            .tint(
                isMultiAudioActive
                    ? Color.red
                    : Color.accentColor
            )
            .disabled(
                !isMultiAudioActive &&
                selectedDevices.count < 2
            )

        }

    } // End of footerView


    // MARK: - Load Available Devices

    private func loadDevices() {

        devices = audioManager.getOutputDevices()

        let availableIDs = Set(
            devices
                .filter { $0.isSelectable }
                .map { $0.id }
        )

        selectedDevices.formIntersection(availableIDs)

        loadDeviceVolumes()

    } // End of loadDevices()


    // MARK: - Load Device Volumes

    private func loadDeviceVolumes() {

        supportedVolumeDevices.removeAll()

        deviceVolumes.removeAll()

        for device in devices where device.isSelectable {

            guard volumeManager.supportsVolume(
                deviceID: device.id
            ) else {
                continue
            }

            do {

                let volume = try volumeManager.getVolume(
                    deviceID: device.id
                )

                supportedVolumeDevices.insert(device.id)

                deviceVolumes[device.id] = Double(volume)

            } catch {

                print(
                    "Unable to read volume for \(device.name): \(error)"
                )

            }

        }

        updateMasterVolume()

    } // End of loadDeviceVolumes()


    // MARK: - Toggle Device Selection

    private func toggleDevice(
        _ id: AudioDeviceID,
        isSelected: Bool
    ) {

        if isSelected {

            selectedDevices.insert(id)

        } else {

            selectedDevices.remove(id)

        }

        updateMasterVolume()

    } // End of toggleDevice()


    // MARK: - Set Individual Device Volume

    private func setDeviceVolume(
        deviceID: AudioDeviceID,
        volume: Double
    ) {

        guard supportedVolumeDevices.contains(
            deviceID
        ) else {
            return
        }

        do {

            try volumeManager.setVolume(
                deviceID: deviceID,
                volume: Float32(volume)
            )

            deviceVolumes[deviceID] = volume

            updateMasterVolume()

        } catch {

            errorMessage = error.localizedDescription

            loadDeviceVolumes()

        }

    } // End of setDeviceVolume()


    // MARK: - Set Master Volume

    private func setMasterVolume(
        _ volume: Double
    ) {

        var failedDevices: [String] = []

        // Apply the same volume to all controllable
        // selected devices

        for deviceID in controllableSelectedDevices {

            do {

                try volumeManager.setVolume(
                    deviceID: deviceID,
                    volume: Float32(volume)
                )

                deviceVolumes[deviceID] = volume

            } catch {

                let deviceName = devices.first {
                    $0.id == deviceID
                }?.name ?? "Unknown Device"

                failedDevices.append(deviceName)

            }

        }

        updateMasterVolume()

        if !failedDevices.isEmpty {

            errorMessage =
                "Could not change volume for: " +
                failedDevices.joined(separator: ", ")

            loadDeviceVolumes()

        }

    } // End of setMasterVolume()


    // MARK: - Calculate Master Volume

    private func updateMasterVolume() {

        let volumes = controllableSelectedDevices.compactMap {
            deviceVolumes[$0]
        }

        guard !volumes.isEmpty else {

            masterVolume = 0

            return

        }

        masterVolume = volumes.reduce(0, +) /
            Double(volumes.count)

    } // End of updateMasterVolume()


    // MARK: - Enable or Disable MultiAudio

    private func toggleMultiAudio() {

        do {

            if isMultiAudioActive {

                try audioManager.disableMultiAudio()

            } else {

                let orderedDeviceIDs = devices
                    .filter {
                        selectedDevices.contains($0.id)
                    }
                    .map { $0.id }

                try audioManager.enableMultiAudio(
                    deviceIDs: orderedDeviceIDs
                )

            }

        } catch {

            errorMessage = error.localizedDescription

        }

        isMultiAudioActive = audioManager.isActive

        loadDevices()

    } // End of toggleMultiAudio()

} // End of ContentView struct


// MARK: - Preview

#Preview {
    ContentView()
} // End of Preview
