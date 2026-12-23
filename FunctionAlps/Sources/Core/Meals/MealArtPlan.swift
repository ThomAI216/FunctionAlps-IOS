import Foundation

/// What a drawn meal is made from: its foods and its macros, or only the member's words while it is being read.
struct MealArtInput: Sendable, Equatable {
    struct Food: Sendable, Equatable {
        let name: String
        var category: String? = nil
        var grams: Double? = nil
    }

    var foods: [Food] = []
    var protein: Double = 0
    var carbs: Double = 0
    var fat: Double = 0

    init(foods: [Food], protein: Double = 0, carbs: Double = 0, fat: Double = 0) {
        self.foods = foods
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
    }

    init(meal: MealLog?) {
        guard let meal else { return }
        foods = meal.items.map { Food(name: $0.name, category: $0.category, grams: $0.estimatedGrams) }
        protein = meal.totalProteinG ?? 0
        carbs = meal.totalCarbsG ?? 0
        fat = meal.totalFatG ?? 0
        // Older meals have no foods, only a name.
        if foods.isEmpty, let name = meal.name { foods = Self.read(name) }
    }

    init(words: String) { foods = Self.read(words) }

    /// Only the foods a drawing exists for: "I had some" is not on the plate.
    private static func read(_ words: String) -> [Food] {
        var text = " " + words + " "
        for joint in [" and ", " with ", " et ", " avec ", " & ", " + ", ". "] {
            text = text.replacingOccurrences(of: joint, with: ",", options: .caseInsensitive)
        }
        let parts = text.split(whereSeparator: { $0 == "," || $0 == ";" || $0.isNewline })
        return parts.map { Food(name: $0.trimmingCharacters(in: .whitespaces)) }.filter { MealArtMotif.of($0) != .dots }
    }
}

/// The drawing a food gets.
enum MealArtMotif: String, Sendable, CaseIterable {
    case leaf, sprig, floret, grain, strands, bread, fish, meat, egg, pulses, pods, sticks, rounds, slice, berries, fruit, avocado, nuts, oil, bowl, cubes
    /// A food nobody drew yet.
    case dots

    /// Asked in this order: "chicken soup" is a bowl, "peanut butter" is nuts, "rice noodles" are strands.
    private static let words: [(MealArtMotif, Set<String>)] = [
        (.cubes, ["chocolate", "chocolat"]),
        (.oil, ["oil", "huile", "vinaigrette", "dressing", "ghee", "mayonnaise", "mayo", "honey", "miel", "syrup", "sirop", "jam", "confiture", "pesto", "butter", "beurre", "margarine"]),
        (.strands, ["pasta", "pates", "spaghetti", "tagliatelle", "linguine", "fettuccine", "noodle", "noodles", "nouille", "nouilles", "vermicelli", "ramen", "udon", "soba", "penne", "fusilli", "macaroni", "lasagna", "lasagne", "lasagnes"]),
        (.bread, ["bread", "toast", "toasts", "pain", "baguette", "croissant", "brioche", "bagel", "sandwich", "bun", "wrap", "tortilla", "pita", "focaccia", "cracker", "crackers", "burger", "cheeseburger", "cake", "gateau", "muffin", "biscuit", "biscuits", "cookie", "cookies", "pancake", "pancakes", "crepe", "crepes"]),
        (.bowl, ["soup", "soupe", "veloute", "broth", "bouillon", "juice", "jus", "smoothie", "coffee", "cafe", "tea", "tisane", "latte", "cappuccino", "espresso", "milk", "lait", "wine", "vin", "beer", "biere", "soda", "cola", "lemonade", "limonade",
                 "kefir", "yogurt", "yoghurt", "yaourt", "yaourts", "skyr", "quark", "cream", "creme", "hummus", "houmous", "sauce", "curry"]),
        (.cubes, ["tofu", "tempeh", "feta", "cheese", "fromage", "parmesan", "cheddar", "mozzarella", "gruyere", "comte", "emmental", "halloumi", "sugar", "sucre"]),
        (.egg, ["egg", "eggs", "omelette", "omelet", "oeuf", "oeufs"]),
    ]

    private static let plants: [(MealArtMotif, Set<String>)] = [
        (.avocado, ["avocado", "avocados", "avocat", "avocats", "guacamole"]),
        (.berries, ["berry", "berries", "blueberry", "blueberries", "strawberry", "strawberries", "raspberry", "raspberries", "blackberries", "grape", "grapes", "raisin", "raisins", "cherry", "cherries", "myrtille", "myrtilles", "fraise", "fraises", "framboise", "framboises", "mures", "cerise", "cerises", "cassis"]),
        (.floret, ["broccoli", "brocoli", "brocolis", "cauliflower", "romanesco", "fleur"]),
        (.sticks, ["fries", "frites", "asparagus", "asperge", "asperges", "celery", "celeri", "sticks", "batonnets"]),
        (.slice, ["orange", "oranges", "lemon", "citron", "lime", "grapefruit", "pamplemousse", "mandarin", "mandarine", "clementine", "clementines", "tomato", "tomatoes", "tomate", "tomates", "kiwi", "kiwis", "pineapple", "ananas", "pizza"]),
        (.leaf, ["spinach", "epinard", "epinards", "lettuce", "laitue", "salad", "salade", "rocket", "arugula", "roquette", "kale", "chard", "blettes", "cabbage", "chou", "mache", "endive", "endives", "greens", "leaves"]),
        (.pulses, ["olives", "olive"]),
        (.grain, ["rice", "riz", "quinoa", "oat", "oats", "oatmeal", "porridge", "avoine", "granola", "muesli", "cereal", "cereals", "cereales", "couscous", "bulgur", "boulgour", "semoule", "semolina", "polenta", "corn", "mais", "chia", "seeds", "graines", "sesame"]),
    ]

