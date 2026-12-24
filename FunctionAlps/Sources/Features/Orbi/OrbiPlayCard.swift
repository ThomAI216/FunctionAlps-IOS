import SwiftUI

/// The one thing he picked for now: large, with its button; used, it asks how it was. "Something else" gives another.
struct OrbiPlayCard: View {
    let model: OrbiModel
    let card: OrbiCard
    let play: OrbiPlay
    let thing: OrbiPlayable

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Just used: that is what waits, where the eye is.
            if model.rating == card.ref { OrbiHowWasIt(model: model, ref: card.ref) }
            face
            OrbiOfferError(model: model, key: card.ref)
            if model.rating != card.ref, !model.added.contains(card.ref + "|rated") {
                OrbiLink(title: String(localized: "orbi.else", defaultValue: "Something else?"), wide: true) { Task { await model.somethingElse() } }.disabled(model.waiting)
            }
        }
    }

    private func start() { model.begin(card) }

    @ViewBuilder
    private var face: some View {
        switch thing {
        case .breath(let minutes, let row):
            if let row { OrbiActionCard(card: row, minutes: minutes, onStart: start) } else {
                big(ActionCardKind.breath.label, minutes) { OrbiBigGround(tone: .quiet, art: .breath) }
            }
        case .video:
            big(play.kind == .nsdr ? "NSDR" : String(localized: "library.video.a11y", defaultValue: "Video"), play.minutes) {
                OrbiBigGround(tone: play.kind == .nsdr ? .sleep : .quiet, art: play.kind == .nsdr ? .sleep : .contour)
            }
        case .workout(let item, _): WorkoutBigCard(item: item, lead: "", height: OrbiBig.height(alone: true), onOpen: start)
        case .article(let article): OrbiArticles(model: model, items: [article])
        }
    }

    private func big(_ kind: String, _ minutes: Int?, @ViewBuilder _ ground: () -> some View) -> some View {
        OrbiBigCard(line: [kind, PlanLogic.minutesLabel(minutes)].compactMap { $0 }.joined(separator: ", "), title: play.title,
                    action: String(localized: "orbi.play.here", defaultValue: "Starts here, in the conversation"), symbol: "play.fill", start: start, ground: ground)
    }
}
