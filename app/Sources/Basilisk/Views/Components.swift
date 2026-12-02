import SwiftUI

/// Every settings pane is one of these: a grouped form on the window background, with the
/// Bluetooth notice always first and the controls disabled when the link can't change them.
struct PaneForm<Content: View>: View {
    @Environment(DeviceManager.self) private var device
    var needsFullControl = true
    @ViewBuilder var content: Content

    private var limited: Bool { needsFullControl && device.isConnected && !device.supportsFullControl }

    var body: some View {
        Form {
            if limited { Section { LimitedConnectionNotice() } }
            Group { content }.disabled(limited)
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .scrollEdgeEffectStyle(.soft, for: .top)
    }
}

/// A pane with the mouse artwork pinned on the left and its settings form on the right, on one
/// continuous background so the two read as a single surface.
struct ArtworkPane<Art: View, Content: View>: View {
    var caption: String
    @ViewBuilder var art: Art
    @ViewBuilder var content: Content

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            // A scroll view of its own so the toolbar's scroll-edge backing spans the whole
            // window width, instead of stopping where the form column starts.
            ScrollView {
                VStack(spacing: 14) {
                    art.frame(width: 190, height: 304)
                    Text(caption)
                        .font(.caption).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(width: 180)
                }
                .padding(.top, 24)
                .padding(.horizontal, 20)
            }
            .frame(width: 230)
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.never)
            .scrollEdgeEffectStyle(.soft, for: .top)

            PaneForm { content }
        }
    }
}

/// A selectable tile (effect, scroll mode): a quiet fill that takes the accent colour when chosen.
struct ChoiceTile: View {
    let title: String
    let symbol: String
    var detail: String? = nil
    var multicolor = false
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: detail == nil ? .center : .leading, spacing: 6) {
                Image(systemName: symbol)
                    .font(.title3)
                    .symbolRenderingMode(multicolor ? .multicolor : .hierarchical)
                    .foregroundStyle(selected ? Color.accentColor : .secondary)
                    .frame(height: 22)
                Text(title).font(detail == nil ? .callout : .callout.weight(.semibold))
                    .lineLimit(1).minimumScaleFactor(0.8)
                if let detail {
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 58, alignment: detail == nil ? .center : .topLeading)
            .padding(10)
        }
        .buttonStyle(TileButtonStyle(selected: selected))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct TileButtonStyle: ButtonStyle {
    let selected: Bool
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        configuration.label
            .contentShape(shape)
            .background(shape.fill(selected ? Color.accentColor.opacity(0.14) : Color.primary.opacity(configuration.isPressed ? 0.10 : 0.05)))
            .overlay(shape.strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 1.5))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(enabled ? 1 : 0.5)
            .animation(.snappy(duration: 0.18), value: configuration.isPressed)
            .animation(.snappy(duration: 0.2), value: selected)
    }
}

/// A figure on the overview: big number, small caption.
struct Stat: View {
    let title: String
    let value: String
    var detail: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 24, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
                .lineLimit(1).minimumScaleFactor(0.7)
            if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Explains why a section is read-only on the current link.
struct LimitedConnectionNotice: View {
    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text("Limited over Bluetooth").font(.callout.weight(.semibold))
                Text("The mouse only exposes device info and profiles over Bluetooth. Connect the USB cable or the HyperSpeed dongle to change these settings.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } icon: {
            Image(systemName: "dot.radiowaves.right").foregroundStyle(.orange)
        }
        .padding(.vertical, 4)
    }
}

/// Battery glyph + percentage.
struct BatteryBadge: View {
    let level: Int?
    let charging: Bool

    var symbol: String {
        if charging { return "battery.100percent.bolt" }
        guard let l = level else { return "battery.0percent" }
        switch l {
        case ..<13: return "battery.0percent"
        case ..<38: return "battery.25percent"
        case ..<63: return "battery.50percent"
        case ..<88: return "battery.75percent"
        default: return "battery.100percent"
        }
    }

    var body: some View {
        Label(level.map { "\($0)%" } ?? "—", systemImage: symbol)
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle((level ?? 100) <= 15 && !charging ? .red : .primary)
            .monospacedDigit()
    }
}

/// Numeric DPI field that commits on Return / focus loss.
struct DPIField: View {
    @Binding var value: Int
    var onCommit: () -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField("DPI", text: $text)
            .labelsHidden()
            .textFieldStyle(.roundedBorder)
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            .frame(width: 72)
            .focused($focused)
            .onAppear { text = "\(value)" }
            .onChange(of: value) { _, v in if !focused { text = "\(v)" } }
            .onSubmit(commit)
            .onChange(of: focused) { _, f in if !f { commit() } }
    }

    private func commit() {
        let digits = text.filter(\.isNumber)
        guard let v = Int(digits) else { text = "\(value)"; return }
        let clamped = min(max(v, DPI.range.lowerBound), DPI.range.upperBound)
        text = "\(clamped)"
        if clamped != value { value = clamped; onCommit() }
    }
}

/// Logarithmic slider mapping for 100…50 000 DPI so low values stay precise.
enum LogScale {
    static func toSlider(_ dpi: Int) -> Double {
        log(Double(dpi) / Double(DPI.range.lowerBound)) / log(Double(DPI.range.upperBound) / Double(DPI.range.lowerBound))
    }
    static func fromSlider(_ s: Double) -> Int {
        let v = Double(DPI.range.lowerBound) * pow(Double(DPI.range.upperBound) / Double(DPI.range.lowerBound), s)
        let step = v < 2000 ? 50.0 : (v < 10_000 ? 100.0 : 500.0)
        return Int((v / step).rounded() * step)
    }
}
