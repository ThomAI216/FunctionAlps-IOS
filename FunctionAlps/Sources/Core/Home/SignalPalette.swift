import Foundation

/// The signals whose cards take their colour and movement from the score: Home's six, and the morning's motivation (check-in only).
enum SignalKind: String, CaseIterable, Sendable, Identifiable {
    case focus, energy, sleep, mood, digestion, stress, motivation
    var id: String { rawValue }

    /// The number the member reads for a step of 1…10, and back. Every step is kept as higher = better; stress is kept as calm and read
    /// as tension, so its card counts the other way round. Never invert it anywhere else.
    func shown(_ step: Int) -> Int { self == .stress ? 11 - step : step }
}

/// An sRGB colour with channels in 0...1.
struct SignalRGB: Sendable, Equatable {
    let r: Double
    let g: Double
    let b: Double

    init(r: Double, g: Double, b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }

    init(hex: UInt32) {
        self.init(r: Double((hex >> 16) & 0xFF) / 255, g: Double((hex >> 8) & 0xFF) / 255, b: Double(hex & 0xFF) / 255)
    }

    /// Exact at both ends: t = 0 is `self`, t = 1 is `other`.
    func mixed(with other: SignalRGB, _ t: Double) -> SignalRGB {
        let u: Double = 1 - t
        return SignalRGB(r: r * u + other.r * t, g: g * u + other.g * t, b: b * u + other.b * t)
    }

    func scaled(_ k: Double) -> SignalRGB { SignalRGB(r: r * k, g: g * k, b: b * k) }

    /// Moves towards white by `amount`.
    func lightened(_ amount: Double) -> SignalRGB { mixed(with: SignalRGB(r: 1, g: 1, b: 1), amount) }

    /// Towards white in small steps, until it stands out from `ground` as much as asked, or is white.
    func lifted(from ground: SignalRGB, contrast: Double) -> SignalRGB {
        for step in 0..<20 {
            let color = lightened(Double(step) * 0.05)
            if MealInk.contrast(color, ground) >= contrast { return color }
        }
        return SignalRGB(r: 1, g: 1, b: 1)
    }
}

/// Palettes and maths of the approved web mockup. Scores run from 1 to 10.
enum SignalPalette {
    /// Stress wherever the app gives it one flat colour (Trends, details, curves): its card's calm blue, never the red of an alarm.
    static let stressTint: UInt32 = 0x2F93B4

    /// 0 = low (score 3 and below), 1 = okay (5), 2 = good (7 and above).
    static func level(_ score: Double) -> Double {
        score <= 5 ? max(0, (score - 3) / 2) : min(2, 1 + (score - 5) / 2)
    }

    /// How restless the instrument is: 1 at 2.5 and below, 0 at 6.5 and above.
    static func bad(_ score: Double) -> Double {
        1 - min(1, max(0, (score - 2.5) / 4))
    }

    static func field(_ kind: SignalKind, score: Double, dark: Bool) -> (edges: [SignalRGB], glows: [SignalRGB]) {
        let k: Double = dark ? 0.8 : 1
        var edges: [SignalRGB] = mix(edgeRows(kind), score: score)
        var glows: [SignalRGB] = mix(glowRows(kind), score: score)
        if kind == .sleep, score < 3 {
            let deep: Double = min(1, (3 - score) / 2)
            edges = zip(edges, alarmEdges).map { $0.mixed(with: SignalRGB(hex: $1), deep) }
            glows = zip(glows, alarmGlows).map { $0.mixed(with: SignalRGB(hex: $1), deep) }
        }
        return (edges.map { $0.scaled(k) }, glows.map { $0.scaled(k) })
    }

    /// The two ends of a signal's line colour; `light` lifts them for dark surfaces.
    static func line(_ kind: SignalKind, score: Double, light: Bool) -> (from: SignalRGB, to: SignalRGB) {
        let colors = mix(lineRows(kind), score: score)
        let lift: Double = light ? 0.24 : 0
        return (colors[0].lightened(lift), colors[1].lightened(lift))
    }

