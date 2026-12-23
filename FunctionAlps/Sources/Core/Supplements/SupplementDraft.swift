import Foundation

/// How long a member's own words may be: the server refuses longer ones.
private enum Longest {
    static let name = 160, brand = 120, unit = 24

    static func kept(_ text: String?, _ length: Int) -> String? {
        SupplementPageBlocks.trimmed(SupplementPageBlocks.trimmed(text).map { String($0.prefix(length)) })
    }
}

/// The recognised product while the member checks it: every line can be corrected, removed or added before anything is kept.
struct SupplementEdit: Sendable, Equatable {
    struct Line: Identifiable, Sendable, Equatable {
        let id: Int
        var fact: SupplementFact
        /// The member changed or wrote this one.
        var corrected = false
    }

    private let original: SupplementProduct
    var name: String
    var brand: String
    private(set) var lines: [Line]
    private var next: Int

    init(_ product: SupplementProduct) {
        original = product
        name = product.name
        brand = product.brand ?? ""
        lines = product.facts.enumerated().map { Line(id: $0.offset, fact: $0.element) }
        next = product.facts.count
    }

    var hasCorrections: Bool { lines.contains(where: \.corrected) }

    mutating func change(_ id: Int, name: String, amount: Double?, unit: String?) {
        guard let i = lines.firstIndex(where: { $0.id == id }), let name = Longest.kept(name, Longest.name) else { return }
        var fact = lines[i].fact
        if name != fact.name {
            // Another name is another substance: its form and its place in our nutrient list no longer hold.
            fact.form = nil
            fact.nutrientKey = nil
        }
        fact.name = name
        fact.amount = amount
        fact.unit = Longest.kept(unit, Longest.unit)
        guard fact != lines[i].fact else { return }
        lines[i].fact = fact
        lines[i].corrected = true
    }

    mutating func add(name: String, amount: Double?, unit: String?) {
        guard let name = Longest.kept(name, Longest.name) else { return }
        lines.append(Line(id: next, fact: SupplementFact(name: name, amount: amount, unit: Longest.kept(unit, Longest.unit)), corrected: true))
        next += 1
    }

    mutating func remove(_ id: Int) { lines.removeAll { $0.id == id } }

    /// The product to keep. A figure the member wrote is never passed off as the database's: the list then says "As you wrote it".
    var product: SupplementProduct {
        var product = original
        product.name = Longest.kept(name, Longest.name) ?? original.name
        product.brand = Longest.kept(brand, Longest.brand)
        product.facts = lines.map(\.fact)
        if hasCorrections {
            product.source = .typed
            product.sourceName = nil
            product.sourceUrl = nil
            product.reviewed = nil
        }
        return product
    }
}

/// "How do you take it?": what the member already does. Nothing is filled in for them, and the amount may stay empty.
struct SupplementIntake: Sendable, Equatable {
    var amount = ""
    private(set) var moments: Set<SupplementMoment> = []
    var rule: SupplementDaysRule = .daily
    private(set) var weekdays: Set<Int> = []
    var remind = true
    /// "What do you take it for?" Skipped = nil.
    var purpose: SupplementPurpose?

    init() {}

    /// The answers already given, to change them.
    init(_ s: Supplement) {
        amount = s.unitsPerMoment.map { $0 > 0 ? SupplementWords.plain($0) : "" } ?? ""
        moments = Set(s.slots)
        rule = s.rule
        weekdays = Set((s.daysOfWeek ?? []).filter { (1...7).contains($0) })
        remind = s.remind ?? false
        purpose = s.purpose
    }

    /// "Any time" stands alone; a real moment replaces it.
    mutating func toggle(_ moment: SupplementMoment) {
        if moments.contains(moment) { moments.remove(moment); return }
        if moment == .day { moments = [.day] } else { moments.remove(.day); moments.insert(moment) }
    }

    mutating func toggle(weekday: Int) {
        guard (1...7).contains(weekday) else { return }
        if weekdays.contains(weekday) { weekdays.remove(weekday) } else { weekdays.insert(weekday) }
    }

    /// A reminder needs a moment of the day.
    var canRemind: Bool { moments.contains { SupplementMoment.timed.contains($0) } }

    /// Written, and not a number we can keep. Empty is an answer, not a mistake.
    var amountIsOdd: Bool { SupplementPageBlocks.trimmed(amount) != nil && units == nil }

    var units: Double? { Self.parse(amount).flatMap { $0 > 0 && $0 <= 500 ? $0 : nil } }

    var isComplete: Bool { !moments.isEmpty && !amountIsOdd && (rule != .weekdays || !weekdays.isEmpty) }

    /// Nil until the moments (and the days, when only some) are chosen.
    /// `lookupId`: the web search that completes this one later.
    func draft(_ product: SupplementProduct, lookupId: String? = nil) -> OwnSupplementDraft? {
        guard isComplete else { return nil }
        return OwnSupplementDraft(product: product, units: units, moments: moments.sorted { $0.rank < $1.rank }, daysRule: rule,
                                  daysOfWeek: rule == .weekdays ? weekdays.sorted() : nil, remind: remind && canRemind, planId: nil,
                                  entityId: product.entityId, lookupId: lookupId, purpose: purpose)
    }

    /// "1.5" and "1,5"
    static func parse(_ text: String) -> Double? {
        guard let text = SupplementPageBlocks.trimmed(text) else { return nil }
        guard let value = Double(text.replacingOccurrences(of: ",", with: ".")), value.isFinite else { return nil }
        return value
    }
}

extension OwnSupplementDraft {
    /// The product their practitioner prescribed: kept beside that prescription, whose moments and ticks go on. No second
    /// reminder and no amount of our own.
    static func linked(_ product: SupplementProduct, planId: String, prescription: Supplement?) -> OwnSupplementDraft {
        let rule = prescription?.rule ?? .daily
        return OwnSupplementDraft(product: product, units: nil, moments: prescription?.slots ?? [.day], daysRule: rule,
                                  daysOfWeek: rule == .weekdays ? prescription?.daysOfWeek : nil, remind: false, planId: planId, entityId: product.entityId)
    }
}
