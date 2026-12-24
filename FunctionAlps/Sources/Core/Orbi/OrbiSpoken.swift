import Foundation

/// A few words the phone understands by itself when they are all that was said: they are about what is on the screen, and no model is needed. The rest goes to
/// Orbi, with what is shown.
enum OrbiSpoken: Sendable, Equatable {
    case yes, no, nth(Int), close, next, back, pause

    static func read(_ words: String) -> OrbiSpoken? {
        let plain = SpokenTurns.plain(words).filter { !polite.contains($0) }
        guard !plain.isEmpty, plain.count <= 6 else { return nil }
        let said = plain.joined(separator: " ")
        if yesWords.contains(said) { return .yes }
        if noWords.contains(said) { return .no }
        if closeWords.contains(said) { return .close }
        if nextWords.contains(said) { return .next }
        if backWords.contains(said) { return .back }
        if pauseWords.contains(said) { return .pause }
        // "The first one", "I'll take the second", "je prends la première".
        let rest = plain.filter { !around.contains($0) }
        guard rest.count == 1, let n = ordinals[rest[0]] else { return nil }
        // "One" and "two" alone may be an amount: only a rank counts, or "number two".
        if cardinals.contains(rest[0]), !plain.contains("number"), !plain.contains("numero") { return nil }
        return .nth(n)
    }

    private static let polite: Set<String> = ["please", "thanks", "thank", "you", "orbi", "merci", "svp", "stp", "s", "il", "te", "vous", "plait", "alors", "well", "bitte", "danke", "grazie", "favore"]
    private static let yesWords: Set<String> = ["yes", "yeah", "yep", "ok", "okay", "sure", "yes do it", "do it", "go ahead", "yes go ahead", "yes ok", "oui", "ouais", "d accord", "oui d accord", "vas y", "oui vas y", "allez y", "oui allez y", "ok oui", "oui ok", "oui c est bon", "c est bon", "ja", "ja genau", "genau", "ja mach das", "mach das", "si", "si va bene", "va bene", "si certo", "certo"]
    private static let noWords: Set<String> = ["no", "nope", "no leave it", "leave it", "non", "non laisse", "laisse", "laissez", "non laissez", "laisse tomber", "nein", "nein lass es", "lass es", "lascia stare", "no lascia stare"]
    private static let closeWords: Set<String> = ["close", "close it", "close that", "close this", "back to the conversation", "ferme", "fermez", "ferme le", "ferme la", "ferme ca", "fermez le", "fermez la", "fermez ca", "on ferme", "retour a la conversation", "schliessen", "schliess es", "mach es zu", "zuruck zum gesprach", "chiudi", "chiudilo", "chiudila"]
    private static let nextWords: Set<String> = ["next", "next step", "next one", "the next step", "suivant", "suivante", "etape suivante", "l etape suivante", "la suite", "prochaine etape", "weiter", "nachster schritt", "der nachste schritt", "avanti", "prossimo", "prossimo passo", "il prossimo passo"]
    private static let backWords: Set<String> = ["back", "go back", "previous", "previous step", "the step before", "retour", "precedent", "precedente", "etape precedente", "l etape precedente", "l etape d avant", "zuruck", "schritt zuruck", "indietro", "passo indietro"]
    private static let pauseWords: Set<String> = ["pause", "stop", "stop it", "stop listening", "arrete", "arretez", "arrete d ecouter", "arretez d ecouter", "mets en pause", "mettez en pause", "stoppe", "stopp", "hor auf", "hor auf zuzuhoren", "pausa", "fermati", "smetti di ascoltare"]
    private static let around: Set<String> = ["the", "one", "i", "ll", "take", "want", "d", "like", "number", "that", "this", "open", "start", "show", "me", "le", "la", "l", "je", "j", "prends", "veux", "voudrais", "numero", "celui", "celle", "ouvre", "ouvrez", "montre", "lance", "go", "for", "with", "pour", "choose", "choisis", "der", "die", "das", "den", "ich", "nehme", "mochte", "will", "nummer", "offne", "zeig", "mir", "il", "lo", "prendo", "voglio", "vorrei", "apri", "mostra", "mi"]
    private static let cardinals: Set<String> = ["two", "three", "deux", "trois", "1", "2", "3", "un", "une"]
    private static let ordinals: [String: Int] = [
        "first": 1, "1st": 1, "premier": 1, "premiere": 1, "1er": 1, "1ere": 1, "1": 1, "un": 1,
        "second": 2, "2nd": 2, "deuxieme": 2, "seconde": 2, "2eme": 2, "2e": 2, "two": 2, "deux": 2, "2": 2,
        "third": 3, "3rd": 3, "troisieme": 3, "3eme": 3, "3e": 3, "three": 3, "trois": 3, "3": 3,
        "fourth": 4, "4th": 4, "quatrieme": 4, "4eme": 4,
        "erste": 1, "ersten": 1, "erster": 1, "erstes": 1, "primo": 1, "prima": 1,
        "zweite": 2, "zweiten": 2, "zweiter": 2, "zweites": 2, "secondo": 2, "seconda": 2,
        "dritte": 3, "dritten": 3, "dritter": 3, "drittes": 3, "terzo": 3, "terza": 3,
    ]
}

/// What stands on the page when something is said, as far as a word can settle it.
struct OrbiInView: Sendable, Equatable {
    /// Something that waits for a yes, since when, and whether a spoken yes is enough.
    struct Waits: Sendable, Equatable {
        let ref: String
        let since: Date
        let spoken: Bool
    }

    /// One thing he shows that opens here: its card, and which of its things.
    struct Thing: Sendable, Equatable {
        let ref: String
        let index: Int
    }

    enum Open: Sendable, Equatable { case steps, other }

    var waits: [Waits] = []
    /// The answers to tap, without "pick for me".
    var choices: [OrbiAsk.Choice] = []
    var things: [Thing] = []
    /// What is open in front.
    var open: Open?

    enum Settled: Sendable, Equatable {
        case confirm(String), decline(String), answer(OrbiAsk.Choice), start(Thing), close, next, back, pause
        /// It is for Orbi.
        case send
    }

    /// `began`: when the first of these words was heard.
    func settle(_ words: String, began: Date) -> Settled {
        guard let spoken = OrbiSpoken.read(words) else { return .send }
        switch spoken {
        // Only when there is one thing to say yes to, and it stood there before they began to speak.
        case .yes: return only(began).flatMap { $0.spoken ? .confirm($0.ref) : nil } ?? .send
        case .no: return only(began).map { .decline($0.ref) } ?? .send
        case .nth(let n):
            guard open == nil else { return .send }
            if !choices.isEmpty { return choices.count >= n ? .answer(choices[n - 1]) : .send }
            return things.count >= n ? .start(things[n - 1]) : .send
        case .close: return open == nil ? .send : .close
        case .next: return open == .steps ? .next : .send
        case .back: return open == .steps ? .back : open == nil ? .send : .close
        case .pause: return .pause
        }
    }

    private func only(_ began: Date) -> Waits? {
        guard waits.count == 1, let one = waits.first, one.since < began else { return nil }
        return one
    }
}
