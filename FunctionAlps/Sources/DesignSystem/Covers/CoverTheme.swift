import Foundation

/// The colours a cover stands on (approved mockup "Library", 2026-12-23): ten themes, plus coffee for the reads about it and the
/// app's own green for a read that names no theme. Pure values, so their contrast with white is tested.
enum CoverTheme: String, CaseIterable, Sendable, Hashable {
    case sleep, energy, focus, mood, digestion, stress, movement, nutrition, breathing, daylight
    case caffeine, foundations

    struct Ground: Sendable, Equatable {
        /// Top to bottom, at `Ground.stops`.
        let base: [UInt32]
        /// The soft light behind the drawing, and the breath of colour in the top left corner.
        let light: UInt32
        let breath: UInt32

        static let stops: [Double] = [0, 0.4, 0.78, 1]
        /// How strong the lights are: low enough for white words anywhere on the cover.
        static let lamp: Double = 0.18
        static let corner: Double = 0.12
        static let breathing: Double = 0.5
        /// The shade that rises from the foot, where the words stand.
        static let shade: Double = 0.2
        static let shadeFrom: Double = 0.54
        static let shadeColor: UInt32 = 0x080A1E
    }

    var ground: Ground {
        switch self {
        case .sleep: Ground(base: [0x2A2A8E, 0x4A3AB0, 0x6A48C0, 0x7650C8], light: 0xB48CFF, breath: 0x285AD2)
        case .energy: Ground(base: [0x6A4000, 0x865700, 0x8A5B00, 0x704A00], light: 0xFFCC28, breath: 0x963C00)
        case .focus: Ground(base: [0x7A3006, 0x994608, 0xA04D08, 0x844006], light: 0xFFB054, breath: 0x781E3C)
        case .mood: Ground(base: [0x6A2A98, 0x9A3292, 0xA23F84, 0xAB4580], light: 0xFF96C8, breath: 0x503CC8)
        case .digestion: Ground(base: [0x0E4A45, 0x176651, 0x2B704A, 0x456F33], light: 0xCECE58, breath: 0x289696)
        case .stress: Ground(base: [0x12426E, 0x185D86, 0x24667F, 0x2B697C], light: 0x78C8D2, breath: 0x5254A8)
        case .movement: Ground(base: [0x661030, 0x981E30, 0xA53028, 0x862C16], light: 0xFF8260, breath: 0x5A1E78)
        case .nutrition: Ground(base: [0x1F440E, 0x3A5F12, 0x4C6713, 0x446010], light: 0xCEE660, breath: 0x14643C)
        case .breathing: Ground(base: [0x0E3D55, 0x145D74, 0x196870, 0x2A6C64], light: 0x7CC8AC, breath: 0x2C78BE)
        case .daylight: Ground(base: [0x35468C, 0x80467A, 0xA5503A, 0x87550F], light: 0xFFC482, breath: 0x3C60BE)
        case .caffeine: Ground(base: [0x38200F, 0x583318, 0x754622, 0x82522A], light: 0xDCA868, breath: 0x7A2A14)
        case .foundations: Ground(base: [0x173F3A, 0x1B4939, 0x1D5137, 0x306341], light: 0x96C478, breath: 0x3C8C8C)
        }
    }

    /// The theme's ink on a pale cover (a lesson still to come) and on the cream.
    var ink: UInt32 { ground.base[1] }
}

/// The cover of an article, a lesson or a track: its colours and its drawing. Which one it gets: `LibraryCovers`.
struct LibraryCover: Hashable, Sendable {
    let theme: CoverTheme
    let art: CoverArtKind
}