    static func of(_ food: MealArtInput.Food) -> MealArtMotif {
        // "Œuf" reads as "oeuf": the splitter only knows plain letters.
        let name = food.name.replacingOccurrences(of: "œ", with: "oe").replacingOccurrences(of: "Œ", with: "Oe")
        let tokens = Set(MealScoring.tokenise(name))
        let group = MealScoring.classify(name: name, category: food.category)
        if group == .nutSeed, !tokens.contains("milk"), !tokens.contains("lait"), tokens.isDisjoint(with: ["seeds", "graines", "chia", "sesame"]) { return .nuts }
        if let match = words.first(where: { !tokens.isDisjoint(with: $0.1) }) { return match.0 }
        switch group {
        case .fishOily, .fishLean: return .fish
        case .poultry, .redMeat, .processedMeat: return .meat
        default: break
        }
        if tokens.contains("beans") && tokens.contains("green") || tokens.contains("haricots") && tokens.contains("verts") || tokens.contains("edamame") { return .pods }
        if let match = plants.first(where: { !tokens.isDisjoint(with: $0.1) }) { return match.0 }
        switch group {
        case .vegetable: return .rounds
        case .fruit: return .fruit
        case .legume: return .pulses
        case .wholeGrain, .refinedGrain: return .grain
        case .herbSpice: return .sprig
        case .egg: return .egg
        case .dairy, .sweetDrink: return .bowl
        case .oilUnsat, .oilSat: return .oil
        case .sweet: return .cubes
        case .friedFast: return .sticks
        default: return .dots
        }
    }

    /// The room a gram takes on the plate: a leaf is wide and light, a drink is heavy.
    fileprivate var volume: Double {
        switch self {
        case .sprig: 4
        case .oil: 3.2
        case .leaf: 2.4
        case .nuts: 2.2
        case .bread: 1.6
        case .fish: 1.5
        case .floret, .avocado: 1.3
        case .berries: 1.1
        case .bowl: 0.7
        default: 1
        }
    }
}

/// Where everything stands on the drawn plate. The same meal always gives the same plate.
struct MealArtPlan: Sendable, Equatable {
    enum Tone: Sendable, Equatable { case protein, carbs, fat, unknown }

    /// A food's own circle, in a plate of radius 1 around (0, 0).
    struct Spot: Sendable, Equatable {
        let motif: MealArtMotif
        var x: Double
        var y: Double
        var radius: Double
        /// How far it is turned, radians.
        var tilt: Double
        let seed: Double
    }

    let spots: [Spot]
    /// Shares of the rim: protein, carbs, fat. Empty = not known yet.
    let rim: [Double]
    let tone: Tone
    /// 0 to 1.
    let seed: Double
    /// Dust between the foods: x, y, radius in points.
    let dust: [(Double, Double, Double)]

    /// More than this and none of them can be read.
    static let most = 7

    static func == (a: MealArtPlan, b: MealArtPlan) -> Bool { a.spots == b.spots && a.rim == b.rim && a.tone == b.tone && a.seed == b.seed }

    init(_ input: MealArtInput) {
        let names = input.foods.map { $0.name.lowercased() }.sorted()
        let seed = Self.seed(names)
        let grams: [Double] = [input.protein, input.carbs, input.fat].map { $0.isFinite ? max(0, $0) : 0 }
        let sum: Double = grams.reduce(0, +)
        let known = sum >= 2
        self.seed = seed
        rim = known ? grams.map { $0 / sum } : []
        if !known { tone = .unknown }
        else if grams[0] >= grams[1], grams[0] >= grams[2] { tone = .protein }
        else if grams[1] >= grams[2] { tone = .carbs }
        else { tone = .fat }
        spots = Self.place(input.foods, names: names, seed: seed)
        dust = Self.scatter(spots, seed: seed)
    }

    // MARK: The plate

    private struct Piece {
        let motif: MealArtMotif
        let index: Int
        let share: Double
        var x: Double = 0
        var y: Double = 0
        var radius: Double = 0
    }

