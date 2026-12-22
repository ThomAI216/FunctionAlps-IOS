import Foundation

/// What a card or a bar on an "About <signal>" page is about, and so its colour (owner, 2026-12-23): sleep is purple,
/// movement orange, food green, water blue. The colours are deep enough for white text; the words always say it too.
enum SignalTheme: String, CaseIterable, Sendable, Equatable {
    case energy, sleep, stress, mood, focus, digestion
    case move, food, water, caffeine, light, alcohol, social, time, breath, screen, protein
    /// The low end of the functional score, and anything the app has no colour for (the content may name new things).
    case low, other

    /// An influence, by the content's `icon` name.
    init(icon: String) {
        switch icon {
        case "sleep": self = .sleep
        case "move": self = .move
        case "food": self = .food
        case "water": self = .water
        case "stress": self = .stress
        case "mind": self = .mood
        case "caffeine": self = .caffeine
        case "light": self = .light
        case "alcohol": self = .alcohol
        case "social": self = .social
        case "time": self = .time
        case "breath": self = .breath
        case "screen": self = .screen
        case "energy": self = .energy
        case "digestion": self = .digestion
        default: self = .other
        }
    }

    /// A small gesture, by the content's `habit_hint`.
    init(hint: String?) {
        switch hint?.lowercased() {
        case "bedtime", "wake_time", "wind_down", "nap", "nsdr": self = .sleep
        case "walk", "walk_after_meal", "movement_break": self = .move
        case "protein", "protein_breakfast": self = .protein
        case "fibre", "slow_eating", "food_notes": self = .food
        case "hydration": self = .water
        case "caffeine", "caffeine_cutoff": self = .caffeine
        case "daylight": self = .light
        case "breathwork", "meditation": self = .breath
        case "gratitude": self = .mood
        case "social": self = .social
        case "focus_block": self = .focus
        case "calendar_gap", "plan_tomorrow": self = .time
        default: self = .other
        }
    }

    /// A signal's own colour.
    init(_ key: SignalAboutKey) {
        switch key {
        case .sleep: self = .sleep
        case .energy: self = .energy
        case .focus: self = .focus
        case .mood: self = .mood
        case .stress: self = .stress
        case .digestion: self = .digestion
        case .score: self = .other
        }
    }

    struct Ground: Sendable, Equatable {
        /// Top to bottom: at 0, `middle`, `late` and 1.
        let base: [UInt32]
        let middle: Double
        let late: Double
        /// The light at the bottom right, and the breath of colour at the top left.
        let light: UInt32
        let breath: UInt32
    }

    var ground: Ground {
        func make(_ a: UInt32, _ b: UInt32, _ c: UInt32, _ d: UInt32, light: UInt32, breath: UInt32) -> Ground {
            Ground(base: [a, b, c, d], middle: 0.4, late: 0.78, light: light, breath: breath)
        }
        switch self {
        case .energy: return make(0x823402, 0x9A4704, 0xA05206, 0x864804, light: 0xF0AA2A, breath: 0x842208)
        case .sleep: return make(0x2A2A8E, 0x4A3AB0, 0x6A48C0, 0x7650C8, light: 0xB48CFF, breath: 0x285AD2)
        case .stress: return make(0x12426E, 0x1A648E, 0x286E86, 0x317488, light: 0x78C8D2, breath: 0x5254A8)
        case .mood: return make(0x6A2A98, 0x9A3292, 0xA23F84, 0xAB4580, light: 0xFF96C8, breath: 0x503CC8)
        case .focus: return make(0x3A4590, 0x6E4478, 0x934437, 0xA24D27, light: 0xFFB860, breath: 0x5474CE)
        case .food, .digestion: return make(0x0E4A45, 0x176651, 0x2B704A, 0x456F33, light: 0xCECE58, breath: 0x289696)
        case .move: return make(0x82280E, 0xA43B15, 0xA74815, 0x904011, light: 0xFFA64E, breath: 0x9A2440)
        case .water: return make(0x17306F, 0x1C5490, 0x1D6B8B, 0x21747D, light: 0x62D6CE, breath: 0x5262E0)
        case .caffeine: return make(0x38200F, 0x583318, 0x754622, 0x82522A, light: 0xDCA868, breath: 0x7A2A14)
        case .light: return make(0x6E4002, 0x825304, 0x815806, 0x6E4B05, light: 0xE8BE50, breath: 0xA04410)
        case .alcohol: return make(0x460C24, 0x701832, 0x922A40, 0xA04450, light: 0xF08A78, breath: 0x6A2A8A)
        case .social: return make(0x74204E, 0x9C345A, 0xA64251, 0xA54A46, light: 0xFFB090, breath: 0x8A3CBE)
        case .time: return make(0x1E2C44, 0x344A68, 0x445E76, 0x4C6478, light: 0xA8C8DC, breath: 0x3A4CA0)
        case .breath: return make(0x0E3D55, 0x145D74, 0x196870, 0x2A6C64, light: 0x7CC8AC, breath: 0x2C78BE)
        case .screen: return make(0x16133F, 0x2A2266, 0x47358C, 0x5C4AA0, light: 0x9C7BE8, breath: 0x3A4CC0)
        case .protein: return make(0x571450, 0x93286A, 0xB23C4E, 0xB44C3C, light: 0xFF9660, breath: 0x963CBE)
        case .low: return make(0x1C2F8C, 0x46379F, 0x7244B4, 0x8E52BE, light: 0xE28CF0, breath: 0x3C78F0)
        case .other: return make(0x173F3A, 0x1B4939, 0x1D5137, 0x306341, light: 0x96C478, breath: 0x3C8C8C)
        }
    }

    /// The two ends of a thin bar on the cream sheet, brighter than the ground.
    var bar: (from: UInt32, to: UInt32) {
        switch self {
        case .energy: (0xDC4A10, 0xFFC432)
        case .sleep: (0x4A3AB0, 0xB49AFF)
        case .stress: (0x185CA8, 0x3AA8BE)
        case .mood: (0x5B45DC, 0xE858B8)
        case .focus: (0x4C62C4, 0xF5742A)
        case .food, .digestion: (0x176651, 0x9CC25A)
        case .move: (0xF4604A, 0xFFB25C)
        case .water: (0x2B4FB8, 0x5CCBD0)
        case .caffeine: (0x583318, 0xC08A54)
        case .light: (0xD98A10, 0xFFDC64)
        case .alcohol: (0x701832, 0xE0707C)
        case .social: (0x9C345A, 0xFF9C80)
        case .time: (0x344A68, 0x8FB0C8)
        case .breath: (0x15627A, 0x7ED0B8)
        case .screen: (0x2A2266, 0x9C7BE8)
        case .protein: (0x9A2F78, 0xFF8A5C)
        case .low: (0x3C78F0, 0xE28CF0)
        case .other: (0x2E5438, 0x7FB48C)
        }
    }
}
