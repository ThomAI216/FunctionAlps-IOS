import Foundation

/// Which cover an article, a lesson or a track gets (owner, 2026-12-23). Pure and stable: the same read always has the same cover,
/// from what the app knows of it, in this order: the words of its slug (the same in every language), its title, its tags, its
/// pillar. A read that names no theme stands on the app's green. In a list, two neighbours do not share a drawing.
enum LibraryCovers {
    // MARK: One read

    static func cover(for article: LibraryArticle) -> LibraryCover {
        cover(slug: article.slug, title: article.title, tags: article.tags, topic: article.topicKey)
    }

    static func cover(slug: String, title: String = "", tags: [String] = [], topic: String? = nil) -> LibraryCover {
        options(slug: slug, title: title, tags: tags, topic: topic)[0]
    }

    /// In the list's order; a read whose drawing is its neighbour's takes the next one of its theme.
    static func covers(for articles: [LibraryArticle]) -> [LibraryCover] {
        spread(articles.map { options(slug: $0.slug, title: $0.title, tags: $0.tags, topic: $0.topicKey) })
    }

    /// For reads the app knows by name only (a habit's, a care plan's).
    static func covers(named reads: [(slug: String, title: String)]) -> [LibraryCover] {
        spread(reads.map { options(slug: $0.slug, title: $0.title, tags: [], topic: nil) })
    }

    /// For the videos of the habits: their titles are all the app knows.
    static func covers(for videos: [LibraryVideo]) -> [LibraryCover] {
        covers(named: videos.map { (slug: "", title: $0.title) })
    }

    /// For the row of themes: no drawing twice while a theme has another.
    static func covers(topics: [LibrarySearch.Topic]) -> [LibraryCover] {
        var used: Set<CoverArtKind> = []
        return topics.map { topic in
            let choice = options(slug: topic.key, title: topic.name, tags: [], topic: topic.key)
            let cover = choice.first { !used.contains($0.art) } ?? choice[0]
            used.insert(cover.art)
            return cover
        }
    }

    /// The first choice unless the one before has the same drawing.
    static func spread(_ choices: [[LibraryCover]]) -> [LibraryCover] {
        var out: [LibraryCover] = []
        for choice in choices {
            guard let first = choice.first else { continue }
            let before = out.last?.art
            out.append(choice.first { $0.art != before } ?? first)
        }
        return out
    }

    // MARK: A track and its lessons

    /// "Your Pathway", what the practice sent.
    static let pathway = LibraryCover(theme: .foundations, art: .steps)

    /// A track's large cover: its theme's own drawing.
    static func track(slug: String, title: String, pillar: String?) -> LibraryCover {
        let known = theme(topic: pillar) ?? theme(words: Words(slug)) ?? theme(words: Words(title)) ?? .foundations
        return LibraryCover(theme: known, art: drawings(known, seed: slug)[0])
    }

    static func track(_ track: TrackWithProgress) -> LibraryCover {
        Self.track(slug: track.slug, title: track.title, pillar: track.pillar)
    }

    /// A track the practice made for one member: its title says what it is about.
    static func track(_ track: PersonalTrack) -> LibraryCover {
        Self.track(slug: track.id, title: track.title, pillar: nil)
    }

    /// One cover per lesson, in the track's order.
    static func lessons(of track: TrackWithProgress) -> [LibraryCover] {
        lessons(track.lessons.map { (slug: $0.contentSlug, title: $0.title) }, in: Self.track(track).theme)
    }

