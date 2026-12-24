import Foundation

// TO JOIN: the brain's versions of these take their place (docs/orbi.md, "Curious first, then one thing"). Until then a tap is said like any words.
extension OrbiModel {
    func answer(_ choice: OrbiAsk.Choice) { Task { await say(choice.label) } }

    func playDone(_ ref: String) { rating = ref }

    func rate(_ ref: String, _ how: OrbiRating) {
        rated[ref] = how
        if rating == ref { rating = nil }
    }

    func somethingElse() { Task { await say(String(localized: "orbi.play.else", defaultValue: "Something else")) } }
}
