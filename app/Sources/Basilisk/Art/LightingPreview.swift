import SwiftUI

/// Simulates what the mouse's LEDs are actually emitting at a moment in time, so the artwork matches
/// the real mouse instead of approximating it.
///
/// - Brightness is modelled as light, not transparency: the LED's colour is decoded to linear light,
///   scaled by the PWM level and added to the unlit diffuser, then re-encoded. A 10 % white LED shows as a
///   dim grey (as it looks next to the mouse's black shell), 0 % is fully off.
/// - Animated effects run per LED by their physical position, so a wave really travels along the mouse
///   (wheel → side strip → logo) and the five underglow LEDs aren't one flat colour.
/// - Breathing fades fully to black and alternates its two colours (or random colours), and Reactive stays
///   dark until you click, like the firmware does.
struct LightingPreview {
    var effects: [LightingZone: LightingEffect]
    /// Effective LED level 0…1 (the active profile's `0f:84` brightness).
    var level: Double
    /// Seconds (any monotonic clock); drives the animations.
    var time: Double
    /// When the last mouse button press happened, on the same clock as `time` (Reactive).
    var lastClick: Double? = nil

    /// Unlit LED behind the diffuser.
    static let unlit = RGBLinear(hex: 0x262626)

    var isAnimated: Bool {
        level > 0.004 && effects.values.contains { [.spectrum, .wave, .breathing, .reactive].contains($0.kind) }
    }

    /// Colour of one LED. `position` runs 0 (front tip) → 1 (tail).
    func color(zone: LightingZone, position: Double) -> Color {
        let e = effects[zone] ?? LightingEffect()
        let (rgb, intensity) = emission(e, position: position)
        return Self.unlit.adding(rgb.scaled(intensity * level)).color
    }

    /// The light spilling around an LED: just the emitted part, fading out as the LED dims, so an off
    /// or dim LED doesn't get a grey halo.
    func glow(zone: LightingZone, position: Double) -> Color {
        let e = effects[zone] ?? LightingEffect()
        let (rgb, intensity) = emission(e, position: position)
        return rgb.color.opacity(0.9 * RGBLinear.encode(intensity * level))
    }

    /// The LED's colour and its 0…1 intensity before global brightness.
    private func emission(_ e: LightingEffect, position: Double) -> (RGBLinear, Double) {
        switch e.kind {
        case .off:
            return (.black, 0)
        case .staticColor:
            return (RGBLinear(e.color), 1)
        case .spectrum:
            return (RGBLinear(hue: time / e.spectrumPeriod), 1)
        case .wave:
            // A hue sits still relative to the wave and slides front → back (or back → front).
            let dir = e.reverse ? -1.0 : 1.0
            return (RGBLinear(hue: dir * time / e.wavePeriod - position * 0.7), 1)
        case .breathing:
            let period = e.breathingPeriod
            let cycle = Int((time / period).rounded(.down))
            let phase = (time / period) - Double(cycle)
            let eased = (1 - cos(2 * .pi * phase)) / 2       // 0 → 1 → 0, fully dark between breaths
            let colour: RGBLinear
            if e.randomColor {
                colour = RGBLinear(hue: Double((cycle &* 97) % 360) / 360)
            } else if let second = e.secondColor, cycle % 2 == 1 {
                colour = RGBLinear(second)
            } else {
                colour = RGBLinear(e.color)
            }
            return (colour, eased * eased)              // linear light follows the eye's curve
        case .reactive:
            guard let click = lastClick else { return (RGBLinear(e.color), 0) }
            let age = time - click
            guard age >= 0, age < e.reactiveFade else { return (RGBLinear(e.color), 0) }
            let k = 1 - age / e.reactiveFade
            return (RGBLinear(e.color), k * k)
        }
    }
}

extension LightingEffect {
    // Firmware speed codes (Synapse's hardware-effect tables): lower `rate` = faster for breathing,
    // spectrum and reactive; wave rate is the step time. Periods are what the mouse visibly does.
    var spectrumPeriod: Double {
        switch rate ?? 0 { case 2: 6; case 1: 9; default: 12 }
    }
    var wavePeriod: Double {
        let r = Double(rate ?? 40)
        return max(1.2, r / 40 * 4)                        // rate 40 ≈ one rainbow every 4 s
    }
    var breathingPeriod: Double {
        switch rate ?? 0 { case 32: 3; case 64: 5; case 128: 8; default: 4 }
    }
    var reactiveFade: Double {
        switch rate ?? 2 { case 0, 1: 0.5; case 2, 3: 1; default: 2 }
    }
}

/// Linear-light RGB, so mixing and dimming behave like real light.
struct RGBLinear {
    var r: Double, g: Double, b: Double

    static let black = RGBLinear(r: 0, g: 0, b: 0)

    init(r: Double, g: Double, b: Double) { self.r = r; self.g = g; self.b = b }
    init(_ c: RGB) {
        r = Self.decode(Double(c.r) / 255); g = Self.decode(Double(c.g) / 255); b = Self.decode(Double(c.b) / 255)
    }
    init(hex: UInt32) {
        self.init(RGB(r: UInt8((hex >> 16) & 0xFF), g: UInt8((hex >> 8) & 0xFF), b: UInt8(hex & 0xFF)))
    }
    /// Fully saturated hue (what an RGB LED renders for a spectrum step).
    init(hue: Double) {
        let h = (hue.truncatingRemainder(dividingBy: 1) + 1).truncatingRemainder(dividingBy: 1) * 6
        let x = 1 - abs(h.truncatingRemainder(dividingBy: 2) - 1)
        let (r, g, b): (Double, Double, Double)
        switch Int(h) {
        case 0: (r, g, b) = (1, x, 0)
        case 1: (r, g, b) = (x, 1, 0)
        case 2: (r, g, b) = (0, 1, x)
        case 3: (r, g, b) = (0, x, 1)
        case 4: (r, g, b) = (x, 0, 1)
        default: (r, g, b) = (1, 0, x)
        }
        self.init(r: Self.decode(r), g: Self.decode(g), b: Self.decode(b))
    }

    func scaled(_ k: Double) -> RGBLinear { RGBLinear(r: r * k, g: g * k, b: b * k) }
    func adding(_ o: RGBLinear) -> RGBLinear { RGBLinear(r: r + o.r, g: g + o.g, b: b + o.b) }

    var color: Color {
        Color(.sRGB, red: Self.encode(r), green: Self.encode(g), blue: Self.encode(b), opacity: 1)
    }

    static func decode(_ v: Double) -> Double {
        v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
    }
    static func encode(_ v: Double) -> Double {
        let c = min(max(v, 0), 1)
        return c <= 0.0031308 ? c * 12.92 : 1.055 * pow(c, 1 / 2.4) - 0.055
    }
}
