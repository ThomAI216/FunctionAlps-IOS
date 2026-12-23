import Foundation

/// The ground a meal card stands on: the colour of the hour it was eaten, never of a score.
enum MealGround: CaseIterable, Sendable {
    case breakfast, lunch, snack, dinner

    /// The app's own slots, read from the clock alone.
    static func at(_ date: Date, calendar: Calendar) -> MealGround {
        switch MealService.mealType(at: date, calendar: calendar) {
        case .breakfast: .breakfast
        case .lunch: .lunch
        case .snack: .snack
        case .dinner, .other: .dinner
        }
    }

    /// The middle of the ground, which its inks are measured against.
    var base: SignalRGB {
        switch self {
        case .breakfast: SignalRGB(hex: 0x6C4202)
        case .lunch: SignalRGB(hex: 0x1F5A3C)
        case .snack: SignalRGB(hex: 0x0F5A62)
        case .dinner: SignalRGB(hex: 0x2B2C78)
        }
    }
}

/// The inks on a meal card (owner, 2026-12-23): a thing keeps its own colour, and turns white where that colour would not stand out.
enum MealInk {
    static let white = SignalRGB(r: 1, g: 1, b: 1)
    /// Under this contrast, or this close in hue (degrees), the ink is white.
    static let leastContrast: Double = 3
    static let leastHueGap: Double = 45

    static func on(_ tint: SignalRGB, _ ground: MealGround) -> SignalRGB {
        let base = ground.base
        return contrast(tint, base) < leastContrast || hueGap(tint, base) < leastHueGap ? white : tint
    }

    static func tint(_ sign: MealSign) -> SignalRGB {
        switch sign {
        case .protein: SignalRGB(hex: 0xFF96AA)
        case .fibre: SignalRGB(hex: 0xA0E28C)
        case .antioxidants: SignalRGB(hex: 0xFFB060)
        case .omega3: SignalRGB(hex: 0x74E0EC)
        case .carbs: SignalRGB(hex: 0x7ABAFF)
        case .vitamins: SignalRGB(hex: 0xD6A0FF)
        case .minerals: SignalRGB(hex: 0x96EAD4)
        case .plants: SignalRGB(hex: 0xB8E878)
        case .fats: SignalRGB(hex: 0xFFE25C)
        }
    }

    /// The hues at the ends of the plants' branches.
    static let plantTips: [SignalRGB] = [SignalRGB(hex: 0xB8E878), SignalRGB(hex: 0xFFD65A), SignalRGB(hex: 0xFF96AA), SignalRGB(hex: 0xD6A0FF)]

    // MARK: The sums (WCAG)

    static func luminance(_ c: SignalRGB) -> Double {
        func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        let red: Double = 0.2126 * linear(c.r)
        let green: Double = 0.7152 * linear(c.g)
        let blue: Double = 0.0722 * linear(c.b)
        return red + green + blue
    }

    static func contrast(_ a: SignalRGB, _ b: SignalRGB) -> Double {
        let one: Double = luminance(a) + 0.05
        let two: Double = luminance(b) + 0.05
        return max(one, two) / min(one, two)
    }

    /// 0 to 360.
    static func hue(_ c: SignalRGB) -> Double {
        let top: Double = max(c.r, c.g, c.b)
        let span: Double = top - min(c.r, c.g, c.b)
        guard span > 0 else { return 0 }
        let sixth: Double
        if top == c.r { sixth = (c.g - c.b) / span } else if top == c.g { sixth = (c.b - c.r) / span + 2 } else { sixth = (c.r - c.g) / span + 4 }
        return (sixth * 60 + 360).truncatingRemainder(dividingBy: 360)
    }

    /// The short way round, 0 to 180.
    static func hueGap(_ a: SignalRGB, _ b: SignalRGB) -> Double {
        let gap: Double = abs(hue(a) - hue(b))
        return min(gap, 360 - gap)
    }
}