    /// The lessons of one track: all on the track's colours, each with its own small drawing. A lesson whose words name an idea has
    /// that one; the rest share out what is left, and no drawing comes back while another is free.
    static func lessons(_ lessons: [(slug: String, title: String)], in theme: CoverTheme) -> [LibraryCover] {
        let named: [CoverArtKind?] = lessons.map { idea(Words($0.slug), theme) ?? idea(Words($0.title), theme) }
        let all = lessonDrawings(theme)
        var used: Set<CoverArtKind> = Set(named.compactMap { $0 })
        var arts: [CoverArtKind] = []
        for wanted in named {
            if let wanted, wanted != arts.last {
                arts.append(wanted)
                continue
            }
            let before = arts.last
            let next = all.first { !used.contains($0) && $0 != before } ?? all.first { $0 != before } ?? all[0]
            used.insert(next)
            arts.append(next)
        }
        return arts.map { LibraryCover(theme: theme, art: $0) }
    }

    // MARK: Themes

    /// The theme of a pillar key or name; nil for one that names none (`foundations`, an unknown word).
    static func theme(topic: String?) -> CoverTheme? {
        switch LibraryLogic.topicKey(topic) {
        case "sommeil": .sleep
        case "energie": .energy
        case "focus", "concentration": .focus
        case "mood", "humeur", "hormones", "relations", "social": .mood
        case "intestin", "digestion": .digestion
        case "stress", "mind", "mental": .stress
        case "mouvement", "exercise": .movement
        case "nutrition", "food", "inflammation": .nutrition
        case "breath", "breathing", "respiration": .breathing
        case "light", "daylight", "lumiere": .daylight
        case "caffeine": .caffeine
        default: nil
        }
    }

    /// The covers a read may have, the best first; never empty.
    static func options(slug: String, title: String, tags: [String], topic: String?) -> [LibraryCover] {
        let pillar = theme(topic: topic)
        let names = [Words(slug), Words(title)]
        // A narrower subject says more than the pillar: light, coffee, breathing, a walk after a meal.
        let narrow: CoverTheme? = names.compactMap { subject($0, pillar: pillar) }.first ?? tagged(tags)
        let named: CoverTheme? = names.compactMap { theme(words: $0) }.first
        let chosen: CoverTheme = narrow ?? pillar ?? named ?? .foundations
        // The theme's own drawing is what the read is about, unless its words name a smaller idea.
        let small: CoverArtKind? = names.compactMap { idea($0, chosen) }.first
        var arts: [CoverArtKind] = drawings(chosen, seed: slug.isEmpty ? title : slug)
        if let small { arts = [small] + arts.filter { $0 != small } }
        return arts.map { LibraryCover(theme: chosen, art: $0) }
    }

    private static func tagged(_ tags: [String]) -> CoverTheme? {
        for tag in tags {
            let name = tag.hasPrefix("pillar:") ? String(tag.dropFirst("pillar:".count)) : tag
            switch theme(topic: name) {
            case .breathing?: return .breathing
            case .daylight?: return .daylight
            case .focus?: return .focus
            case .caffeine?: return .caffeine
            case .mood? where name != "hormones": return .mood
            default: continue
            }
        }
        return nil
    }

    private static func subject(_ words: Words, pillar: CoverTheme?) -> CoverTheme? {
        if words.has("caffeine", "cafeine", "coffee", "cafe") { return .caffeine }
        if words.has("daylight", "sunlight", "lumiere", "soleil") { return .daylight }
        if words.has("light"), pillar != .nutrition, pillar != .movement { return .daylight }
        if words.has("breathe", "breathing", "breath", "breathwork", "respirer", "respirez", "respiration", "souffle") { return .breathing }
        if words.has("walk", "walking", "marche", "marcher"), words.has("meal", "meals", "eating", "repas") { return .digestion }
        if words.has("focus", "concentration") { return .focus }
        if words.together("good things") || words.together("bonnes choses") || words.has("gratitude", "connection", "lien", "liens") { return .mood }
        return nil
    }

