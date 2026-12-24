import Foundation

/// When Home is light and when it is dark. One place: the ground, the words on it, the picture and `HomeTheme` all ask here.
enum LivingHour {
    static let lightFrom: Double = 5.5
    static let darkFrom: Double = 17.4

    static func isDark(_ hour: Double) -> Bool { hour >= darkFrom || hour < lightFrom }

    /// Goes from 0 to 1 between two hours, softly at both ends.
    static func rise(_ hour: Double, from start: Double, to end: Double) -> Double {
        let t: Double = min(1, max(0, (hour - start) / (end - start)))
        return t * t * (3 - 2 * t)
    }
}

/// Everything Home's ground is painted with at one hour. Pure: an hour in, colours and strengths out (values of the approved boards).
struct LivingSky: Sendable, Equatable {
    /// The slope down the page.
    let deep: SignalRGB
    let middle: SignalRGB
    let low: SignalRGB
    /// The patches of light, the corners of another colour, the clouds, the patches of shade.
    let light: SignalRGB
    let corner: SignalRGB
    let veil: SignalRGB
    let shade: SignalRGB
    /// What the ground deepens into at the foot of the screen, under the bottom bar.
    let foot: SignalRGB
    /// 0 by day, 1 deep in the night.
    let night: Double
    let patches: Double
    let veils: Double
    let clouds: Double
    /// How many stars: the share of the sky's places that are lit.
    let stars: Double
    /// The hour's light on the mountain's picture.
    let tint: SignalRGB

    static func at(_ hour: Double) -> LivingSky {
        let h: Double = hour.isFinite ? min(24, max(0, hour)) : 12
        let dark = LivingHour.isDark(h)
        // After midnight the night goes on as it was.
        let time: Double = h < LivingHour.lightFrom ? 24 : h
        let colors = row(time, in: dark ? nights : days)
        let night: Double = dark ? 0.55 + 0.45 * LivingHour.rise(time, from: 18.7, to: 20) : 0
        return LivingSky(
            deep: colors[0], middle: colors[1], low: colors[2], light: colors[3], corner: colors[4], veil: colors[5], shade: colors[6],
            foot: row(time, in: dark ? nightFeet : dayFeet)[0], night: night,
            patches: dark ? 0.35 : 1.25 * LivingHour.rise(h, from: 7, to: 10.5),
            veils: dark ? 0.34 + 0.12 * night : 0.62,
            clouds: clouds(time, dark: dark),
            stars: dark ? 0.15 + 0.35 * LivingHour.rise(time, from: 19.2, to: 20.6) : 0,
            tint: tint(time)
        )
    }

    /// Pink clouds at dawn, gone by eight; a few in the early evening, more later.
    private static func clouds(_ hour: Double, dark: Bool) -> Double {
        if dark { return min(0.62, 0.24 + max(0, hour - 18.8) * 0.17) }
        return min(1, max(0, (8 - hour) / 1.4))
    }

    // MARK: The hours

    private struct Hour {
        let at: Double
        let colors: [UInt32]
    }

    private static let days: [Hour] = [
        Hour(at: 6.4, colors: [0xF8A8BE, 0xFBBDB2, 0xFFD3B4, 0xFFF3E6, 0xE3A6E0, 0xFFF4F2, 0xE98BA6]),
        Hour(at: 8, colors: [0xFFB07C, 0xFFC890, 0xFFDDA6, 0xFFF3D4, 0xFF938C, 0xFFFFFF, 0xF09468]),
        // Straight from orange to blue the middle of the morning turned to a dull beige: it goes by way of rose, and is blue by ten (owner, 2026-12-24: it was
        // nearly white for an hour, under a bar already blue).
        Hour(at: 9, colors: [0xF6C3B4, 0xE6D2DC, 0xC6DFF6, 0xFFF6EA, 0xF3A9B4, 0xFFFFFF, 0xB7A6D8]),
        Hour(at: 10, colors: [0x93C6F4, 0xB0D8F8, 0xC9E6F6, 0xFBFDFF, 0xB9B4F4, 0xFFFFFF, 0x66A4E2]),
        Hour(at: 12.5, colors: [0x82C2F4, 0xA2D6F6, 0xBAE8EC, 0xF4FEFF, 0x9AA6F6, 0xFFFFFF, 0x4C93DA]),
        Hour(at: 16, colors: [0x80D6B0, 0xA6E0AC, 0xCDEBA4, 0xF8FFD8, 0x6EC6D8, 0xFFFFFF, 0x66C09A]),
    ]

