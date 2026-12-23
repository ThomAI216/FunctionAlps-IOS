import Foundation

/// One follow-up question of a card, ready to draw.
struct CheckinQuestion: Sendable, Equatable, Identifiable {
    let path: String
    let title: String
    let single: Bool
    let options: [PillOption]
    var id: String { path }
}

/// What opens under "Tell us more".
enum CheckinItem: Sendable, Identifiable {
    case question(CheckinQuestion)
    case slider(path: String, spec: SliderSpec)
    /// How often, and which type.
    case stool
    /// "Anything serious to flag?"
    case flags

    var id: String {
        switch self {
        case .question(let q): q.path
        case .slider(let path, _): "slider." + path
        case .stool: "stool"
        case .flags: "flags"
        }
    }
}

extension CheckinSheet {
    /// A card's follow-ups for the answers it holds now. Empty = nothing to add, so the card offers nothing.
    func items(_ card: SignalKind) -> [CheckinItem] {
        switch card {
        case .sleep: return sleepQuestions.map(CheckinItem.question)
        // In the morning, what is behind the three feelings is asked once, on its own card (`influences`).
        case .motivation: return []
        case .mood: return kind == .morning ? [] : moodItems
        case .energy: return kind == .morning ? [] : energyItems
        case .focus: return FunctionalSchema.bandLevel(slider("energy.mind")) == .low ? [.question(Self.dip)] : []
        case .stress: return stressItems
        case .digestion: return digestionItems
        }
    }

    /// The line beside "Tell us more": what was picked, else the first thing it would ask.
    func teaser(_ card: SignalKind) -> String {
        var labels: [String] = []
        var first: String?
        for item in items(card) {
            switch item {
            case .question(let q):
                let keys = Set(picked(q.path))
                labels += q.options.filter { keys.contains($0.key) }.map(\.label)
                if first == nil { first = q.title }
            case .slider(_, let spec): if first == nil { first = spec.label }
            case .stool: break
            case .flags: if first == nil { first = String(localized: "gut.redflags.title", defaultValue: "Anything serious to flag?") }
            }
        }
        return labels.isEmpty ? first ?? "" : labels.joined(separator: ", ")
    }

    /// Only what was picked, nil when nothing was.
    func said(_ card: SignalKind) -> String? {
        let labels = items(card).flatMap { item -> [String] in
            guard case .question(let q) = item else { return [] }
            let keys = Set(picked(q.path))
            return q.options.filter { keys.contains($0.key) }.map(\.label)
        }
        return labels.isEmpty ? nil : labels.joined(separator: ", ")
    }

    // MARK: Sleep

    static let latency = CheckinQuestion(path: "sleep.latency", title: String(localized: "sleep.latency", defaultValue: "Time to fall asleep"), single: true, options: FunctionalSchema.latencyOptions)
    static let wakeCount = CheckinQuestion(path: "sleep.wakeCount", title: String(localized: "sleep.wakeCount", defaultValue: "Woke during the night"), single: true, options: FunctionalSchema.wakeCountOptions)

    private var sleepQuestions: [CheckinQuestion] {
        let spec = FunctionalSchema.sleep
        let late = NightRange.isLate(bed)
        func ask(_ key: String, when force: Bool = false) -> CheckinQuestion? {
            spec.pills.first { $0.key == key && (force || $0.when(night)) }.map { Self.question($0, "sleep") }
        }
        return [late ? ask("kept_up", when: true) : nil, Self.latency, late ? nil : ask("kept_up"), ask("wind_down"), Self.wakeCount, ask("woke_why"),
                ask("wake_recovery"), ask("wake_helped")].compactMap { $0 }
    }

    // MARK: The day

    private var energyItems: [CheckinItem] {
        guard let band = FunctionalSchema.bandLevel(slider("energy.body")) else { return [] }
        var out: [CheckinItem] = []
        // A low energy asks when it dipped; when the focus was low too, the focus card asks it.
        if band == .low, FunctionalSchema.bandLevel(slider("energy.mind")) != .low { out.append(.question(Self.dip)) }
        if band != .low { out.append(.question(Self.catalogQuestion(.fuelled))) }
        if band != .high { out.append(.question(Self.catalogQuestion(.drained))) }
        return out
    }