    /// The theme a read's own words name, when it has no pillar.
    private static func theme(words: Words) -> CoverTheme? {
        if words.has("sleep", "sommeil", "nsdr", "nidra", "dormir", "night", "nuit") { return .sleep }
        if words.has("gut", "digestion", "ventre", "intestin", "microbiome", "bloating") { return .digestion }
        if words.has("stress", "calm", "calme", "meditation") { return .stress }
        if words.has("movement", "mouvement", "exercise", "exercice", "strength", "force", "muscle", "training", "workout", "mobility", "mobilite", "flow", "walking", "walk", "marche", "sitting") { return .movement }
        if words.has("meal", "meals", "repas", "eating", "protein", "proteines", "carbs", "magnesium", "omega", "nutrition", "food") { return .nutrition }
        if words.has("energy", "energie", "engine") { return .energy }
        return nil
    }

    // MARK: Drawings

    /// A small idea named by the words, where it makes sense for the theme.
    private static func idea(_ words: Words, _ theme: CoverTheme) -> CoverArtKind? {
        if words.together("3 2 1") { return .countdown }
        if words.has("caffeine", "cafeine", "coffee", "cafe") { return .fading }
        if words.together("good things") || words.together("bonnes choses") { return .goodThings }
        if theme == .sleep {
            if words.has("architecture", "cycles", "stages") { return .night }
            if words.has("breaks", "broken", "wake", "waking", "brise", "reveils") { return .broken }
            if words.has("evening", "ramp", "descente", "soir") { return .descent }
            if words.has("light", "lumiere", "daylight") { return .daylight }
        }
        if words.has("walk", "walking", "marche", "marcher", "sitting", "steps", "pas"), theme == .movement || theme == .digestion || theme == .energy { return .steps }
        if words.has("keep", "last", "habits", "garder", "habitudes") { return .keep }
        return nil
    }

    /// The drawings of a theme, its own first. The green one has no drawing of its own: the slug chooses, always the same.
    static func drawings(_ theme: CoverTheme, seed: String) -> [CoverArtKind] {
        switch theme {
        case .sleep: return [.sleep, .descent, .night, .keep]
        case .energy: return [.energy, .horizon, .keep]
        case .focus: return [.focus, .horizon, .keep]
        case .mood: return [.mood, .goodThings, .keep]
        case .digestion: return [.digestion, .steps, .keep]
        case .stress: return [.stress, .breathing, .keep]
        case .movement: return [.movement, .steps, .keep]
        case .nutrition: return [.nutrition, .goodThings, .keep]
        case .breathing: return [.breathing, .stress, .keep]
        case .daylight: return [.daylight, .horizon, .keep]
        case .caffeine: return [.fading, .horizon, .keep]
        case .foundations:
            let own: [CoverArtKind] = [.keep, .goodThings, .steps]
            let start = stable(seed) % own.count
            return Array(own[start...] + own[..<start])
        }
    }

    /// For the lessons of a track: the small ideas first, the theme's own drawing (already on the track's cover) last.
    private static func lessonDrawings(_ theme: CoverTheme) -> [CoverArtKind] {
        let extra: [CoverArtKind] = theme == .sleep ? [.night, .descent] : [.goodThings, .horizon]
        let own = drawings(theme, seed: "")
        var out = extra
        let more: [CoverArtKind] = Array(own.dropFirst()) + [.goodThings, .steps, .horizon, own[0]]
        for art in more where !out.contains(art) { out.append(art) }
        return out
    }

    /// A small number from a text, the same on every phone and every day (Swift's own hash changes at each launch).
    static func stable(_ text: String) -> Int {
        var value: UInt32 = 2_166_136_261
        for byte in text.utf8 { value = (value ^ UInt32(byte)) &* 16_777_619 }
        return Int(value % 9_973)
    }

    /// A slug or a title as plain lowercase words, without accents or signs.
    struct Words {
        private let list: [String]

        init(_ text: String) {
            let plain = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX")).lowercased()
            list = plain.split { !($0.isLetter || $0.isNumber) }.map(String.init)
        }

        func has(_ words: String...) -> Bool { words.contains { list.contains($0) } }

        func together(_ phrase: String) -> Bool {
            " \(list.joined(separator: " ")) ".contains(" \(phrase) ")
        }
    }
}
