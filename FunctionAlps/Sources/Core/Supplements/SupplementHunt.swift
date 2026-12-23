import Foundation

/// One web search for a product, as the phone follows it: asked every three seconds, eighty times at most (four minutes), and only
/// while the page is on screen. Pure, so every ending is tested.
struct SupplementHunt: Sendable, Equatable {
    static let pause: Duration = .seconds(3)
    static let maxAsks = 80
    /// So many answers in a row that never came: the connection is gone, not the product.
    static let maxMisses = 5

    enum End: Sendable, Equatable {
        case found(SupplementProduct)
        case notFound
        /// Still searching after four minutes: the member goes on, the search too.
        case tooLong
        case failed
    }

    let id: String
    private(set) var status: SupplementLookup.Status
    private(set) var end: End?
    private(set) var asks = 0
    private var misses = 0

    /// What `supplement-research` answered. A product found for somebody else before is "done" without the product: one question brings it.
    init(_ start: SupplementLookup) {
        id = start.id
        status = start.status
        if start.id.isEmpty { end = .failed } else if start.status != .done || start.product != nil { settle(start) }
    }

    var isOpen: Bool { end == nil }

    mutating func answered(_ lookup: SupplementLookup) {
        guard isOpen else { return }
        asks += 1
        misses = 0
        settle(lookup)
        if lookup.status == .done, lookup.product == nil { end = .notFound }
        if isOpen, asks >= Self.maxAsks { end = .tooLong }
    }

    mutating func missed() {
        guard isOpen else { return }
        asks += 1
        misses += 1
        if misses >= Self.maxMisses { end = .failed } else if asks >= Self.maxAsks { end = .tooLong }
    }

    private mutating func settle(_ lookup: SupplementLookup) {
        status = lookup.status
        switch lookup.status {
        case .queued, .searching, .reading: break
        case .done: if let product = lookup.product { end = .found(product) }
        case .notFound: end = .notFound
        case .failed: end = .failed
        }
    }
}

extension Supplement {
    /// Added by its name; the web search has not ended yet.
    var isBeingSearched: Bool { product?.status == .searching }
}

/// Which molecules leave the pill: what the member's supplements contain, in the order of their list.
enum SupplementContents {
    static func keys(_ supplements: [Supplement]) -> [String] {
        var out: [String] = []
        for key in supplements.flatMap(keys) where !out.contains(key) { out.append(key) }
        return out
    }

    /// The server's own match; for a prescription, which carries none, the nutrients its name or its composition names.
    static func keys(_ s: Supplement) -> [String] {
        let matched = (s.product?.facts ?? []).compactMap(\.nutrientKey)
        if !matched.isEmpty { return matched }
        let text = [s.name, s.composition ?? ""].joined(separator: " ")
        let words = " " + text.lowercased().map { $0.isLetter || $0.isNumber ? String($0) : " " }.joined().split(separator: " ").joined(separator: " ") + " "
        return names.filter { entry in entry.words.contains { words.contains(" \($0) ") } }.map(\.key)
    }

    private static let names: [(key: String, words: [String])] = [
        ("magnesium", ["magnesium", "magnésium"]), ("iron", ["iron", "fer", "eisen"]), ("zinc", ["zinc", "zink"]), ("calcium", ["calcium", "kalzium"]),
        ("selenium", ["selenium", "sélénium", "selen"]), ("iodine", ["iodine", "iode", "jod"]), ("potassium", ["potassium", "kalium"]),
        ("vitamin_d3", ["vitamin d", "vitamin d3", "vitamine d", "vitamine d3", "d3"]), ("vitamin_c", ["vitamin c", "vitamine c"]),
        ("vitamin_b12", ["b12"]), ("folate", ["folate", "folic acid", "acide folique", "b9"]), ("vitamin_a", ["vitamin a", "vitamine a"]),
        ("vitamin_k2", ["k2", "vitamin k2", "vitamine k2"]), ("vitamin_e", ["vitamin e", "vitamine e"]), ("biotin", ["biotin", "biotine"]),
        ("epa", ["epa", "omega 3", "oméga 3", "omega3"]), ("dha", ["dha"]), ("choline", ["choline", "cholin"]),
    ]
}
