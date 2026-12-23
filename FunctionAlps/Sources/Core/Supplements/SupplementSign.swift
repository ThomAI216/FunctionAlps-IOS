import Foundation

/// The small sign of what was taken: a bean for caffeine and cacao, a drop for a drink, a capsule for all the rest. Three, no more.
enum SupplementSign: String, Sendable, CaseIterable {
    case capsule, bean, drop

    private static let beanKeys: Set<String> = ["caffeine", "coffee", "cacao", "cocoa", "theobromine"]
    private static let dropKeys: Set<String> = ["electrolytes", "protein_powder", "drink"]
    private static let beanWords: Set<String> = ["caffeine", "cafeine", "caffeina", "koffein", "coffein", "coffee", "cafe", "kaffee", "espresso", "guarana",
                                                 "cacao", "cocoa", "kakao", "theobromine", "theobromin"]
    private static let dropWords: Set<String> = ["drink", "boisson", "juice", "jus", "syrup", "sirop", "drops", "gouttes", "electrolytes", "electrolyte"]
    /// "Caffeine free", "Sans caféine".
    private static let without: Set<String> = ["free", "sans", "without", "decaf"]

    /// The compound decides: its key, or its name where no key came. The product's own name comes last.
    static func of(_ item: SupplementTaken) -> SupplementSign {
        if let key = item.effect?.key?.lowercased() {
            if beanKeys.contains(key) { return .bean }
            if dropKeys.contains(key) { return .drop }
        } else if let label = item.effect?.label, let sign = read(label) {
            return sign
        }
        let known = item.effect?.key != nil || item.effect?.label != nil
        let named = read(item.name)
        // A known other compound is no bean, whatever the product is called; it can still be a drink.
        return known && named == .bean ? .capsule : named ?? .capsule
    }

    private static func read(_ text: String) -> SupplementSign? {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
        let words = Set(folded.split { !$0.isLetter }.map(String.init))
        if !words.isDisjoint(with: beanWords), words.isDisjoint(with: without) { return .bean }
        return words.isDisjoint(with: dropWords) ? nil : .drop
    }
}
