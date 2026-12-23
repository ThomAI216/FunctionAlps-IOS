import Foundation

// When the member takes their supplements today, and how long each one acts (docs/SUPPLEMENTS_ENGINE.md): the answer of
// `member_supplement_day`. Reading is lenient: one odd line never loses the day.

/// What the product's main active compound does over time. It is only sent once a person of the practice approved it.
struct SupplementEffect: Decodable, Sendable, Equatable {
    enum Kind: String, Sendable {
        /// Felt within hours: from, strongest, until.
        case felt
        /// Builds up over weeks.
        case builds
        case steady
    }

    /// Minutes after taking. The strongest moment is always known, a start or an end only when a source gives it: a missing one is
    /// drawn softly and never said.
    struct Course: Sendable, Equatable {
        let starts: Int?
        let peaks: Int
        let ends: Int?
        /// The end is only the longest time a study tested: it acts at least until then.
        var endsFloor = false

        /// Where the light begins: without a start, when it is taken.
        var from: Int { starts ?? 0 }
        /// Where the light has faded, only for drawing. Without an end it fades over a fixed 90 minutes after the strongest moment (the
        /// server sends no half-life: the bank has a low and a high one). An end that is a floor still has light, and fades after it.
        var to: Int {
            guard let ends else { return min(peaks + Self.softly, Self.longest) }
            return endsFloor ? max(ends, min(ends + Self.softly, Self.longest)) : ends
        }

        private static let softly = 90
        fileprivate static let longest = 1410
    }

    let kind: Kind
    /// The compound's key in the bank, "caffeine".
    let key: String?
    /// Only for `felt`, and only with a strongest moment. Nil when the times do not make sense: nothing is drawn or said then.
    let course: Course?
    /// The compound, when it is not the product's own name: "Caffeine".
    let label: String?
    /// The approved sentence.
    let words: String?
    let emptyStomach: Bool?
    /// The approved word of care, for the supplement's own page.
    let caution: String?

    init(kind: Kind, key: String? = nil, starts: Int? = nil, peaks: Int? = nil, ends: Int? = nil, endsFloor: Bool = false, label: String? = nil, words: String? = nil,
         emptyStomach: Bool? = nil, caution: String? = nil) {
        self.kind = kind
        self.key = key
        self.label = label
        self.words = words
        self.emptyStomach = emptyStomach
        self.caution = caution
        course = kind == .felt ? Self.course(starts: starts, peaks: peaks, ends: ends, endsFloor: endsFloor) : nil
    }

    private static func course(starts: Int?, peaks: Int?, ends: Int?, endsFloor: Bool) -> Course? {
        guard let peaks, peaks >= 0, peaks < Course.longest else { return nil }
        if let starts, starts < 0 || starts > peaks { return nil }
        if let ends, ends < peaks || ends <= (starts ?? 0) || ends >= 1440 { return nil }
        return Course(starts: starts, peaks: peaks, ends: ends, endsFloor: ends != nil && endsFloor)
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // A kind we do not know is no effect at all, rather than a guess.
        guard let kind = Kind(rawValue: try c.decode(String.self, forKey: .kind)) else {
            throw DecodingError.dataCorruptedError(forKey: .kind, in: c, debugDescription: "unknown kind")
        }
        func minutes(_ key: CodingKeys) -> Int? {
            guard let value = (try? c.decodeIfPresent(Double.self, forKey: key)) ?? nil, value.isFinite, abs(value) < 1e6 else { return nil }
            return Int(value.rounded())
        }
        func text(_ key: CodingKeys) -> String? {
            let raw = ((try? c.decodeIfPresent(String.self, forKey: key)) ?? nil)?.trimmingCharacters(in: .whitespacesAndNewlines)
            return raw?.isEmpty == false ? raw : nil
        }
        self.init(kind: kind, key: text(.key), starts: minutes(.starts), peaks: minutes(.peaks), ends: minutes(.ends), endsFloor: ((try? c.decodeIfPresent(Bool.self, forKey: .endsFloor)) ?? nil) ?? false,
                  label: text(.label), words: text(.words), emptyStomach: (try? c.decodeIfPresent(Bool.self, forKey: .emptyStomach)) ?? nil, caution: text(.caution))
    }

    private enum CodingKeys: String, CodingKey { case kind, key, starts, peaks, ends, endsFloor, label, words, emptyStomach, caution }
}

/// One supplement at one of its moments today.
struct SupplementTaken: Decodable, Sendable, Equatable, Identifiable {
    let supplementId: String
    let name: String
    let moment: SupplementMoment
    /// Minutes after midnight: the tick's time, else the usual time of that moment in the member's week.
    let minute: Int?
    let ticked: Bool
    let effect: SupplementEffect?

    /// The same as `SupplementLogic.Row.id`.
    var id: String { supplementId + "." + moment.rawValue }

    init(supplementId: String, name: String, moment: SupplementMoment, at: String?, ticked: Bool, effect: SupplementEffect? = nil) {
        self.supplementId = supplementId
        self.name = name
        self.moment = moment
        minute = DialClock.minutes(at)
        self.ticked = ticked
        self.effect = effect
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let raw = (try? c.decodeIfPresent(String.self, forKey: .moment)) ?? nil
        self.init(supplementId: try c.decode(String.self, forKey: .id), name: try c.decode(String.self, forKey: .name),
                  moment: raw.flatMap(SupplementMoment.init(rawValue:)) ?? .day,
                  at: (try? c.decodeIfPresent(String.self, forKey: .at)) ?? nil,
                  ticked: ((try? c.decodeIfPresent(Bool.self, forKey: .ticked)) ?? nil) ?? false,
                  effect: (try? c.decodeIfPresent(SupplementEffect.self, forKey: .effect)) ?? nil)
    }

    private enum CodingKeys: String, CodingKey { case id, name, moment, at, ticked, effect }
}

struct SupplementDay: Decodable, Sendable, Equatable {
    /// "yyyy-MM-dd"
    let day: String
    let taken: [SupplementTaken]

    init(day: String, taken: [SupplementTaken]) {
        self.day = day
        self.taken = taken
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        day = ((try? c.decodeIfPresent(String.self, forKey: .day)) ?? nil) ?? ""
        let lines = ((try? c.decodeIfPresent([Line].self, forKey: .taken)) ?? nil) ?? []
        var seen: Set<String> = []
        taken = lines.compactMap(\.value).filter { !$0.name.isEmpty && seen.insert($0.id).inserted }
    }

    /// A line that cannot be read is left out.
    private struct Line: Decodable {
        let value: SupplementTaken?
        init(from decoder: any Decoder) throws { value = try? SupplementTaken(from: decoder) }
    }

    private enum CodingKeys: String, CodingKey { case day, taken }
}
