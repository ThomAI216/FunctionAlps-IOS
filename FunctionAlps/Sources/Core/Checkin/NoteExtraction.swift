import Foundation

/// "Tell us about your day" → the daily check-in's answers those words already give (owner, 2026-12-18).
///
/// The phone builds the MENU from `FunctionalSchema` / `GutSchema` (the one source of the questions) and sends it with
/// the note to `checkin-extract` (sovereign Qwen on Infomaniak). What comes back is applied here, and only where the
/// member has not answered yet: a slider they moved, or a question they already picked pills for, is never touched.
/// Nothing is scored or interpreted; their words become the answers they would have picked, and they can change
/// any of them before Save.
enum NoteExtraction {
    struct Menu: Encodable, Sendable, Equatable {
        struct Slider: Encodable, Sendable, Equatable { let path: String; let label: String; let words: [String] }
        struct Option: Encodable, Sendable, Equatable { let key: String; let label: String }
        struct Module: Encodable, Sendable, Equatable { let path: String; let title: String; let single: Bool; let options: [Option] }
        let sliders: [Slider]
        let modules: [Module]
    }

    /// What `checkin-extract` returned: a word index (0–4) per slider path, option keys per pill path.
    /// On the wire it is two LISTS (`[{path, index}]`, `[{path, keys}]`): the app's decoder converts snake_case keys,
    /// dictionary keys included, so "energy.worst_dip" sent as a key would arrive as "energy.worstDip".
    struct Proposal: Decodable, Sendable, Equatable {
        var sliders: [String: Int] = [:]
        var pills: [String: [String]] = [:]
        var isEmpty: Bool { sliders.isEmpty && pills.isEmpty }

        init(sliders: [String: Int] = [:], pills: [String: [String]] = [:]) {
            self.sliders = sliders
            self.pills = pills
        }

        private struct SliderRow: Decodable { let path: String; let index: Int }
        private struct PillRow: Decodable { let path: String; let keys: [String] }
        private enum CodingKeys: String, CodingKey { case sliders, pills }

        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            for row in try c.decodeIfPresent([SliderRow].self, forKey: .sliders) ?? [] { sliders[row.path] = row.index }
            for row in try c.decodeIfPresent([PillRow].self, forKey: .pills) ?? [] { pills[row.path] = row.keys }
        }
    }

    /// A word index → the slider value whose word it is: 0, 25, 50, 75, 100.
    static func value(forWordIndex i: Int) -> Double? { (0...4).contains(i) ? Double(i) * 25 : nil }
}
