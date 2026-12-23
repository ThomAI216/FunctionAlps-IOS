import Foundation

/// The words around the search, the bank and the pack. What a supplement does, or when it is best taken, is never said here: those
/// sentences come approved from the practice (`SupplementTip`).
extension SupplementWords {
    // MARK: Who looked at it

    /// Nil when there is nothing to say: the member's own words, or their own label.
    static func isChecked(_ product: SupplementProduct) -> Bool? {
        if let reviewed = product.reviewed { return reviewed }
        switch product.source {
        case .web, .nih, .openFoodFacts: return false
        case .label, .catalogue, .typed: return nil
        }
    }

    static func checked(_ yes: Bool) -> String {
        yes ? String(localized: "supp.checked.yes", defaultValue: "Checked by our team") : String(localized: "supp.checked.no", defaultValue: "Not yet checked by our team")
    }

    // MARK: What the pack says

    static func form(_ form: SupplementUse.Form) -> String? {
        switch form {
        case .capsule: String(localized: "supp.form.capsule", defaultValue: "Capsule")
        case .tablet: String(localized: "supp.form.tablet", defaultValue: "Tablet")
        case .softgel: String(localized: "supp.form.softgel", defaultValue: "Soft capsule")
        case .powder: String(localized: "supp.form.powder", defaultValue: "Powder")
        case .drops: String(localized: "supp.form.drops", defaultValue: "Drops")
        case .liquid: String(localized: "supp.form.liquid", defaultValue: "Liquid")
        case .gummy: String(localized: "supp.form.gummy", defaultValue: "Gummy")
        case .sachet: String(localized: "supp.form.sachet", defaultValue: "Sachet")
        case .spray: String(localized: "supp.form.spray", defaultValue: "Spray")
        case .other: nil
        }
    }

    /// "Powder, in cold water", "Drops, under the tongue". Only what the pack says.
    static func use(_ use: SupplementUse?) -> String? {
        guard let use else { return nil }
        let parts = [use.form.flatMap(form), taking(use)].compactMap { $0 }
        guard let first = parts.first else { return nil }
        guard parts.count > 1 else { return first.prefix(1).uppercased() + first.dropFirst() }
        return parts.joined(separator: ", ")
    }

    private static func taking(_ use: SupplementUse) -> String? {
        switch use.takenAs {
        case .water:
            switch use.temperature {
            case .cold: String(localized: "supp.use.cold", defaultValue: "in cold water")
            case .warm: String(localized: "supp.use.warm", defaultValue: "in warm water")
            case .hot: String(localized: "supp.use.hot", defaultValue: "in hot water")
            case .any, nil: String(localized: "supp.use.water", defaultValue: "in water")
            }
        case .food: String(localized: "supp.use.food", defaultValue: "mixed into food")
        case .tongue: String(localized: "supp.use.tongue", defaultValue: "under the tongue")
        case .swallow: String(localized: "supp.use.swallow", defaultValue: "to swallow")
        case .other, nil: nil
        }
    }

    // MARK: What for

    static func purpose(_ purpose: SupplementPurpose) -> String {
        switch purpose {
        case .sleep: String(localized: "supp.purpose.sleep", defaultValue: "Sleep")
        case .recovery: String(localized: "supp.purpose.recovery", defaultValue: "Recovery")
        case .training: String(localized: "supp.purpose.training", defaultValue: "Training")
        case .focus: String(localized: "supp.purpose.focus", defaultValue: "Focus")
        case .energy: String(localized: "supp.purpose.energy", defaultValue: "Energy")
        case .digestion: String(localized: "supp.purpose.digestion", defaultValue: "Digestion")
        case .immunity: String(localized: "supp.purpose.immunity", defaultValue: "Immunity")
        case .skinHair: String(localized: "supp.purpose.skinHair", defaultValue: "Skin and hair")
        case .bonesJoints: String(localized: "supp.purpose.bonesJoints", defaultValue: "Bones and joints")
        case .general: String(localized: "supp.purpose.general", defaultValue: "General health")
        case .practitioner: String(localized: "supp.purpose.practitioner", defaultValue: "My practitioner asked me to")
        case .other: String(localized: "supp.purpose.other", defaultValue: "Something else")
        }
    }

    // MARK: Today

    static func takenToday(_ taken: Int, of count: Int) -> String {
        String(localized: "supp.today.ofTaken", defaultValue: "\(taken) of \(count) taken today")
    }

    // MARK: The approved sentences

    static func tip(_ tip: SupplementTip) -> String {
        if tip.text.isEmpty, tip.emptyStomach { return String(localized: "supp.tips.emptyStomach", defaultValue: "Best on an empty stomach.") }
        return tip.text
    }

    /// The words of care come last, whatever the order they were sent in.
    static func inOrder(_ tips: [SupplementTip]) -> [SupplementTip] { tips.filter { $0.kind != .caution } + tips.filter { $0.kind == .caution } }

    // MARK: The web search

    static func hunting(_ status: SupplementLookup.Status) -> String {
        switch status {
        case .searching: String(localized: "supp.hunt.searching", defaultValue: "I'm searching the web for it")
        case .reading: String(localized: "supp.hunt.reading", defaultValue: "I'm reading its label")
        case .queued, .done, .notFound, .failed: String(localized: "supp.hunt.queued", defaultValue: "I'm about to start")
        }
    }

    static var stillLooking: String { String(localized: "supp.hunt.still", defaultValue: "Composition on its way") }

    static var teamIsLookingAtAll: String {
        String(localized: "supp.tips.noneOfThese", defaultValue: "Our team is looking at the best moment for these.")
    }

    static var teamIsLooking: String {
        String(localized: "supp.tips.none", defaultValue: "Our team is looking at the best moment for this one.")
    }
}

extension SupplementLogic {
    /// What to take next: this moment's, else a later one's, else what was left earlier today. Nil when everything is taken.
    static func next(_ rows: [Row], at now: SupplementMoment) -> (moment: SupplementMoment, rows: [Row])? {
        let waiting = Set(rows.filter { !$0.taken }.map(\.moment))
        func distance(_ m: SupplementMoment) -> Int { m.rank >= now.rank ? m.rank - now.rank : 10 + m.rank }
        guard let moment = waiting.min(by: { distance($0) < distance($1) }) else { return nil }
        return (moment, rows.filter { $0.moment == moment })
    }
}
