import SwiftUI

/// What they are telling: one paragraph that grows, Orbi under it, listening, and the cards that come of it, whole, as they talk. He says nothing meanwhile.
struct OrbiLiveTurn: View {
    let model: OrbiModel
    let words: String
    let seated: Bool
    @Environment(\.orbiPaint) private var paint
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.groundInk) private var inks

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(words).font(FATypography.sans(16, relativeTo: .body)).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .modifier(CheckinHush(paint: paint))
                .accessibilityLabel(String(localized: "coach.a11y.you", defaultValue: "You: \(words)"))
                .accessibilityAddTraits(.updatesFrequently)
            listening
            ForEach(model.unanswered ? [] : model.conversation.live) { card in
                OrbiCardView(model: model, card: card, subject: .constant(nil)).id(card.ref)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .foregroundStyle(inks.ink)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.45), value: model.conversation.live.map(\.ref))
    }

    private var listening: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 16))
        return layout {
            OrbiSeat(size: typeSize.isAccessibilitySize ? 84 : 104, taken: seated)
            VStack(alignment: .leading, spacing: 3) {
                Text(String(localized: "orbi.bar.listening", defaultValue: "I'm listening")).font(FATypography.display(18, relativeTo: .headline))
                Text(String(localized: "orbi.voice.tapDone", defaultValue: "Tap me when you've finished")).font(FATypography.sans(14, relativeTo: .footnote))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, -6)
        .modifier(CheckinHush(paint: paint))
    }
}

/// "Paused", or what the stop square does: one small line over the field.
struct OrbiVoiceLine: View {
    let words: String
    let symbol: String
    @Environment(\.groundInk) private var inks

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).accessibilityHidden(true)
            Text(words).font(FATypography.sans(14, .medium, relativeTo: .footnote)).multilineTextAlignment(.center)
        }
        .foregroundStyle(inks.ink)
        .padding(.horizontal, 16)
        .accessibilityElement(children: .combine)
    }
}