    private static func place(_ foods: [MealArtInput.Food], names: [String], seed: Double) -> [Spot] {
        var sized: [(motif: MealArtMotif, index: Int, size: Double)] = []
        for food in foods {
            let motif = MealArtMotif.of(food)
            let grams: Double = max(8, food.grams ?? 90)
            let index = names.firstIndex(of: food.name.lowercased()) ?? 0
            sized.append((motif, index, (grams * motif.volume).squareRoot()))
        }
        sized.sort { $0.size == $1.size ? $0.index < $1.index : $0.size > $1.size }
        guard let first = sized.first else { return [] }
        if sized.count == 1 { return [Spot(motif: first.motif, x: 0, y: 0, radius: 0.8, tilt: 0, seed: seed * 7)] }

        let pieces = sized.prefix(most).map { Piece(motif: $0.motif, index: $0.index, share: max(0.5, $0.size / first.size)) }
        let area: Double = pieces.reduce(0) { $0 + $1.share * $1.share }
        let scale: Double = (1.05 / area).squareRoot()
        // Four ways round the plate; the fullest and best balanced one is kept.
        var best = settle(pieces, scale: scale, start: seed)
        for turn in 1..<4 {
            let next = settle(pieces, scale: scale, start: seed + Double(turn) * 0.23)
            if next.score > best.score { best = next }
        }
        return best.pieces.map { piece in
            let own = Double(piece.index)
            let upright = piece.motif == .bread || piece.motif == .fruit || piece.motif == .cubes || piece.motif == .avocado
            let tilt: Double = (noise(own, seed * 9) - 0.5) * (upright ? 0.5 : 1.1)
            return Spot(motif: piece.motif, x: piece.x, y: piece.y, radius: piece.radius, tilt: tilt, seed: own + seed * 7)
        }
    }

    /// Circles pushed apart inside the plate, a little smaller each time until none covers another.
    private static func settle(_ start: [Piece], scale: Double, start angle: Double) -> (pieces: [Piece], score: Double) {
        var k = scale
        var pieces = start
        for attempt in 0..<20 {
            for i in pieces.indices {
                let a: Double = angle * 2 * .pi + Double(i) * golden
                pieces[i].x = cos(a) * 0.5
                pieces[i].y = sin(a) * 0.5
                pieces[i].radius = pieces[i].share * k
            }
            for _ in 0..<90 { relax(&pieces) }
            if overlap(pieces) < 0.05 || attempt == 19 { break }
            k *= 0.955
        }
        var mx: Double = 0, my: Double = 0
        for piece in pieces {
            mx += piece.x * piece.radius * piece.radius
            my += piece.y * piece.radius * piece.radius
        }
        return (pieces, k - 0.6 * hypot(mx, my))
    }

    private static func relax(_ pieces: inout [Piece]) {
        for i in pieces.indices {
            for j in 0..<i {
                let dx: Double = pieces[i].x - pieces[j].x, dy: Double = pieces[i].y - pieces[j].y
                let far: Double = max(0.001, hypot(dx, dy))
                let over: Double = pieces[i].radius + pieces[j].radius + 0.005 - far
                guard over > 0 else { continue }
                let ux: Double = dx / far * over / 2, uy: Double = dy / far * over / 2
                pieces[i].x += ux
                pieces[i].y += uy
                pieces[j].x -= ux
                pieces[j].y -= uy
            }
        }
        for i in pieces.indices {
            let far: Double = hypot(pieces[i].x, pieces[i].y)
            let room: Double = max(0, 0.93 - pieces[i].radius)
            guard far > room else { continue }
            pieces[i].x *= room / far
            pieces[i].y *= room / far
        }
    }

    private static func overlap(_ pieces: [Piece]) -> Double {
        var worst: Double = 0
        for i in pieces.indices {
            for j in 0..<i {
                let far: Double = hypot(pieces[i].x - pieces[j].x, pieces[i].y - pieces[j].y)
                worst = max(worst, pieces[i].radius + pieces[j].radius - far)
            }
        }
        return worst
    }

    private static func scatter(_ spots: [Spot], seed: Double) -> [(Double, Double, Double)] {
        guard !spots.isEmpty else { return [] }
        return (0..<26).compactMap { k in
            let a: Double = Double(k) * golden + seed * 6
            let q: Double = 0.2 + 0.7 * noise(Double(k), seed * 50)
            let x: Double = cos(a) * q, y: Double = sin(a) * q
            guard spots.allSatisfy({ hypot($0.x - x, $0.y - y) > $0.radius + 0.02 }) else { return nil }
            return (x, y, 1.1 + noise(Double(k), 3) * 1.2)
        }
    }

    // MARK: Numbers that look random and never change

    static let golden: Double = 2.399963

    static func noise(_ a: Double, _ b: Double) -> Double {
        let x: Double = sin(a * 127.1 + b * 311.7) * 43758.5453
        return x - x.rounded(.down)
    }

    private static func seed(_ names: [String]) -> Double {
        var hash: UInt32 = 2_166_136_261
        for byte in names.joined(separator: "|").utf8 { hash = (hash ^ UInt32(byte)) &* 16_777_619 }
        return Double(hash % 1000) / 1000
    }
}
