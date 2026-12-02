import SwiftUI

struct WheelPane: View {
    @Environment(DeviceManager.self) private var device

    var body: some View {
        PaneForm {
            Section {
                HStack(spacing: 10) {
                    ForEach(ScrollMode.allCases) { mode in
                        ChoiceTile(title: mode.label, symbol: mode.symbol, detail: mode.detail,
                                   selected: device.scrollMode == mode) { device.setScrollMode(mode) }
                            .disabled(device.disabledModes.contains(mode))
                    }
                }
                .padding(.vertical, 2)
            } header: {
                Text("Scroll Mode")
            }

            Section {
                ForEach(ScrollMode.allCases) { mode in
                    let included = !device.disabledModes.contains(mode)
                    Toggle(mode.label, isOn: Binding(get: { included }, set: { device.setModeDisabled(mode, !$0) }))
                        .disabled(included && device.disabledModes.count >= ScrollMode.allCases.count - 1)
                }
            } header: {
                Text("Mode Button")
            } footer: {
                Text("The button behind the wheel cycles through the modes turned on here.")
            }

            Section {
                Toggle("Scroll acceleration", isOn: Binding(get: { device.scrollAcceleration },
                                                             set: { device.setScrollAcceleration($0) }))
                LevelSlider(title: "Strength", value: device.accelerationLevel,
                            onCommit: { device.setAccelerationLevel($0) })
                    .disabled(!device.scrollAcceleration)
            } footer: {
                Text("Scrolling faster moves further, so long pages take fewer flicks.")
            }

            Section {
                Toggle("Smart-Reel", isOn: Binding(get: { device.smartReel }, set: { device.setSmartReel($0) }))
                LevelSlider(title: "Sensitivity", value: device.smartReelLevel,
                            onCommit: { device.setSmartReelLevel($0) })
                    .disabled(!device.smartReel)
            } footer: {
                Text("Switches from tactile to free-spin automatically when you flick the wheel hard.")
            }
        }
    }
}

/// 5-step (0–4) slider that only writes to the mouse when the user lets go.
struct LevelSlider: View {
    let title: String
    let value: Int
    let onCommit: (Int) -> Void
    @State private var local: Double = 0

    var body: some View {
        LabeledContent(title) {
            Slider(value: $local, in: 0...4, step: 1) {
                EmptyView()
            } minimumValueLabel: {
                Text("Low").font(.caption).foregroundStyle(.secondary)
            } maximumValueLabel: {
                Text("High").font(.caption).foregroundStyle(.secondary)
            } onEditingChanged: { editing in
                if !editing, Int(local) != value { onCommit(Int(local)) }
            }
            .frame(maxWidth: 260)
        }
        .onAppear { local = Double(value) }
        .onChange(of: value) { _, v in local = Double(v) }
    }
}
