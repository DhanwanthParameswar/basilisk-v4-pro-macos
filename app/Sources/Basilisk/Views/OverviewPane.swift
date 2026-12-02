import SwiftUI

/// The mouse artwork painted with the current lighting. Animates only when something actually moves:
/// a spectrum / wave / breathing / reactive effect (20 fps) or the wheel rolling for a selected scroll input.
struct LiveMouse: View {
    @Environment(DeviceManager.self) private var device
    var highlightedZone: LightingZone? = nil
    var onTapZone: ((LightingZone) -> Void)? = nil
    var highlightedButton: MouseButton? = nil
    var onTapButton: ((MouseButton) -> Void)? = nil

    private var lightingAnimated: Bool { device.lightingPreview(at: 0).isAnimated }
    private var reactive: Bool { device.effects.values.contains { $0.kind == .reactive } }
    /// Wheel spin, eased in and out so selecting / deselecting a scroll input never jumps.
    @State private var roll = WheelRoll()
    @State private var settling = false
    /// The wheel rolls while a scroll input is selected (and briefly while it coasts to a stop);
    /// that needs full frame rate to look smooth.
    private var wheelRolling: Bool { highlightedButton?.wheelRoll != nil || settling }

    var body: some View {
        content
            .onAppear { if reactive { ClickTracker.shared.start() } }
            .onChange(of: reactive) { _, on in if on { ClickTracker.shared.start() } }
            .onChange(of: highlightedButton?.wheelRoll) { _, dir in
                let now = Date.timeIntervalSinceReferenceDate
                roll = roll.retarget(at: now, velocity: (dir ?? 0) * WheelRoll.speed)
                if dir == nil {
                    settling = true
                    Task { try? await Task.sleep(for: .seconds(WheelRoll.settleTime)); settling = false }
                }
            }
    }

    @ViewBuilder private var content: some View {
        if lightingAnimated || wheelRolling {
            TimelineView(.animation(minimumInterval: wheelRolling ? nil : 1 / 20)) { tl in
                mouse(t: tl.date.timeIntervalSinceReferenceDate)
            }
        } else {
            mouse(t: Date.timeIntervalSinceReferenceDate)
        }
    }


    private func mouse(t: Double) -> some View {
        MouseView(lighting: device.lightingPreview(at: t, lastClick: ClickTracker.shared.lastClick),
                  highlightedZone: highlightedZone, highlightedButton: highlightedButton,
                  onTapZone: onTapZone, onTapButton: onTapButton, wheelTilt: highlightedButton?.wheelTilt ?? 0,
                  wheelRoll: roll.angle(at: t))
            .animation(.spring(duration: 0.35, bounce: 0.3), value: highlightedButton?.wheelTilt ?? 0)
    }
}

extension DeviceManager {
    /// What the LEDs are showing at time `t` (seconds on the reference-date clock).
    func lightingPreview(at t: Double, lastClick: Double? = nil) -> LightingPreview {
        LightingPreview(effects: effects, level: brightness, time: t, lastClick: lastClick)
    }
}

/// Watches mouse-button presses anywhere (no Accessibility permission needed for mouse events) so the
/// preview can flash a Reactive effect when the real mouse does.
@MainActor @Observable
final class ClickTracker {
    static let shared = ClickTracker()
    private(set) var lastClick: Double?
    @ObservationIgnored private var monitors: [Any] = []

    func start() {
        guard monitors.isEmpty else { return }
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        if let g = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.lastClick = Date.timeIntervalSinceReferenceDate }
        }) { monitors.append(g) }
        if let l = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] e in
            self?.lastClick = Date.timeIntervalSinceReferenceDate
            return e
        }) { monitors.append(l) }
    }
}

struct OverviewPane: View {
    @Environment(DeviceManager.self) private var device

    private var full: Bool { device.supportsFullControl }

