import Foundation

// TO JOIN (docs/orbi.md, "While they talk, and when they have finished"): the brain's own take the place of these.
extension OrbiModel {
    /// At each breath, with the paragraph so far.
    func tells(_ paragraph: String) {}

    /// The paragraph is over.
    func told(_ paragraph: String) async { await say(paragraph) }

    /// It was dropped.
    func unsaid() { conversation.live = [] }

    func changeLive(_ ref: String, _ change: (inout OrbiAct) -> Void) {
        guard let i = conversation.live.firstIndex(where: { $0.ref == ref }) else { return }
        change(&conversation.live[i].act)
    }

    func dropLive(_ ref: String) { conversation.live.removeAll { $0.ref == ref } }
}
