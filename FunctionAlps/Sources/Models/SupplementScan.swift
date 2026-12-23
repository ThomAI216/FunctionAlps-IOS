import Foundation

// A supplement the member photographs (docs/SUPPLEMENTS_SCAN.md): what was recognised, what is inside, what they say they
// take. The wire shapes of `supplement-identify` and the `member_own_supplement*` RPCs, through the app's snake_case coder.
// Reading is lenient: a key we do not know, or a number sent as text, never loses the product.

/// The ids of the two kinds of supplements in one list: a prescription's plain id, and `own:<uuid>` for what the member added.
enum SupplementID {
    static let ownPrefix = "own:"

    static func isOwn(_ id: String) -> Bool { id.hasPrefix(ownPrefix) }

    /// The uuid the own RPCs take; nil for a prescription.
    static func own(_ id: String) -> String? {
        guard isOwn(id) else { return nil }
        let bare = String(id.dropFirst(ownPrefix.count))
        return bare.isEmpty ? nil : bare
    }
}

/// One line of the composition.
struct SupplementFact: Codable, Sendable, Equatable {
    var name: String
    /// "bisglycinate"
    var form: String?
    var amount: Double?
    var unit: String?
    /// The key of our own nutrient list (`NutrientCatalog`), when the server matched it.
    var nutrientKey: String?

    init(name: String, form: String? = nil, amount: Double? = nil, unit: String? = nil, nutrientKey: String? = nil) {
        self.name = name; self.form = form; self.amount = amount; self.unit = unit; self.nutrientKey = nutrientKey
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = c.text(.name) ?? ""
        form = c.text(.form)
        amount = c.number(.amount)
        unit = c.text(.unit)
        nutrientKey = c.text(.nutrientKey)
    }

    private enum CodingKeys: String, CodingKey { case name, form, amount, unit, nutrientKey }
}

/// What the pack says about taking it: the form, with what, at which temperature. Never an amount, never a moment.
/// A word this app does not know is nil, and nothing is said about it.
struct SupplementUse: Codable, Sendable, Equatable {
    enum Form: String, Codable, Sendable, CaseIterable { case capsule, tablet, softgel, powder, drops, liquid, gummy, sachet, spray, other }
    enum TakenAs: String, Codable, Sendable { case swallow, water, food, tongue, other }
    enum Temperature: String, Codable, Sendable { case any, cold, warm, hot }
    enum Rhythm: String, Codable, Sendable { case daily, occasional, aroundTraining = "around_training" }

    var form: Form?
    var takenAs: TakenAs?
    var temperature: Temperature?
    var rhythm: Rhythm?

    init(form: Form? = nil, takenAs: TakenAs? = nil, temperature: Temperature? = nil, rhythm: Rhythm? = nil) {
        self.form = form; self.takenAs = takenAs; self.temperature = temperature; self.rhythm = rhythm
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        form = c.text(.form).flatMap(Form.init(rawValue:))
        takenAs = c.text(.takenAs).flatMap(TakenAs.init(rawValue:))
        temperature = c.text(.temperature).flatMap(Temperature.init(rawValue:))
        rhythm = c.text(.rhythm).flatMap(Rhythm.init(rawValue:))
    }

    private enum CodingKeys: String, CodingKey { case form, takenAs, temperature, rhythm }
}

/// A product as recognised, or as the member wrote it.
struct SupplementProduct: Codable, Sendable, Equatable {
    /// What `facts` count for: one capsule (or drop, scoop, ml), or one serving when that is all the source says.
    enum Basis: String, Codable, Sendable { case unit, serving }

    /// Where the composition comes from. The app says it in words.
    enum Source: String, Codable, Sendable {
        case label, catalogue, nih, web, typed
        case openFoodFacts = "open_food_facts"
    }

    enum Sure: String, Codable, Sendable { case yes, likely, check }

    /// `searching`: added by its name while the web is still being searched for it.
    enum Status: String, Codable, Sendable { case found, searching }

    var ref: String
    var name: String
    var brand: String?
    /// "capsules", "drops", "powder"
    var form: String?
    /// One of what they take: "capsule", "drop", "scoop"
    var unit: String?
    var per: Basis
    var unitsPerServing: Double?
    var facts: [SupplementFact]
    var otherIngredients: String?
    var source: Source
    var sourceName: String?
    var sourceUrl: String?
    var sure: Sure
    /// The product in the practice's bank.
    var entityId: String?
    /// Whether a person of the practice has checked it; nil when the server does not say.
    var reviewed: Bool?
    /// A path in the private `product-images` bucket, read as the member.
    var image: String?
    var use: SupplementUse?
    var status: Status?

    init(ref: String, name: String, brand: String? = nil, form: String? = nil, unit: String? = nil, per: Basis = .unit, unitsPerServing: Double? = nil,
         facts: [SupplementFact] = [], otherIngredients: String? = nil, source: Source, sourceName: String? = nil, sourceUrl: String? = nil, sure: Sure = .check) {
        self.ref = ref; self.name = name; self.brand = brand; self.form = form; self.unit = unit; self.per = per
        self.unitsPerServing = unitsPerServing; self.facts = facts; self.otherIngredients = otherIngredients
        self.source = source; self.sourceName = sourceName; self.sourceUrl = sourceUrl; self.sure = sure
    }

