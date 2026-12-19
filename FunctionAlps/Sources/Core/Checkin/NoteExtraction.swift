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

    /// The daily check-in's own markers (sleep is the morning's, and a wearable's), plus the digestion.
    static let dims: [DimKey] = [.energy, .mood, .stress]
    /// The ENERGY spec's twins of the context catalog: hidden on the daily screen (`CheckinSectionsView.catalogOwned`).
    static let hiddenModules: Set<String> = ["fuelled", "drained", "day_intent", "day_priority"]

    /// A word index → the slider value whose word it is (`FunctionalSliderView`: index = round(v / 100 × 4)).
    static func value(forWordIndex i: Int) -> Double? { (0...4).contains(i) ? Double(i) * 25 : nil }

    // MARK: The menu

    static func menu(includeDigestion: Bool) -> Menu {
        var sliders: [Menu.Slider] = []
        var modules: [Menu.Module] = []
        for key in dims {
            let spec = FunctionalSchema.spec(key)
            for s in spec.sliders { sliders.append(.init(path: "\(key.rawValue).\(s.key)", label: s.label, words: s.words)) }
            modules += menuModules(prefix: key.rawValue, spec.pills.filter { !hiddenModules.contains($0.key) }.map { ($0.key, $0.title ?? $0.key, $0.single, $0.options) })
        }
        if includeDigestion {
            for spec in GutSchema.dimensions {
                let prefix = "gut.\(spec.key.rawValue)"
                sliders.append(.init(path: "\(prefix).\(spec.slider.key)", label: spec.slider.label, words: spec.slider.words))
                modules += menuModules(prefix: prefix, spec.pills.map { ($0.key, $0.title, false, $0.options) })
            }
        }
        return Menu(sliders: sliders, modules: modules)
    }

    /// One question per title: mood asks "How did it show up?" three ways (bright, low, mixed); the model sees the
    /// widest one, and `apply` files the keys under whichever of the three is on screen.
    private static func menuModules(prefix: String, _ list: [(key: String, title: String, single: Bool, options: [PillOption])]) -> [Menu.Module] {
        var byTitle: [String: Menu.Module] = [:]
        var order: [String] = []
        for m in list {
            let module = Menu.Module(path: "\(prefix).\(m.key)", title: m.title, single: m.single, options: m.options.map { .init(key: $0.key, label: $0.label) })
            if let existing = byTitle[m.title] {
                if module.options.count > existing.options.count { byTitle[m.title] = module }
            } else {
                byTitle[m.title] = module
                order.append(m.title)
            }
        }
        return order.compactMap { byTitle[$0] }
    }

    // MARK: Applying

    struct Applied: Equatable {
        var answers: FunctionalAnswers
        var gut: GutAnswerSet
        /// The paths filled from the note ("energy.body", "gut.comfort.symptoms") — what the screen counts and marks.
        var filled: [String]
    }

    static func apply(_ p: Proposal, answers: FunctionalAnswers, gut: GutAnswerSet?) -> Applied {
        var out = Applied(answers: answers, gut: gut ?? .blank, filled: [])

        for key in dims {
            var a = out.answers[key] ?? .empty
            let spec = FunctionalSchema.spec(key)
            for s in spec.sliders where a.sliders[s.key] == nil {
                if let i = p.sliders["\(key.rawValue).\(s.key)"], let v = value(forWordIndex: i) {
                    a.sliders[s.key] = v
                    out.filled.append("\(key.rawValue).\(s.key)")
                }
            }
            // Pills only on questions the (possibly just filled) answers now show, and only if still unanswered.
            let visible = spec.pills.filter { !hiddenModules.contains($0.key) && $0.when(a) }
            for module in visible where (a.pills[module.key] ?? []).isEmpty {
                let keys = proposedKeys(p, prefix: key.rawValue, title: module.title ?? module.key, in: spec.pills.map { ($0.key, $0.title ?? $0.key) },
                                        allowed: module.options, single: module.single)
                if !keys.isEmpty {
                    a.pills[module.key] = keys
                    out.filled.append("\(key.rawValue).\(module.key)")
                }
            }
            out.answers[key] = a
        }

        guard gut != nil else { return out }
        for spec in GutSchema.dimensions {
            let prefix = "gut.\(spec.key.rawValue)"
            var a = out.gut[spec.key] ?? .empty
            if a.sliders[spec.slider.key] == nil, let i = p.sliders["\(prefix).\(spec.slider.key)"], let v = value(forWordIndex: i) {
                a.sliders[spec.slider.key] = v
                out.filled.append("\(prefix).\(spec.slider.key)")
            }
            // A pill can open the next question ("What felt off?" → "When?"), so walk the modules in order.
            for module in spec.pills where module.when(a) && (a.pills[module.key] ?? []).isEmpty {
                let keys = proposedKeys(p, prefix: prefix, title: module.title, in: spec.pills.map { ($0.key, $0.title) }, allowed: module.options, single: false)
                if !keys.isEmpty {
                    a.pills[module.key] = keys
                    out.filled.append("\(prefix).\(module.key)")
                }
            }
            out.gut[spec.key] = a
        }
        return out
    }

    /// "Undo": clears exactly the answers a fill set, by path; everything else the member answered stays.
    static func remove(_ paths: [String], answers: FunctionalAnswers, gut: GutAnswerSet?) -> (answers: FunctionalAnswers, gut: GutAnswerSet?) {
        var a = answers
        var g = gut
        for path in paths {
            let parts = path.split(separator: ".").map(String.init)
            if parts.count == 2, let dim = DimKey(rawValue: parts[0]) {
                a[dim]?.sliders[parts[1]] = nil
                a[dim]?.pills[parts[1]] = nil
            } else if parts.count == 3, parts[0] == "gut", let dim = GutDimKey(rawValue: parts[1]) {
                g?[dim]?.sliders[parts[2]] = nil
                g?[dim]?.pills[parts[2]] = nil
            }
        }
        return (a, g)
    }

    /// The keys proposed for any module of this title in this dimension, kept to the visible module's own options.
    private static func proposedKeys(_ p: Proposal, prefix: String, title: String, in modules: [(key: String, title: String)],
                                     allowed: [PillOption], single: Bool) -> [String] {
        let allowedKeys = Set(allowed.map(\.key))
        var keys: [String] = []
        for m in modules where m.title == title {
            for k in p.pills["\(prefix).\(m.key)"] ?? [] where allowedKeys.contains(k) && !keys.contains(k) { keys.append(k) }
        }
        return single ? Array(keys.prefix(1)) : keys
    }
}
