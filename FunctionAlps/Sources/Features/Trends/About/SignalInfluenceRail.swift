import SwiftUI

/// "What influences it": one tall card per influence in its own colour, side by side. A card about one of the six signals shows that
/// signal's drawing and Home's colour at the member's level; steps and meals show their days as a line, the others a fine drawing. The tallest sets the height, so no
/// sentence is ever cut. At the largest text sizes the cards stand under each other instead.
struct SignalInfluenceRail: View {
    let cards: [SignalInfluenceCard]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(spacing: 12) { ForEach(cards) { SignalInfluenceView(card: $0) } }
        } else {
            ScrollViewReader { proxy in ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(cards) { card in
                        SignalInfluenceView(card: card, fills: true)
                            .frame(width: 300)
                            .frame(minHeight: 340, maxHeight: .infinity)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, 20, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            #if DEBUG
            .task {
                let card = Showcase.aboutPage.card
                guard Showcase.screen == .signalAboutEnergyMiddle, cards.indices.contains(card), card > 0 else { return }
                try? await Task.sleep(for: .seconds(2))
                proxy.scrollTo(cards[card].id, anchor: .leading)
            }
            #endif
            }
            .padding(.horizontal, -20)
        }
    }
}

private struct SignalInfluenceView: View {
    let card: SignalInfluenceCard
    var fills = false

    var body: some View {
        let text = card.text
        AboutCard(theme: card.theme, signal: card.signal?.kind, level: card.level, fills: fills) {
            VStack(alignment: .leading, spacing: 12) {
                Text(text.head)
                    .font(FATypography.display(text.head.count > 90 ? 20 : (text.head.count > 60 ? 22 : 25), relativeTo: .title2))
                    .fixedSize(horizontal: false, vertical: true)
                if let rest = text.rest { sentence(rest) }
                if !card.influence.why.isEmpty { sentence(card.influence.why) }
                // The drawing carries the card: it stands in the middle of all the words leave free (owner, 2026-12-27).
                if let kind = card.signal?.kind {
                    Spacer(minLength: 6)
                    AboutInstrument(kind: kind, score: card.level, hours: card.hours).padding(.horizontal, -8)
                    Spacer(minLength: 6)
                } else if let own = card.own {
                    Spacer(minLength: 6)
                    SignalCurve(line: own.line, height: 130, small: true).padding(.horizontal, -10)
                    Spacer(minLength: 6)
                } else {
                    // Neither a signal nor days of the member's own: every card still has something that moves (owner, 2026-12-23).
                    FineArt(Self.art(card.influence.icon))
                        .frame(maxWidth: .infinity, minHeight: 190, maxHeight: fills ? 280 : 220)
                        .padding(.horizontal, -14)
                        // Before the space under it, which only takes what is over.
                        .layoutPriority(1)
                    Spacer(minLength: 0)
                }
                foot
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// The drawing of an influence, by the content's `icon` name.
    static func art(_ icon: String) -> FineArtKind {
        switch icon {
        case "social": .linked
        case "light": .sun
        case "caffeine": .charge
        case "water": .gut
        case "breath": .breath
        case "move": .move
        case "food": .cloud
        case "mind": .mind
        case "time": .deep
        case "alcohol", "screen", "sleep": .sleep
        default: .contour
        }
    }

    private func sentence(_ text: String) -> some View {
        Text(text).font(FATypography.sans(16, relativeTo: .body)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
    }

    /// The member's own on the left, how sure the practice is on the right; under each other when one line cannot hold them.
    private var foot: some View {
        let evidence = card.influence.evidence.isEmpty ? nil : card.evidence.phrase
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                if let own = card.own { Text(own.label).fixedSize(); Spacer(minLength: 8) }
                if let evidence { Text(evidence).fixedSize() }
            }
            VStack(alignment: .leading, spacing: 3) {
                if let own = card.own { Text(own.label).fixedSize(horizontal: false, vertical: true) }
                if let evidence { Text(evidence).fixedSize(horizontal: false, vertical: true) }
            }
        }
        .font(FATypography.sans(14, .medium, relativeTo: .footnote))
    }
}
