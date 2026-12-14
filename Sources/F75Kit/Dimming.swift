import Foundation

/// Brightness as a percentage, finer than the firmware's 10 steps.
///
/// The firmware only has levels 0-9, and level 1 is still bright. Where the app
/// controls the colour itself (per-key mode, or an effect drawn in one palette
/// colour) it can go lower by keeping the firmware at level 1 and darkening the
/// colour. Checked on this keyboard: at level 1, keys stay lit down to about
/// 6-12% of full colour, fading gradually.
///
///     0%          off (firmware level 0)
///     1% - 30%    firmware level 1, colour scaled from 12% to 100% (even steps to the eye)
///     31% - 100%  firmware levels 2-9, full colour
///
/// Effects with no single colour (rainbow and similar) can only use the levels.
public enum Dimming {
    public static let minScale = 0.12
    public static let lowTop = 30

    public static func plan(percent: Int, scalable: Bool) -> (level: Int, scale: Double) {
        let p = min(100, max(0, percent))
        if p == 0 { return (0, 1) }
        if !scalable { return (max(1, Int((Double(p) / 100 * 9).rounded())), 1) }
        if p <= lowTop {
            return (1, minScale * pow(1 / minScale, Double(p - 1) / Double(lowTop - 1)))
        }
        let span = Double(100 - lowTop - 1)
        return (2 + Int((Double(p - lowTop - 1) / span * 7).rounded()), 1)
    }

    public static func percent(level: Int, scale: Double, scalable: Bool) -> Int {
        if level <= 0 { return 0 }
        if !scalable { return Int((Double(level) / 9 * 100).rounded()) }
        if level == 1 {
            let s = min(1, max(minScale, scale))
            let t = log(s / minScale) / log(1 / minScale)
            return 1 + Int((t * Double(lowTop - 1)).rounded())
        }
        let span = Double(100 - lowTop - 1)
        return lowTop + 1 + Int((Double(min(9, level) - 2) / 7 * span).rounded())
    }

    public static func scale(_ c: RGB, _ s: Double) -> RGB {
        func f(_ v: UInt8) -> UInt8 { UInt8(min(255, (Double(v) * s).rounded())) }
        return RGB(f(c.r), f(c.g), f(c.b))
    }
}