    /// The same on a coloured ground: each end keeps its colour and is lifted towards white only until it stands out from the ground.
    static func line(_ kind: SignalKind, score: Double, standingOn ground: SignalRGB, contrast: Double = 3.6) -> (from: SignalRGB, to: SignalRGB) {
        let colors = line(kind, score: score, light: false)
        return (colors.from.lifted(from: ground, contrast: contrast), colors.to.lifted(from: ground, contrast: contrast))
    }

    /// The colour of a slider's orb and line: the card's own bright colour at that score, lifted towards white so it reads on the card.
    static func shine(_ kind: SignalKind, score: Double, lift: Double) -> SignalRGB {
        let rows: [[UInt32]] = kind == .digestion ? [[0xEC5C3C], [0xD6BE54], [0x54C892]] : edgeRows(kind).map { [$0[$0.count - 1]] }
        return mix(rows, score: score)[0].lightened(lift)
    }

    /// A night reddens and quickens its card twice: by how rested the member felt, and by how short it was. Under five hours it is red
    /// whatever they felt, and redder still down to one hour (owner, 2026-12-22).
    static func nightScore(_ score: Double, hours: Double?) -> Double {
        guard let hours, hours < 6.5 else { return score }
        let ceiling: Double = hours >= 5 ? 3 + (hours - 5) / 1.5 * 7 : 3 - (5 - hours) / 2
        return max(1, min(score - (6.5 - hours), ceiling))
    }

    /// The night at its very worst (1): a deeper red than the low row, which every signal reaches at 3.
    private static let alarmEdges: [UInt32] = [0xF0142A, 0xC80A1C, 0xFF4A44]
    private static let alarmGlows: [UInt32] = [0x8A0014, 0x56000E, 0x84000E, 0xE81426]

    /// The colour a grey, unanswered card already hints at in its corner, with its strength.
    static func hint(_ kind: SignalKind) -> (color: SignalRGB, alpha: Double) {
        switch kind {
        case .sleep: (SignalRGB(hex: 0x9B6EF0), 0.58)
        case .energy: (SignalRGB(hex: 0xFAB928), 0.62)
        case .focus: (SignalRGB(hex: 0xF57832), 0.56)
        case .mood: (SignalRGB(hex: 0xEE5096), 0.52)
        case .digestion: (SignalRGB(hex: 0x3CA573), 0.56)
        case .stress: (SignalRGB(hex: 0x328CB9), 0.58)
        case .motivation: (SignalRGB(hex: 0x5096C8), 0.58)
        }
    }

    /// A deterministic value in 0..<1.
    static func rnd(_ a: Double, _ b: Double) -> Double {
        let v: Double = sin(a * 127.1 + b * 311.7) * 43758.5453
        return v - floor(v)
    }

    /// A random value that glides from one step to the next.
    static func glide(_ a: Double, _ t: Double) -> Double {
        let i: Double = floor(t)
        let f: Double = t - i
        let u: Double = f * f * (3 - 2 * f)
        return rnd(a, i) * (1 - u) + rnd(a, i + 1) * u
    }

    /// Blends the rows (low, okay, good) for a score.
    private static func mix(_ rows: [[UInt32]], score: Double) -> [SignalRGB] {
        let p = level(score)
        let i = min(1, Int(p))
        let f: Double = p - Double(i)
        return zip(rows[i], rows[i + 1]).map { a, b in SignalRGB(hex: a).mixed(with: SignalRGB(hex: b), f) }
    }

