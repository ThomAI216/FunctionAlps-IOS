import Foundation

// Where the "About" pages lead, and how a read under "Related reading" is drawn (owner, 2026-12-23). Pure, so it is tested.

enum SignalAboutLinks {
    /// A signal's explanation; its days when the practice has not published one, so a card never opens an empty page.
    static func route(to signal: TrendSignal, published: Bool) -> Route {
        published ? .signalAbout(signal.rawValue) : .trendSignal(signal)
    }

    /// The six in the ring's order, without the page's own signal.
    static func others(than key: SignalAboutKey) -> [TrendSignal] {
        FeelingValues.order.compactMap(TrendSignal.init).filter { $0 != key.trendSignal }
    }
}

/// The cover of a read: a coloured ground and one of the app's fine drawings, both from what the read is about.
struct RelatedCover: Equatable, Sendable {
    let theme: SignalTheme
    let art: FineArtKind

    /// In the list's order. Two neighbours never share a drawing: the second takes its topic's other one.
    static func covers(for articles: [LibraryArticle]) -> [RelatedCover] {
        var out: [RelatedCover] = []
        for article in articles {
            let look = look(for: article)
            out.append(RelatedCover(theme: look.theme, art: out.last?.art == look.art ? look.other : look.art))
        }
        return out
    }

    private static func look(for article: LibraryArticle) -> (theme: SignalTheme, art: FineArtKind, other: FineArtKind) {
        // A narrower subject in the tags says more than the pillar.
        for tag in article.tags {
            switch tag.hasPrefix("pillar:") ? String(tag.dropFirst("pillar:".count)) : tag {
            case "breath", "breathing", "respiration": return (.breath, .breath, .mind)
            case "focus": return (.focus, .deep, .mind)
            case "light": return (.light, .sun, .charge)
            case "relations", "social": return (.social, .linked, .voice)
            default: continue
            }
        }
        return switch article.topicKey {
        case "sommeil": (.sleep, .sleep, .breath)
        case "energie": (.energy, .charge, .sun)
        case "stress": (.stress, .mind, .breath)
        case "intestin": (.digestion, .gut, .cloud)
        case "nutrition": (.food, .cloud, .molecule)
        case "mouvement": (.move, .move, .charge)
        case "hormones": (.mood, .linked, .molecule)
        case "inflammation": (.protein, .molecule, .linked)
        default: (.other, .voice, .linked)
        }
    }
}
