import Foundation

/// One line, typed or said, into foods: "2 yogurts, 500 g spinach", "un litre et demi de lait au frigo". English and
/// French. An amount it can weigh becomes grams (a millilitre counts as a gram); any other stays as words ("2 tins").
/// It never guesses a food or a weight: what it does not know stays in the name, where the member sees it.
enum PantryParser {
    static let maxItems = 60
    static let maxGrams: Double = 50_000

    static func drafts(from text: String, place: PantryItem.Place? = nil, source: String) -> [PantryDraft] {
        var out: [PantryDraft] = []
        // "In the freezer: peas, salmon": a place said first goes on for what follows it.
        var carried: PantryItem.Place?
        for part in parts(text) {
            var tokens = part.split(whereSeparator: \.isWhitespace).map { clean(String($0)) }.filter { !$0.isEmpty }
            var own: PantryItem.Place?
            if let hit = takePlace(&tokens) {
                own = hit.place
                if hit.first { carried = hit.place }
            }
            stripFillers(&tokens)
            let amount = takeAmount(&tokens)
            guard let name = name(tokens) else { continue }
            out.append(PantryDraft(name: name, grams: amount.grams, qtyText: amount.text, place: place ?? own ?? carried, foodItemId: nil, source: source))
            if out.count == maxItems { break }
        }
        return out
    }

    // MARK: Parts