    private static let nights: [Hour] = [
        Hour(at: 18.4, colors: [0x34216A, 0x5A3180, 0x7C3E78, 0xC87CB6, 0x1E2F86, 0xF2B4CC, 0x231650]),
        Hour(at: 21, colors: [0x0F1548, 0x1B2368, 0x302A74, 0x7C88EC, 0x3C1E6C, 0xA9A6F2, 0x0A0E30]),
        Hour(at: 23.5, colors: [0x080C2C, 0x0F1748, 0x1B1E5C, 0x6074DC, 0x221450, 0x8C98EC, 0x050820]),
    ]

    /// The hour's own hue, deep enough for the white names of the bar: pink, copper, blue, green; then purple into night blue. Between
    /// copper and blue it goes by way of rose and violet, else it turned to mud.
    private static let dayFeet: [Hour] = [
        Hour(at: 6.4, colors: [0x8C1C52]), Hour(at: 8, colors: [0x8A3208]), Hour(at: 9.1, colors: [0x84304A]),
        Hour(at: 10.2, colors: [0x324384]), Hour(at: 12.5, colors: [0x0E4790]), Hour(at: 16, colors: [0x0A5238]),
    ]
    private static let nightFeet: [Hour] = [Hour(at: 18.4, colors: [0x2A1450]), Hour(at: 21, colors: [0x10143C]), Hour(at: 23.5, colors: [0x080B28])]

    private static func row(_ hour: Double, in rows: [Hour]) -> [SignalRGB] {
        let (a, b, t) = around(hour, rows.map(\.at))
        return zip(rows[a].colors, rows[b].colors).map { SignalRGB(hex: $0).mixed(with: SignalRGB(hex: $1), t) }
    }

    /// The two rows an hour stands between, and how far from the first to the second.
    private static func around(_ hour: Double, _ hours: [Double]) -> (Int, Int, Double) {
        guard let next = hours.firstIndex(where: { $0 > hour }) else { return (hours.count - 1, hours.count - 1, 0) }
        guard next > 0 else { return (0, 0, 0) }
        return (next - 1, next, (hour - hours[next - 1]) / (hours[next] - hours[next - 1]))
    }

    private static let tints: [(at: Double, light: SignalRGB)] = [
        (5.5, SignalRGB(r: 0.86, g: 0.86, b: 1)), (7, SignalRGB(r: 1.04, g: 1, b: 1)), (9.5, SignalRGB(r: 1.08, g: 1.06, b: 1.04)),
        (12.5, SignalRGB(r: 1, g: 1, b: 1)), (16, SignalRGB(r: 1.02, g: 1, b: 0.96)), (18.5, SignalRGB(r: 1, g: 1, b: 1)),
        (21, SignalRGB(r: 0.92, g: 0.86, b: 0.92)), (23.5, SignalRGB(r: 0.62, g: 0.66, b: 0.92)),
    ]

    private static func tint(_ hour: Double) -> SignalRGB {
        let (a, b, t) = around(hour, tints.map(\.at))
        return tints[a].light.mixed(with: tints[b].light, t)
    }
}

/// A section's own colour, the same at every hour: deep at the top, lighter down the page.
struct LivingTone: Sendable, Equatable {
    let deep: SignalRGB
    let middle: SignalRGB
    let low: SignalRGB
    let light: SignalRGB
    let corner: SignalRGB
    /// At the foot of the screen, under the bottom bar.
    let foot: SignalRGB

    private init(_ deep: UInt32, _ middle: UInt32, _ low: UInt32, _ light: UInt32, _ corner: UInt32, foot: UInt32) {
        self.deep = SignalRGB(hex: deep)
        self.middle = SignalRGB(hex: middle)
        self.low = SignalRGB(hex: low)
        self.light = SignalRGB(hex: light)
        self.corner = SignalRGB(hex: corner)
        self.foot = SignalRGB(hex: foot)
    }

    /// Navy into light.
    static let trends = LivingTone(0x081440, 0x12387F, 0x3F8BD2, 0x78BCEE, 0x2A2C86, foot: 0x0E2C66)
    /// Dark green.
    static let library = LivingTone(0x031A15, 0x083428, 0x145239, 0x3E9A6E, 0x083B44, foot: 0x0A3425)
    /// Dark red into orange.
    static let food = LivingTone(0x4C0F1E, 0x93261F, 0xCC5C1E, 0xF59E48, 0x7A1540, foot: 0x641A1C)
}
