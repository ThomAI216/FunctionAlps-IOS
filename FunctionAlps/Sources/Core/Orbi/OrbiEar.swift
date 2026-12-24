import Foundation

/// What the member's words are about while they are still talking, found on the phone at every word: those words take the colour of their kind, and
/// the kind is named under them. It only says WHAT they speak of, never how it was or what will be done: that is the answer's.
enum OrbiEar {
    enum Kind: Hashable, Sendable {
        case meal, drink, move, kitchen, team
        case signal(SignalKind)

        var tone: OrbiTone {
            switch self {
            case .meal: .meal
            case .drink: .drink
            case .move: .move
            case .kitchen: .kitchen
            case .team: .plan
            case .signal(let signal): OrbiTone(signal)
            }
        }

        var title: String {
            switch self {
            case .meal: String(localized: "orbi.photo.meal", defaultValue: "A meal")
            case .drink: String(localized: "orbi.ear.drink", defaultValue: "A drink")
            case .move: String(localized: "orbi.ear.move", defaultValue: "Movement")
            case .kitchen: String(localized: "orbi.kind.pantry", defaultValue: "Your kitchen")
            case .team: String(localized: "orbi.ear.team", defaultValue: "Your team")
            case .signal(let signal): SignalText.title(signal)
            }
        }
    }

    struct Mark: Equatable, Sendable {
        let range: Range<String.Index>
        let kind: Kind
    }

    /// In the order they were said; where two kinds claim the same words, the first in the list has them.
    static func marks(in words: String, french: Bool) -> [Mark] {
        let plain = Plain(words)
        var marks: [Mark] = []
        let all: [(Kind, String)] = (french ? frenchWords : englishWords) + SpokenCards.patterns.map { (Kind.signal($0.0), lead + $0.1 + tail) }
        for (kind, pattern) in all {
            for range in plain.ranges(of: pattern) where !marks.contains(where: { $0.range.overlaps(range) }) {
                marks.append(Mark(range: range, kind: kind))
            }
        }
        return marks.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    /// Each kind once.
    static func kinds(_ marks: [Mark]) -> [Kind] {
        var out: [Kind] = []
        for mark in marks where !out.contains(mark.kind) { out.append(mark.kind) }
        return out
    }

    static func signals(_ marks: [Mark]) -> [SignalKind] {
        kinds(marks).compactMap { if case .signal(let signal) = $0 { signal } else { nil } }
    }

    // MARK: The words

    /// "bien dormi", "de bonne humeur", "very tired": the small words that belong to it take its colour too.
    private static let lead = #"\b(?:(?:de|tres|bien|mal|assez|plutot|bonne|mauvaise|well|badly|very|so|quite|good|bad) )*"#
    private static let tail = #"(?: (?:well|badly))?"#

    // Lower case without accents, "œ" as "oe". A word that means something else too ("mais") stays out.
    private static let frenchWords: [(Kind, String)] = [
        (.drink, #"\b(cafes?|expressos?|espressos?|cappuccinos?|tisanes?|infusions?|eau|jus d[e'] ?\w+|sodas?|bieres?|vin|verres?|smoothies?|thes?)\b"#),
        (.meal, #"\b(petit[ -]dejeuner|dejeuners?|diners?|gouters?|repas|saumon|poulet|boeuf|viande|poissons?|thon|truite|jambon|dinde|oeufs?|omelette|tofu|lentilles|pois chiches|haricots|riz|pates|quinoa|semoule|pommes? de terre|patates?|frites|pain|tartines?|croissants?|sandwich\w*|pizza|burger|soupes?|salades?|legumes?|broc\w*|courgettes?|carottes?|epinards|tomates?|avocats?|champignons?|fruits?|pommes?|bananes?|baies|fraises|framboises|noix|amandes|fromages?|yaourts?|yogourts?|porridge|avoine|muesli|granola|cereales|chocolat|gateaux?|biscuits?|dessert)\b"#),
        (.move, #"\b(marche|marcher|promenade|balade|couru|courir|course a pied|footing|velo|nage|nager|natation|muscu\w*|yoga|pilates|sport|seances?|entrainements?|randonnee|gym|etirements?|squats?)\b"#),
        (.kitchen, #"\b(frigo|refrigerateur|congelateur|placards?|recettes?|cuisiner|liste de courses|les courses)\b"#),
        (.team, #"\b((?:mon|votre|ma|notre) (?:equipe|praticien\w*|coach))\b"#),
    ]

    private static let englishWords: [(Kind, String)] = [
        (.drink, #"\b(coffees?|espressos?|cappuccinos?|lattes?|teas?|water|juices?|sodas?|beers?|wine|smoothies?)\b"#),
        (.meal, #"\b(breakfast|lunch|dinner|snacks?|meals?|salmon|chicken|beef|meat|fish|tuna|trout|ham|turkey|eggs?|omelette|tofu|lentils|chickpeas|beans|rice|pasta|quinoa|potato\w*|fries|bread|toast|croissants?|sandwich\w*|pizza|burger|soups?|salads?|vegetables|veg|broccoli|courgettes?|carrots?|spinach|tomato\w*|avocados?|mushrooms?|fruits?|apples?|bananas?|berries|strawberries|raspberries|nuts|almonds|cheese|yogh?urts?|porridge|oats|oatmeal|muesli|granola|cereals?|chocolate|cakes?|biscuits?|cookies?|dessert)\b"#),
        (.move, #"\b(walk\w*|run|ran|running|jog\w*|cycl\w+|bike ride|swim\w*|swam|gym|yoga|pilates|workouts?|training|sessions?|hik\w+|stretch\w*|squats?)\b"#),
        (.kitchen, #"\b(fridge|freezer|cupboards?|recipes?|cook\w*|groceries|shopping list)\b"#),
        (.team, #"\b((?:my|the) (?:team|practitioner|coach))\b"#),
    ]

    /// The words in lower case without accents, and where each of these letters stands in what was said.
    private struct Plain {
        private var text = ""
        private var starts: [String.Index] = []
        private var ends: [String.Index] = []

        init(_ words: String) {
            for index in words.indices {
                let end = words.index(after: index)
                for letter in Self.fold(words[index]) {
                    text.append(letter)
                    starts.append(index)
                    ends.append(end)
                }
            }
        }

        func ranges(of pattern: String) -> [Range<String.Index>] {
            var out: [Range<String.Index>] = [], from = text.startIndex
            while from < text.endIndex, let hit = text.range(of: pattern, options: .regularExpression, range: from..<text.endIndex) {
                guard !hit.isEmpty else { break }
                let first = text.distance(from: text.startIndex, to: hit.lowerBound), last = text.distance(from: text.startIndex, to: hit.upperBound) - 1
                out.append(starts[first]..<ends[last])
                from = hit.upperBound
            }
            return out
        }

        private static func fold(_ letter: Character) -> String {
            switch letter {
            case "’", "‘", "`", "´": return "'"
            case "œ", "Œ": return "oe"
            default: break
            }
            if letter.isWhitespace { return " " }
            if letter.isASCII { return letter.lowercased() }
            return String(letter).folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX")).lowercased()
        }
    }
}