    private var moodItems: [CheckinItem] {
        guard slider("mood.mood") != nil else { return [] }
        let mood = answers[.mood] ?? .empty
        return FunctionalSchema.mood.pills.filter { $0.when(mood) }.map { .question(Self.question($0, "mood")) }
    }

    private var stressItems: [CheckinItem] {
        guard slider("stress.calm") != nil else { return [] }
        let stress = answers[.stress] ?? .empty
        return FunctionalSchema.stress.pills.filter { $0.when(stress) }.map { .question(Self.question($0, "stress")) }
    }

    private var digestionItems: [CheckinItem] {
        // "Anything serious to flag?" never waits for an answer.
        guard slider("gut.comfort.comfort") != nil else { return [.flags] }
        func asks(_ spec: GutDimensionSpec) -> [CheckinItem] {
            GutSchema.visiblePills(spec, gut[spec.key] ?? .empty).map { .question(Self.question($0, "gut." + spec.key.rawValue)) }
        }
        let stool = GutSchema.stool, reactions = GutSchema.reactions
        return asks(GutSchema.comfort) + [.stool, .slider(path: "gut.stool.ease", spec: stool.slider)] + asks(stool)
            + [.slider(path: "gut.reactions.reactions", spec: reactions.slider)] + asks(reactions) + [.flags]
    }

    private static var dip: CheckinQuestion {
        CheckinQuestion(path: "energy.worst_dip", title: String(localized: "pills.worst_dip", defaultValue: "When was the dip?"), single: false, options: FunctionalSchema.timesOfDay)
    }

    private static func catalogQuestion(_ group: PillGroup) -> CheckinQuestion {
        let title = group == .fuelled ? String(localized: "pills.fuelled", defaultValue: "What fuelled you?") : String(localized: "pills.drained", defaultValue: "What drained you?")
        return CheckinQuestion(path: "catalog." + group.rawValue, title: title, single: false,
                               options: PillCatalog.pills(for: group, slot: .evening).map { PillOption(key: $0.key, label: $0.label) })
    }

    private static func question(_ m: PillModule, _ prefix: String) -> CheckinQuestion {
        CheckinQuestion(path: prefix + "." + m.key, title: m.title ?? "", single: m.single, options: m.options)
    }
    private static func question(_ metric: DayFeelingSchema.Metric, _ ask: DayFeelingSchema.Ask) -> CheckinQuestion {
        CheckinQuestion(path: "feeling." + DayFeelingSchema.groupKey(metric, ask), title: DayFeelingSchema.title(ask), single: false, options: DayFeelingSchema.options(metric, ask))
    }
    private static func question(_ m: GutPillModule, _ prefix: String) -> CheckinQuestion {
        CheckinQuestion(path: prefix + "." + m.key, title: m.title, single: false, options: m.options)
    }

    // MARK: "Tell me": the page as a menu, and the words applied to it

    /// The three ways mood asks "How did it show up?" are one question to the reader: the widest of them.
    private static let flavours = ["mood.flavour_pos", "mood.flavour_neg", "mood.flavour_mix"]

    static func menu(_ kind: Kind) -> NoteExtraction.Menu {
        var sliders: [NoteExtraction.Menu.Slider] = []
        var questions: [CheckinQuestion] = [latency, wakeCount]
        func add(_ prefix: String, _ spec: SliderSpec) { sliders.append(.init(path: prefix + "." + spec.key, label: spec.label, words: spec.words)) }

        for s in FunctionalSchema.sleep.sliders { add("sleep", s) }
        questions += FunctionalSchema.sleep.pills.map { question($0, "sleep") }
        switch kind {
        case .morning:
            for metric in DayFeelingSchema.Metric.allCases {
                add("feeling", DayFeelingSchema.slider(metric))
                questions += [question(metric, .why), question(metric, .helped)]
            }
            for s in FunctionalSchema.energy.sliders where s.key == "mind" { add("energy", s) }
        case .daily:
            for s in FunctionalSchema.energy.sliders { add("energy", s) }
            for s in FunctionalSchema.mood.sliders { add("mood", s) }
            questions += [catalogQuestion(.fuelled), catalogQuestion(.drained)]
            questions += FunctionalSchema.mood.pills.map { question($0, "mood") }.filter { $0.path == "mood.flavour_mix" || !flavours.contains($0.path) }
        }
        for s in FunctionalSchema.stress.sliders { add("stress", s) }
        questions += FunctionalSchema.stress.pills.map { question($0, "stress") }
        questions.append(dip)
        for spec in GutSchema.dimensions {
            add("gut." + spec.key.rawValue, spec.slider)
            questions += spec.pills.map { question($0, "gut." + spec.key.rawValue) }
        }
        return NoteExtraction.Menu(sliders: sliders, modules: questions.map { q in
            .init(path: q.path, title: q.title, single: q.single, options: q.options.map { .init(key: $0.key, label: $0.label) })
        })
    }