    var body: some View {
        PaneForm(needsFullControl: false) {
            Section { hero }

            if full {
                Section("Quick Settings") {
                    Picker("Sensitivity", selection: Binding(get: { device.activeStage }, set: { device.selectStage($0) })) {
                        ForEach(Array(device.stages.enumerated()), id: \.element.id) { i, s in
                            Text(s.x.formatted()).tag(i)
                        }
                    }
                    .pickerStyle(.segmented)
                    Picker("Polling rate", selection: Binding(get: { device.pollingRate }, set: { device.setPollingRate($0) })) {
                        ForEach(PollingRate.allCases) { Text("\($0.label) Hz").tag($0) }
                    }
                    Picker("Scroll mode", selection: Binding(get: { device.scrollMode }, set: { device.setScrollMode($0) })) {
                        ForEach(ScrollMode.allCases) { Text($0.label).tag($0) }
                    }
                    if device.profiles.count > 1 { profilePicker }
                }
            } else {
                Section { LimitedConnectionNotice() }
                if device.profiles.count > 1 { Section { profilePicker } }
            }

            Section("About") {
                if let k = device.kind {
                    LabeledContent("Connection") { Label(k.longName, systemImage: k.symbol) }
                }
                if let fw = device.firmware { LabeledContent("Firmware", value: fw) }
                if let sn = device.serial, !sn.isEmpty {
                    LabeledContent("Serial number") { Text(sn).textSelection(.enabled) }
                }
            }
        }
        .animation(.snappy, value: device.activeStage)
    }

    private var hero: some View {
        HStack(alignment: .center, spacing: 28) {
            LiveMouse()
                .frame(width: 160, height: 256)
                .padding(.vertical, 8)

            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Basilisk V4 Pro").font(.title.weight(.semibold))
                    if let k = device.kind {
                        Label(k.longName, systemImage: k.symbol).foregroundStyle(.secondary)
                    }
                }
                Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 16) {
                    GridRow {
                        Stat(title: "Sensitivity", value: full ? "\(device.activeDPI.formatted()) DPI" : "—",
                             detail: full ? "Stage \(device.activeStage + 1) of \(device.stages.count)" : nil)
                        Stat(title: "Battery", value: device.battery.map { "\($0)%" } ?? "—",
                             detail: device.charging ? "Charging" : "On battery")
                    }
                    GridRow {
                        Stat(title: "Polling rate", value: full ? "\(device.pollingRate.rawValue.formatted()) Hz" : "—")
                        Stat(title: "Scroll wheel", value: full ? device.scrollMode.label : "—",
                             detail: full ? (device.smartReel ? "Smart-Reel on" : "Smart-Reel off") : nil)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var profilePicker: some View {
        Picker("Profile", selection: Binding(get: { device.activeProfile },
                                             set: { id in Task { await device.activateProfile(id) } })) {
            ForEach(device.profiles) { Text($0.displayName).tag($0.id) }
        }
        .disabled(device.profileBusy)
    }
}

/// Wheel rotation with an exponentially eased velocity: retargeting keeps angle and speed continuous,
/// so the wheel spins up, slows down and stops where it is instead of jumping.
struct WheelRoll {
    static let speed = 0.32          // rad/s ≈ 3 ribs a second at the wheel's top
    static let ease = 5.0            // 1/s: ~0.6 s to reach / lose speed
    static let settleTime = 1.2      // keep animating this long after a stop request

    var angle0 = 0.0, t0 = 0.0, v0 = 0.0, v1 = 0.0

    func angle(at t: Double) -> Double {
        let dt = max(0, t - t0)
        return angle0 + v1 * dt + (v0 - v1) * (1 - exp(-Self.ease * dt)) / Self.ease
    }
    func velocity(at t: Double) -> Double { v1 + (v0 - v1) * exp(-Self.ease * max(0, t - t0)) }
    func retarget(at t: Double, velocity target: Double) -> WheelRoll {
        WheelRoll(angle0: angle(at: t), t0: t, v0: velocity(at: t), v1: target)
    }
}