    private static func edgeRows(_ kind: SignalKind) -> [[UInt32]] {
        switch kind {
        case .focus: [[0x5C2348, 0x8A2038, 0xBE2A28, 0xE8543C], [0x54407E, 0x82405E, 0xBC4428, 0xEE6E30], [0x46549C, 0x7A4C80, 0xBC5230, 0xF5842F]]
        case .energy: [[0xF0523A, 0xE23E2E, 0xF77A56], [0xFFA22A, 0xFA8E1E, 0xFFBE58], [0xFFD02E, 0xFFC81F, 0xFFE678]]
        case .sleep: [[0xF0506A, 0xD83A58, 0xF58A94], [0xB070CE, 0x9C5CC4, 0xCE9AE4], [0xB48CFF, 0xA67CFA, 0xD2B8FF]]
        case .mood: [[0xF4604E, 0xE8483E, 0xFF8E74], [0xF2688E, 0xE8527E, 0xFA9AB2], [0xF070B8, 0xEC64B4, 0xFAAEDC]]
        case .digestion: [[0x92203E, 0xBC2C36, 0xE2503A, 0xF78A4C], [0x3C7458, 0x7C8446, 0xCE8838, 0xF8963E], [0x17786A, 0x2F8F6A, 0xBFA04E, 0xF89A44]]
        case .stress: [[0x601234, 0x9C182C, 0xD6322C, 0xFA683E], [0x343E70, 0x625280, 0xB2685C, 0xC46A42], [0x12426E, 0x1A648E, 0x2C7C9C, 0x4292A4]]
        case .motivation: [[0x54284E, 0x82283E, 0xBE3434, 0xE45C46], [0x345288, 0x525C92, 0xB06068, 0xEC8A60], [0x1C5C92, 0x2E7CA8, 0xC48478, 0xFCB274]]
        }
    }

    private static func glowRows(_ kind: SignalKind) -> [[UInt32]] {
        switch kind {
        case .focus: [[0xFF7A58, 0x9A2C5C, 0x8C1420], [0xFF9A58, 0x7050A8, 0x9E2E1A], [0xFFB860, 0x5474CE, 0xA43614]]
        case .energy: [[0xA01A1C, 0x7C0E1E, 0xA81E1E, 0xE84430], [0xAE4400, 0xA43004, 0xBE5004, 0xF48A18], [0x985200, 0xC07A00, 0xD08C06, 0xFFC824]]
        case .sleep: [[0x8E1A40, 0x5E1038, 0x861C40, 0xD43C5C], [0x5A34A0, 0x3C2284, 0x5A32A2, 0x9A58C2], [0x4634B4, 0x142E92, 0x3234AE, 0x8E6CF0]]
        case .mood: [[0xA81C2C, 0x7E0E2C, 0xA81C30, 0xEE4C44], [0xA82460, 0x7C1F6E, 0xA02868, 0xE4508A], [0xA2289A, 0x4A2EB0, 0x8030AA, 0xE254B4]]
        case .digestion: [[0x7E142C, 0xD04650, 0xFF8A48], [0x3E5C34, 0x96A858, 0xFF9838], [0x0A5446, 0x48BEAA, 0xFF9640]]
        case .stress: [[0x5C0C26, 0xD63C54, 0xFF8446], [0x3A2C5C, 0x6E78BE, 0xE2804A], [0x0A3660, 0x3CAAC4, 0x60B2B4]]
        case .motivation: [[0xFF8C6E, 0x963264, 0x821A2C], [0xFFB078, 0x4678BE, 0x783C5A], [0xFFCE8C, 0x40A0C8, 0x28608C]]
        }
    }

    private static func lineRows(_ kind: SignalKind) -> [[UInt32]] {
        switch kind {
        case .focus: [[0x7E1F3C, 0xE03A34], [0x7A4590, 0xEE6234], [0x4C62C4, 0xF5742A]]
        case .energy: [[0xA3141E, 0xEE4326], [0xDC4A10, 0xF99020], [0xF08A10, 0xFFC928]]
        case .sleep: [[0x8E1F4E, 0xE0486E], [0x5A3FB0, 0xB45AB4], [0x2C55CC, 0xA565F0]]
        case .mood: [[0xA81E2C, 0xF2584A], [0x8A2F9A, 0xEE5A86], [0x5B45DC, 0xE858B8]]
        case .digestion: [[0x9A2330, 0xE55A34], [0xC8722E, 0x9FA04A], [0xF09A3C, 0x2F9A6C]]
        case .stress: [[0x961834, 0xF04A38], [0x5C54A8, 0xE68A54], [0x185CA8, 0x3AA8BE]]
        case .motivation: [[0x96283E, 0xE45C46], [0x4A6AAE, 0xEC8A60], [0x2A8AC0, 0xFCB274]]
        }
    }
}
