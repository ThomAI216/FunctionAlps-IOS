import Foundation

/// The words around a supplement the member added: amounts, where figures come from, days. They say what was read or told,
/// never whether it is much, little or right.
enum SupplementWords {
    // MARK: Amounts

    /// "2.5" in the phone's own number style.
    static func figure(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)))
    }

    /// The same without "1,000", for a field the member types in.
    static func plain(_ value: Double) -> String {
        value.formatted(.number.grouping(.never).precision(.fractionLength(0...4)))
    }

    /// "100 mg"; nil when the source gives no amount.
    static func amount(_ fact: SupplementFact) -> String? {
        guard let value = fact.amount else { return nil }
        guard let unit = fact.unit else { return figure(value) }
        return "\(figure(value)) \(unit)"
    }

    /// "2 capsules", "1 drop", "5 ml". A unit we have no word for stays as it was written.
    static func count(_ value: Double, unit: String?) -> String {
        guard let word = unitWord(unit, many: value > 1) else { return figure(value) }
        return "\(figure(value)) \(word)"
    }

    /// "You told us: 2 capsules"
    static func toldUs(_ value: Double, unit: String?) -> String {
        String(localized: "supp.own.toldUs", defaultValue: "You told us: \(count(value, unit: unit))")
    }

    static func unitWord(_ raw: String?, many: Bool) -> String? {
        guard let raw = SupplementPageBlocks.trimmed(raw) else { return nil }
        switch raw.lowercased() {
        case "capsule", "capsules", "cap", "caps", "softgel", "softgels", "gélule", "gélules", "kapsel", "kapseln":
            return many ? String(localized: "supp.unit.capsules", defaultValue: "capsules") : String(localized: "supp.unit.capsule", defaultValue: "capsule")
        case "tablet", "tablets", "comprimé", "comprimés", "tablette", "tabletten":
            return many ? String(localized: "supp.unit.tablets", defaultValue: "tablets") : String(localized: "supp.unit.tablet", defaultValue: "tablet")
        case "drop", "drops", "goutte", "gouttes", "tropfen":
            return many ? String(localized: "supp.unit.drops", defaultValue: "drops") : String(localized: "supp.unit.drop", defaultValue: "drop")
        case "scoop", "scoops":
            return many ? String(localized: "supp.unit.scoops", defaultValue: "scoops") : String(localized: "supp.unit.scoop", defaultValue: "scoop")
        case "sachet", "sachets":
            return many ? String(localized: "supp.unit.sachets", defaultValue: "sachets") : String(localized: "supp.unit.sachet", defaultValue: "sachet")
        case "serving", "servings":
            return many ? String(localized: "supp.unit.servings", defaultValue: "servings") : String(localized: "supp.unit.serving", defaultValue: "serving")
        default:
            return raw
        }
    }

    // MARK: The composition

    /// What the amounts count for: "In one capsule", "In one serving of 2 capsules", "In one serving".
    static func basis(_ product: SupplementProduct) -> String {
        switch product.per {
        case .unit:
            guard let word = unitWord(product.unit, many: false) else { return String(localized: "supp.basis.one", defaultValue: "In each one") }
            return String(localized: "supp.basis.unit", defaultValue: "In one \(word)")
        case .serving:
            guard let units = product.unitsPerServing, units > 0, product.unit != nil else {
                return String(localized: "supp.basis.serving", defaultValue: "In one serving")
            }
            return String(localized: "supp.basis.servingOf", defaultValue: "In one serving of \(count(units, unit: product.unit))")
        }
    }

    /// Where every figure of the list comes from.
    static func source(_ product: SupplementProduct) -> String {
        let named = SupplementPageBlocks.trimmed(product.sourceName)
        switch product.source {
        case .label: return String(localized: "supp.source.label", defaultValue: "Read on your label")
        case .catalogue: return String(localized: "supp.source.catalogue", defaultValue: "From the FunctionAlps catalogue")
        case .nih: return String(localized: "supp.source.nih", defaultValue: "From the label database of the NIH, in the United States")
        case .openFoodFacts: return String(localized: "supp.source.off", defaultValue: "From Open Food Facts")
        case .web:
            guard let named else { return String(localized: "supp.source.web", defaultValue: "From the maker's page") }
            return String(localized: "supp.source.webNamed", defaultValue: "From \(named)")
        case .typed: return String(localized: "supp.source.typed", defaultValue: "As you wrote it")
        }
    }

    static func things(_ count: Int) -> String {
        count == 1 ? String(localized: "supp.inside.one", defaultValue: "ingredient") : String(localized: "supp.inside.many", defaultValue: "ingredients")
    }

    /// "Example Nutrition · capsules"
    static func subtitle(_ product: SupplementProduct) -> String? {
        let parts = [SupplementPageBlocks.trimmed(product.brand), SupplementPageBlocks.trimmed(product.form)].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    // MARK: Whose it is

    static func giver(own: Bool) -> String {
        own ? String(localized: "supp.by.you", defaultValue: "Added by you") : String(localized: "supp.by.practitioner", defaultValue: "From your practitioner")
    }

    // MARK: Days (1 = Monday)

    static func rule(_ rule: SupplementDaysRule) -> String {
        switch rule {
        case .daily: String(localized: "supp.rhythm.daily", defaultValue: "Every day")
        case .alternate: String(localized: "supp.rhythm.alternate", defaultValue: "Every other day")
        case .weekdays: String(localized: "supp.rhythm.some", defaultValue: "Some days")
        }
    }

    static func shortWeekday(_ day: Int, calendar: Calendar = .current) -> String {
        let names = calendar.shortStandaloneWeekdaySymbols   // Sunday first
        let index = day % 7
        return names.indices.contains(index) ? names[index].replacingOccurrences(of: ".", with: "") : ""
    }

    static func weekday(_ day: Int, calendar: Calendar = .current) -> String {
        let names = calendar.standaloneWeekdaySymbols
        let index = day % 7
        return names.indices.contains(index) ? names[index] : ""
    }

    /// "Every day" · "Every other day" · "Mon, Wed, Fri"
    static func days(_ rule: SupplementDaysRule, _ days: [Int]?) -> String {
        guard rule == .weekdays, let days, !days.isEmpty else { return Self.rule(rule) }
        return Set(days).sorted().map { shortWeekday($0) }.joined(separator: ", ")
    }

    // MARK: When it does not work

    static func problem(_ error: any Error) -> String {
        if let refusal = error as? FoodLifeError {
            switch refusal {
            case .consentRequired: return String(localized: "supp.scan.error.consent", defaultValue: "To search, I need your agreement to the processing of your health data. You can give it in your consents.")
            case .aiOff: return String(localized: "supp.scan.error.off", defaultValue: "I can't search right now. You can still add it by its name.")
            case .dailyLimit: return String(localized: "supp.scan.error.limit", defaultValue: "That is all the searches for today. You can still add it by its name.")
            case .unreadable: return unreadable
            }
        }
        if error is SupplementSearchError {
            return String(localized: "supp.hunt.off", defaultValue: "I can't search the web right now. Photograph its composition, or add it by its name.")
        }
        return (error as? AppError)?.userMessage ?? AppError.unknown(detail: "supplement").userMessage
    }

    static var unreadable: String {
        String(localized: "supp.scan.error.unreadable", defaultValue: "I can't read this photo. Come closer, in good light, or type its name.")
    }
}