    /// Only a name, written by the member.
    static func typed(name: String) -> SupplementProduct { SupplementProduct(ref: "typed", name: name, per: .unit, source: .typed, sure: .yes) }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ref = c.text(.ref) ?? ""
        name = c.text(.name) ?? ""
        brand = c.text(.brand)
        form = c.text(.form)
        unit = c.text(.unit)
        // Not said: the careful reading, never "per capsule".
        per = c.text(.per).flatMap(Basis.init(rawValue:)) ?? .serving
        unitsPerServing = c.number(.unitsPerServing).flatMap { $0 > 0 ? $0 : nil }
        facts = ((try? c.decodeIfPresent([SupplementFact].self, forKey: .facts)) ?? [])
            .filter { !$0.name.isEmpty && $0.amount.map { $0 > 0 } ?? true }   // "Sugar 0 g" is not in it
        if let list = try? c.decodeIfPresent([String].self, forKey: .otherIngredients) {
            otherIngredients = list.isEmpty ? nil : list.joined(separator: ", ")
        } else {
            otherIngredients = c.text(.otherIngredients)
        }
        source = c.text(.source).flatMap(Source.init(rawValue:)) ?? .web
        sourceName = c.text(.sourceName)
        sourceUrl = c.text(.sourceUrl)
        sure = c.text(.sure).flatMap(Sure.init(rawValue:)) ?? .check
        entityId = c.text(.entityId)
        reviewed = (try? c.decodeIfPresent(Bool.self, forKey: .reviewed)) ?? nil
        image = c.text(.image)
        use = (try? c.decodeIfPresent(SupplementUse.self, forKey: .use)) ?? nil
        status = c.text(.status).flatMap(Status.init(rawValue:))
    }

    private enum CodingKeys: String, CodingKey {
        case ref, name, brand, form, unit, per, unitsPerServing, facts, otherIngredients, source, sourceName, sourceUrl, sure
        case entityId, reviewed, image, use, status
    }
}

/// What `supplement-identify` found.
struct SupplementFinding: Decodable, Sendable, Equatable {
    /// A prescription this product looks like.
    struct Prescribed: Decodable, Sendable, Equatable {
        let id: String
        let name: String
    }

    /// Best first, at most five.
    var products: [SupplementProduct]
    var labelRead: Bool
    /// The product is known, its composition is not: a photo of the back would tell.
    var needsBack: Bool
    var prescribed: Prescribed?
    /// Nothing sure, or no composition: the web may know more (`supplement-research`).
    var canSearch: Bool

    init(products: [SupplementProduct], labelRead: Bool = false, needsBack: Bool = false, prescribed: Prescribed? = nil, canSearch: Bool = false) {
        self.products = products; self.labelRead = labelRead; self.needsBack = needsBack; self.prescribed = prescribed; self.canSearch = canSearch
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        products = ((try? c.decodeIfPresent([SupplementProduct].self, forKey: .products)) ?? []).filter { !$0.name.isEmpty }
        labelRead = (try? c.decodeIfPresent(Bool.self, forKey: .labelRead)) ?? false
        needsBack = (try? c.decodeIfPresent(Bool.self, forKey: .needsBack)) ?? false
        prescribed = try? c.decodeIfPresent(Prescribed.self, forKey: .prescribed)
        canSearch = (try? c.decodeIfPresent(Bool.self, forKey: .canSearch)) ?? false
    }

    private enum CodingKeys: String, CodingKey { case products, labelRead, needsBack, prescribed, canSearch }
}

/// What is asked of `supplement-identify`: text and a barcode read on the phone, or a name typed. Never the photo.
struct SupplementQuestion: Encodable, Sendable, Equatable {
    static let maxLines = 200
    static let maxLength = 160

    var barcode: String?
    var lines: [String]?
    var query: String?
    var locale: String

    init(barcode: String? = nil, lines: [String] = [], query: String? = nil, locale: String) {
        self.barcode = barcode
        let kept: [String] = lines.prefix(Self.maxLines).map { String($0.prefix(Self.maxLength)) }
        self.lines = kept.isEmpty ? nil : kept
        self.query = query.map { String($0.prefix(Self.maxLength)) }
        self.locale = locale
    }
}

/// What goes to the web search: a name, a brand or a barcode. Never the label's other lines, and never who asks.
struct SupplementResearchQuestion: Encodable, Sendable, Equatable {
    var query: String?
    var brand: String?
    var barcode: String?
    var locale: String

    init(query: String? = nil, brand: String? = nil, barcode: String? = nil, locale: String) {
        self.query = query.map { String($0.prefix(SupplementQuestion.maxLength)) }
        self.brand = brand.map { String($0.prefix(SupplementQuestion.maxLength)) }
        self.barcode = barcode
        self.locale = locale
    }

