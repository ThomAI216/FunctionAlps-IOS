import SwiftUI

/// Today's session in fewer minutes: what is kept, minute by minute and block by block. The practice's own session stays as it is written.
struct OrbiShortCard: View {
    let model: OrbiModel
    let card: OrbiCard
    let short: OrbiShortSession
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var opening = false

    var body: some View {
        OrbiDeepCard(tone: .move) {
            VStack(alignment: .leading, spacing: 0) {
                head
                minutes.padding(.top, 14)
                OrbiDrawing(sketch: .kept(minutes: short.minutes, of: short.fullMinutes)).frame(height: 58).padding(.top, 8)
                blocks.padding(.top, 8)
                FuelButton(title: String(localized: "orbi.short.start", defaultValue: "Start"), busy: opening, action: start).padding(.top, 10)
                OrbiLink(title: String(localized: "orbi.short.keep", defaultValue: "Keep the \(short.fullMinutes) minutes"), wide: true, action: whole)
                OrbiOfferError(model: model, key: card.ref)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var head: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(when).font(FATypography.sans(14, relativeTo: .subheadline)).monospacedDigit()
            Text(short.title).font(FATypography.display(28, relativeTo: .title)).padding(.trailing, typeSize.isAccessibilitySize ? 0 : 128)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .topTrailing) {
            if !typeSize.isAccessibilitySize { FineArt(.move).frame(width: 176, height: 176).offset(x: 40, y: -42) }
        }
        .accessibilityElement(children: .combine)
    }

    private var when: String {
        let today = String(localized: "orbi.today", defaultValue: "Today")
        return short.at.map { today + ", " + $0 } ?? today
    }

    private var minutes: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            FuelNumber(value: String(short.minutes), unit: "min", size: 64)
            Spacer(minLength: 8)
            Text(String(localized: "orbi.short.of", defaultValue: "instead of \(short.fullMinutes)")).font(FATypography.sans(15, relativeTo: .callout))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "orbi.short.instead", defaultValue: "\(short.minutes) min instead of \(short.fullMinutes)"))
    }

    private var blocks: some View {
        VStack(spacing: 0) {
            ForEach(Array(short.blocks.enumerated()), id: \.offset) { index, block in
                if index > 0 { OrbiRule() }
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(ActionCardLogic.pick(block.name, block.nameFr, locale: ConsentLogic.locale()) ?? block.name).font(FATypography.sans(16, relativeTo: .body))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(OrbiCardWords.block(block)).font(FATypography.sans(15, relativeTo: .callout)).monospacedDigit()
                }
                .multilineTextAlignment(.leading)
                .padding(.vertical, 9).frame(minHeight: 42)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func start() {
        opening = true
        Task {
            // It cannot be read, or has changed since: the whole one.
            if let session = await model.shortened(short) { model.open(.training(session, entryId: short.entryId), from: card.ref) } else { whole() }
            opening = false
        }
    }

    private func whole() { model.begin(short.sessionId, entryId: short.entryId, key: card.ref) }
}