    private static func parts(_ text: String) -> [String] {
        var line = " " + text.replacingOccurrences(of: "’", with: "'") + " "
        // "one and a half" must not be cut at its "and".
        for half in [" and a half ", " et demie ", " et demi "] {
            line = line.replacingOccurrences(of: half, with: " ½ ", options: .caseInsensitive)
        }
        let chars = Array(line)
        var pieces: [String] = [""]
        for (i, c) in chars.enumerated() {
            let before: Character = i > 0 ? chars[i - 1] : " "
            let after: Character = i + 1 < chars.count ? chars[i + 1] : " "
            let cuts: Bool
            switch c {
            case "\n", "\r", ";", "•", "+": cuts = true
            // "1,5 kg" is one number.
            case ",": cuts = !(before.isNumber && after.isNumber)
            case ".": cuts = after.isWhitespace
            default: cuts = false
            }
            if cuts { pieces.append("") } else { pieces[pieces.count - 1].append(c) }
        }
        var out: [String] = pieces
        for word in [" and ", " et ", " plus ", " & ", " puis "] {
            out = out.flatMap { split($0, at: word) }
        }
        return out.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    private static func split(_ text: String, at word: String) -> [String] {
        var rest = " " + text + " "
        var out: [String] = []
        while let hit = rest.range(of: word, options: .caseInsensitive) {
            out.append(String(rest[..<hit.lowerBound]))
            rest = " " + String(rest[hit.upperBound...])
        }
        out.append(rest)
        return out
    }

    private static func clean(_ token: String) -> String {
        token.trimmingCharacters(in: CharacterSet(charactersIn: ".,:;!?()[]\"«»-–*"))
    }

    // MARK: Places and small words

    private static let places: [([String], PantryItem.Place)] = {
        let lead: [[String]] = [["in", "the"], ["in", "my"], ["from", "the"], ["au"], ["dans", "le"], ["dans", "mon"], ["dans", "les"], ["dans", "la"], ["dans"]]
        let words: [(String, PantryItem.Place)] = [
            ("freezer", .freezer), ("congélateur", .freezer), ("congelateur", .freezer), ("congél", .freezer),
            ("fridge", .fridge), ("frigo", .fridge), ("réfrigérateur", .fridge), ("frigidaire", .fridge),
            ("cupboard", .cupboard), ("pantry", .cupboard), ("placard", .cupboard), ("placards", .cupboard), ("armoire", .cupboard),
        ]
        return lead.flatMap { l in words.map { (l + [$0.0], $0.1) } }
    }()

    private static func takePlace(_ tokens: inout [String]) -> (place: PantryItem.Place, first: Bool)? {
        let low = tokens.map { $0.lowercased() }
        for (phrase, place) in places where low.count >= phrase.count {
            for start in 0...(low.count - phrase.count) where Array(low[start..<(start + phrase.count)]) == phrase {
                let first = start == 0 && low.count > phrase.count || low.count == phrase.count
                tokens.removeSubrange(start..<(start + phrase.count))
                return (place, first)
            }
        }
        return nil
    }

    private static let fillers: [[String]] = [
        ["i", "still", "have"], ["i", "have", "got"], ["i", "have"], ["i", "bought"], ["i", "got"], ["i've", "got"], ["we", "have"], ["we've", "got"],
        ["there", "is"], ["there", "are"], ["there's"], ["il", "me", "reste"], ["il", "nous", "reste"], ["il", "reste"], ["il", "y", "a"], ["nous", "avons"], ["on", "a"],
        ["j'ai", "acheté"], ["j'ai", "encore"], ["j'ai"], ["also"], ["aussi"], ["some"], ["about"], ["environ"], ["encore"], ["the"],
        ["de", "la"], ["du"], ["des"], ["les"], ["le"], ["la"],
    ]

    private static func stripFillers(_ tokens: inout [String]) {
        var again = true
        while again {
            again = false
            let low = tokens.map { $0.lowercased() }
            for filler in fillers where low.count > filler.count && Array(low.prefix(filler.count)) == filler {
                tokens.removeFirst(filler.count)
                again = true
                break
            }
        }
    }

    // MARK: Amounts

    private struct Amount { var grams: Double?; var text: String? }

    /// Grams in one of each unit.
    private static let weights: [String: Double] = [
        "g": 1, "gr": 1, "gram": 1, "grams": 1, "gramme": 1, "grammes": 1, "kg": 1000, "kilo": 1000, "kilos": 1000, "kilogram": 1000, "kilograms": 1000,
        "ml": 1, "cl": 10, "dl": 100, "l": 1000, "litre": 1000, "litres": 1000, "liter": 1000, "liters": 1000,
        "lb": 454, "lbs": 454, "pound": 454, "pounds": 454, "livre": 500, "livres": 500,
    ]

    private static let packs: Set<String> = [
        "pack", "packs", "packet", "packets", "tin", "tins", "can", "cans", "jar", "jars", "bottle", "bottles", "bag", "bags", "box", "boxes", "bunch", "bunches",
        "slice", "slices", "tub", "tubs", "piece", "pieces", "carton", "cartons", "loaf", "loaves", "head", "heads", "handful", "portion", "portions",
        "paquet", "paquets", "boîte", "boîtes", "boite", "boites", "bocal", "bocaux", "bouteille", "bouteilles", "sachet", "sachets", "botte", "bottes",
        "tranche", "tranches", "pot", "pots", "morceau", "morceaux", "brique", "briques", "poignée", "barquette", "barquettes",
    ]

    private static let words: [String: Double] = [
        "a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12,
        "half": 0.5, "dozen": 12, "un": 1, "une": 1, "deux": 2, "trois": 3, "quatre": 4, "cinq": 5, "sept": 7, "huit": 8, "neuf": 9, "dix": 10, "onze": 11, "douze": 12,
        "demi": 0.5, "demie": 0.5, "douzaine": 12,
    ]
    private static let glyphs: [Character: Double] = ["½": 0.5, "¼": 0.25, "¾": 0.75, "⅓": 1.0 / 3, "⅔": 2.0 / 3]

    private static func number(_ token: String) -> Double? {
        let low = token.lowercased()
        if let word = words[low] { return word }
        if let last = low.last, let part = glyphs[last] {
            let whole = low.dropLast()
            return whole.isEmpty ? part : Double(String(whole)).map { $0 + part }
        }
        // `Double` would also read "nan" and "inf".
        guard low.first?.isNumber == true, let value = Double(low.replacingOccurrences(of: ",", with: ".")) else { return nil }
        return value
    }

    /// "500g" → 500 and "g"; "2x" → 2 and "x".
    private static func glued(_ token: String) -> (Double, String)? {
        let head = token.prefix { $0.isNumber || $0 == "." || $0 == "," || glyphs[$0] != nil }
        guard !head.isEmpty, head.count < token.count, let value = number(String(head)) else { return nil }
        return (value, String(token.dropFirst(head.count)).lowercased())
    }

    private static func isTimes(_ token: String) -> Bool { ["x", "×", "*"].contains(token.lowercased()) }

    private static func takeAmount(_ tokens: inout [String]) -> Amount {
        if let amount = leading(&tokens) { return amount }
        return trailing(&tokens) ?? Amount()
    }

    private static func weight(_ value: Double) -> Amount? {
        guard value > 0 else { return nil }
        return Amount(grams: min(value.rounded(), maxGrams), text: nil)
    }

    private static func leading(_ tokens: inout [String]) -> Amount? {
        guard let first = tokens.first else { return nil }
        // "500g spinach", "2x yogurt"
        if let (value, unit) = glued(first), tokens.count > 1 {
            if let grams = weights[unit] { tokens.removeFirst(); return weight(value * grams) }
            if isTimes(unit) { tokens.removeFirst(); return times(value, &tokens) }
        }
        guard var value = number(first), tokens.count > 1 else { return nil }
        tokens.removeFirst()
        // "half a cucumber", "a dozen eggs", "1 ½"
        if let next = tokens.first, let more = number(next), tokens.count > 1 {
            let low = next.lowercased()
            if ["a", "an", "un", "une"].contains(low) { tokens.removeFirst() }
            else if more == 12, value == 1 { value = 12; tokens.removeFirst() }
            else if more < 1 { value = value == 1 && first.first?.isNumber != true && low != "½" ? more : value + more; tokens.removeFirst() }
        }
        guard let unit = tokens.first?.lowercased(), tokens.count > 1 else { return Amount(grams: nil, text: count(value)) }
        if isTimes(unit) { tokens.removeFirst(); return times(value, &tokens) }
        if let grams = weights[unit] {
            tokens.removeFirst()
            if let half = tokens.first, glyphs[half.first ?? " "] != nil, let more = number(half), tokens.count > 1 { value += more; tokens.removeFirst() }
            return weight(value * grams)
        }
        if packs.contains(unit) { tokens.removeFirst(); return Amount(grams: nil, text: count(value) + " " + unit) }
        return Amount(grams: nil, text: count(value))
    }

    /// "2 x 400 g chickpeas": the packs are weighed together.
    private static func times(_ value: Double, _ tokens: inout [String]) -> Amount? {
        if let first = tokens.first, let (each, unit) = glued(first), let grams = weights[unit], tokens.count > 1 {
            tokens.removeFirst()
            return weight(value * each * grams)
        }
        if tokens.count > 2, let each = number(tokens[0]), let grams = weights[tokens[1].lowercased()] {
            tokens.removeFirst(2)
            return weight(value * each * grams)
        }
        return Amount(grams: nil, text: count(value))
    }

    /// "spinach 500 g", "spinach 500g", "yogurt x2", "yogurts 2"
    private static func trailing(_ tokens: inout [String]) -> Amount? {
        guard tokens.count > 1, let last = tokens.last else { return nil }
        if let (value, unit) = glued(last), let grams = weights[unit] { tokens.removeLast(); return weight(value * grams) }
        if tokens.count > 2, let grams = weights[last.lowercased()], let value = number(tokens[tokens.count - 2]) {
            tokens.removeLast(2)
            return weight(value * grams)
        }
        if let sign = last.first, isTimes(String(sign)), let value = number(String(last.dropFirst())) { tokens.removeLast(); return Amount(grams: nil, text: count(value)) }
        if last.first?.isNumber == true, let value = number(last) { tokens.removeLast(); return Amount(grams: nil, text: count(value)) }
        return nil
    }

    private static func count(_ value: Double) -> String {
        let whole = value.rounded(.down)
        let rest = value - whole
        let glyph = glyphs.first { abs($0.value - rest) < 0.02 }.map { String($0.key) }
        if let glyph { return whole > 0 ? "\(Int(whole))" + glyph : glyph }
        return rest < 0.02 ? "\(Int(whole))" : String(format: "%.1f", value)
    }

    // MARK: Name

    private static func name(_ tokens: [String]) -> String? {
        var words = tokens
        while words.count > 1, ["of", "de", "du", "des"].contains(words[0].lowercased()) { words.removeFirst() }
        var text = words.joined(separator: " ")
        for lead in ["d'", "l'"] where text.lowercased().hasPrefix(lead) { text = String(text.dropFirst(lead.count)) }
        text = String(text.prefix(80))
        guard text.contains(where: \.isLetter), let first = text.first else { return nil }
        return first.uppercased() + text.dropFirst()
    }
}