    var isEmpty: Bool { query == nil && barcode == nil }
}

/// Where a web search stands (`member_supplement_lookup`).
struct SupplementLookup: Decodable, Sendable, Equatable {
    enum Status: String, Sendable {
        case queued, searching, reading, done, failed
        case notFound = "not_found"
        var isOpen: Bool { self == .queued || self == .searching || self == .reading }
    }

    var id: String
    var status: Status
    var product: SupplementProduct?

    init(id: String, status: Status, product: SupplementProduct? = nil) { self.id = id; self.status = status; self.product = product }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.text(.id) ?? ""
        product = ((try? c.decodeIfPresent(SupplementProduct.self, forKey: .product)) ?? nil).flatMap { $0.name.isEmpty ? nil : $0 }
        // A step this app does not know is still a step.
        status = c.text(.status).map { Status(rawValue: $0) ?? .searching } ?? .failed
    }

    private enum CodingKeys: String, CodingKey { case id, status, product }
}

/// A sentence about one supplement that a person of the practice approved (`member_supplement_tips`). The app never writes one itself.
struct SupplementTip: Decodable, Sendable, Equatable {
    enum Kind: String, Sendable { case moment, food, effect, caution, learned }

    struct Source: Decodable, Sendable, Equatable {
        let title: String
        let url: String?

        init(title: String, url: String?) { self.title = title; self.url = url }

        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            title = c.text(.title) ?? c.text(.url) ?? ""
            url = c.text(.url)
        }

        private enum CodingKeys: String, CodingKey { case title, url }
    }

    /// Nil = a kind this app does not know; its words are still the practice's.
    let kind: Kind?
    let text: String
    let sources: [Source]
    /// Only on `food`, and only a clear yes. The sentence says it already.
    let emptyStomach: Bool

    init(kind: Kind?, text: String, sources: [Source] = [], emptyStomach: Bool = false) {
        self.kind = kind; self.text = text; self.sources = sources; self.emptyStomach = emptyStomach
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = c.text(.kind).flatMap(Kind.init(rawValue:))
        text = c.text(.text) ?? ""
        sources = ((try? c.decodeIfPresent([Source].self, forKey: .sources)) ?? []).filter { !$0.title.isEmpty }
        emptyStomach = (try? c.decodeIfPresent(Bool.self, forKey: .emptyStomach)) ?? false
    }

    private enum CodingKeys: String, CodingKey { case kind, text, sources, emptyStomach }
}

/// "What do you take it for?" Always the member's own answer, and never needed.
enum SupplementPurpose: String, Codable, Sendable, CaseIterable {
    case sleep, recovery, training, focus, energy, digestion, immunity
    case skinHair = "skin_hair", bonesJoints = "bones_joints"
    case general, practitioner, other
}

/// What the member adds: the product they checked, and how they already take it. `units` nil = they did not say, and that is fine.
struct OwnSupplementDraft: Encodable, Sendable, Equatable {
    var product: SupplementProduct
    var units: Double?
    var moments: [SupplementMoment]
    var daysRule: SupplementDaysRule
    var daysOfWeek: [Int]?
    var remind: Bool
    /// The prescription this product belongs to: that one keeps its dose, moments and ticks.
    var planId: String?
    /// The product of the bank, or the web search that will complete it later.
    var entityId: String? = nil
    var lookupId: String? = nil
    var purpose: SupplementPurpose? = nil
}

enum OwnSupplementStatus: String, Sendable { case active, paused, stopped }

/// What one day's ticked supplements brought (`member_supplement_nutrients`).
struct SupplementNutrients: Decodable, Sendable, Equatable {
    struct Entry: Decodable, Sendable, Equatable {
        let key: String
        let amount: Double
        let unit: String
        /// The supplements it came from.
        let from: [String]

        init(key: String, amount: Double, unit: String, from: [String]) {
            self.key = key; self.amount = amount; self.unit = unit; self.from = from
        }

        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            key = try c.decode(String.self, forKey: .key)
            amount = c.number(.amount) ?? 0
            unit = c.text(.unit) ?? ""
            from = (try? c.decodeIfPresent([String].self, forKey: .from)) ?? []
        }

        private enum CodingKeys: String, CodingKey { case key, amount, unit, from }
    }

    let day: String
    let nutrients: [Entry]

    /// Nothing known for a nutrient is nil, never zero.
    func entry(_ key: String) -> Entry? { nutrients.first { $0.key == key && $0.amount > 0 } }
}

extension KeyedDecodingContainer {
    /// Trimmed text; nil when it is missing, blank or not text.
    fileprivate func text(_ key: Key) -> String? {
        guard let raw = (try? decodeIfPresent(String.self, forKey: key)) ?? nil else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// A number, also when it was sent as text ("12.5").
    fileprivate func number(_ key: Key) -> Double? {
        if let value = (try? decodeIfPresent(Double.self, forKey: key)) ?? nil { return value.isFinite ? value : nil }
        guard let value = text(key).flatMap(Double.init), value.isFinite else { return nil }
        return value
    }
}