    /// Fills only what is still open: a slider the member moved, or a question they answered, is never touched.
    /// Returns the paths filled, in the order the page shows them.
    mutating func fill(from proposal: NoteExtraction.Proposal) -> [String] {
        var filled: [String] = []
        for slider in Self.menu(kind).sliders where self.slider(slider.path) == nil {
            if let i = proposal.sliders[slider.path], let value = NoteExtraction.value(forWordIndex: i) {
                setSlider(slider.path, value)
                filled.append(slider.path)
            }
        }
        // An answer can open the next question ("What felt off?" then "When?"): look again until nothing new opens.
        var found = true
        for question in influences where picked(question.path).isEmpty {
            guard let ask = DayFeelingSchema.Ask(influencePath: question.path) else { continue }
            let said = feelingMetrics(asking: ask).flatMap { proposal.pills["feeling." + DayFeelingSchema.groupKey($0, ask)] ?? [] }
            let keys = Set(said.map { DayFeelingSchema.shared($0, among: question.options) })
            let picks = question.options.map(\.key).filter(keys.contains)
            guard !picks.isEmpty else { continue }
            setPicked(question.path, picks)
            filled.append(question.path)
        }
        while found {
            found = false
            for card in Self.cards(kind) + Self.hidden(kind) {
                for case .question(let q) in items(card) where picked(q.path).isEmpty {
                    let said = Self.flavours.contains(q.path) ? "mood.flavour_mix" : q.path
                    let allowed = Set(q.options.map(\.key))
                    let keys = (proposal.pills[said] ?? []).filter { allowed.contains($0) }
                    guard !keys.isEmpty else { continue }
                    setPicked(q.path, q.single ? Array(keys.prefix(1)) : keys)
                    filled.append(q.path)
                    found = true
                }
            }
        }
        return filled
    }

    /// "Undo": clears exactly what the words filled.
    mutating func clear(_ paths: [String]) {
        let sliders = Set(Self.menu(kind).sliders.map(\.path))
        // The choices first: once its slider is gone, "What influenced all of this?" no longer knows whose they were.
        for path in paths where !sliders.contains(path) { setPicked(path, []) }
        for path in paths where sliders.contains(path) { setSlider(path, nil) }
    }

    /// The card a path belongs to.
    static func card(of path: String) -> SignalKind {
        switch path {
        case "energy.mind", "energy.worst_dip": .focus
        case _ where path.hasPrefix("sleep."): .sleep
        case _ where path.hasPrefix("feeling.motivation"): .motivation
        case _ where path.hasPrefix("feeling.mood"), _ where path.hasPrefix("mood."): .mood
        case _ where path.hasPrefix("stress."): .stress
        case _ where path.hasPrefix("gut."): .digestion
        default: .energy
        }
    }

    /// "Energy 8 · Daylight": what the words filled, for the strip at the bottom of the page.
    func summary(of paths: [String]) -> String {
        var out: [String] = []
        for path in paths {
            if let card = SignalKind.allCases.first(where: { Self.path($0, kind) == path }), let step = step(card) {
                out.append("\(SignalText.title(card)) \(card.shown(step))")
                continue
            }
            var asked = influences
            for case .question(let q) in items(Self.card(of: path)) { asked.append(q) }
            for q in asked where q.path == path {
                let keys = Set(picked(path))
                out += q.options.filter { keys.contains($0.key) }.map(\.label)
            }
            // A slider inside a card ("Ease"), named even while its card is still closed.
            if let spec = Self.menu(kind).sliders.first(where: { $0.path == path }), let value = slider(path) {
                out.append("\(spec.label) \(FeelingValues.step(Int(value.rounded())) ?? 1)")
            }
        }
        return out.joined(separator: " · ")
    }
}
