import SwiftUI

struct LightingPane: View {
    @Environment(DeviceManager.self) private var device
    /// nil = edit all zones together.
    @State private var zone: LightingZone? = nil

    private var zones: [LightingZone] { zone.map { [$0] } ?? LightingZone.allCases }
    private var current: LightingEffect { device.effects[zones[0]] ?? LightingEffect() }

    var body: some View {
        ArtworkPane(caption: "Click a zone on the mouse to edit it on its own.") {
            LiveMouse(highlightedZone: zone, onTapZone: { z in zone = (zone == z ? nil : z) })
        } content: {
            Section {
                Picker("Zone", selection: $zone) {
                    Text("All").tag(LightingZone?.none)
                    ForEach(LightingZone.allCases) { Text($0.label).tag(Optional($0)) }
                }
                .pickerStyle(.segmented)
            }

            Section("Effect") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 8)], spacing: 8) {
                    ForEach(EffectKind.allCases) { kind in
                        ChoiceTile(title: kind.label, symbol: kind.symbol, multicolor: kind == .spectrum,
                                   selected: current.kind == kind) {
                            var e = current; e.kind = kind; e.rate = nil
                            device.setEffect(e, zones: zones)
                        }
                    }
                }
                .padding(.vertical, 2)
                if current.kind.usesColor {
                    LabeledContent("Color") {
                        HStack(spacing: 10) {
                            ColorSwatches(selected: current.color) { rgb in
                                var e = current; e.color = rgb; e.randomColor = false; device.setEffect(e, zones: zones)
                            }
                            ColorPicker("Color", selection: Binding(
                                get: { current.color.color },
                                set: { c in var e = current; e.color = RGB(c); e.randomColor = false; device.setEffect(e, zones: zones) }),
                                        supportsOpacity: false)
                                .labelsHidden()
                        }
                    }
                }
                if current.kind == .wave {
                    Picker("Direction", selection: Binding(
                        get: { current.reverse },
                        set: { r in var e = current; e.reverse = r; device.setEffect(e, zones: zones) })) {
                        Text("Front to back").tag(false)
                        Text("Back to front").tag(true)
                    }
                }
            }

            Section("Brightness") {
                HStack(spacing: 10) {
                    Image(systemName: "sun.min").foregroundStyle(.secondary)
                    Slider(value: Binding(get: { device.brightness }, set: { device.brightness = $0 }), in: 0...1) { editing in
                        if !editing { device.commitBrightness() }
                    }
                    Image(systemName: "sun.max").foregroundStyle(.secondary)
                    Text("\(Int((device.brightness * 100).rounded()))%")
                        .monospacedDigit().foregroundStyle(.secondary)
                        .frame(width: 40, alignment: .trailing)
                }
            }

            Section {
                Toggle("Dim when idle", isOn: Binding(
                    get: { device.smartDimming },
                    set: { device.setSmartDimming(on: $0, percent: device.smartDimPercent) }))
                Picker("Dim to", selection: Binding(
                    get: { device.smartDimPercent },
                    set: { device.setSmartDimming(on: device.smartDimming, percent: $0) })) {
                    Text("Off").tag(0); Text("25%").tag(25); Text("50%").tag(50)
                }
                .disabled(!device.smartDimming)
            } header: {
                Text("Battery Saving")
            } footer: {
                Text("Lighting dims while the mouse sits still, saving battery.")
            }
        }
        .animation(.snappy, value: current.kind)
    }
}

private struct ColorSwatches: View {
    var selected: RGB? = nil
    let onPick: (RGB) -> Void
    private let swatches: [RGB] = [
        .razerGreen, RGB(r: 255, g: 255, b: 255), RGB(r: 255, g: 40, b: 40), RGB(r: 255, g: 140, b: 0),
        RGB(r: 255, g: 220, b: 0), RGB(r: 0, g: 200, b: 255), RGB(r: 40, g: 90, b: 255), RGB(r: 170, g: 60, b: 255),
        RGB(r: 255, g: 60, b: 180)
    ]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(swatches.enumerated()), id: \.offset) { _, rgb in
                Button { onPick(rgb) } label: {
                    Circle().fill(rgb.color)
                        .frame(width: 16, height: 16)
                        .overlay(Circle().strokeBorder(.primary.opacity(0.15)))
                        .padding(2)
                        .overlay(Circle().strokeBorder(selected == rgb ? Color.primary.opacity(0.6) : .clear, lineWidth: 1.5))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}
