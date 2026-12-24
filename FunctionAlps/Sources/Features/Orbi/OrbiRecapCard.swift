import SwiftUI

/// "Your morning": the cards of a stretch once more, whole, one after the other, as one calm list on glass. Each is the card itself: changed here, it is changed
/// where it was made too.
struct OrbiRecapCard: View {
    let model: OrbiModel
    let title: String
    let refs: [String]
    @Environment(\.orbiPaint) private var paint
    @Environment(\.groundInk) private var inks

    private var cards: [OrbiCard] { model.conversation.recapped(refs) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(FATypography.display(32, relativeTo: .largeTitle)).foregroundStyle(inks.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 6).padding(.top, 6)
            ForEach(cards) { card in OrbiCardView(model: model, card: card, subject: .constant(nil)).id("recap|" + card.ref) }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(CheckinPane(paint: paint, radius: 40))
        .padding(.horizontal, -6)
    }
}
