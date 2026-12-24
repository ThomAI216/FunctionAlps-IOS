import SwiftUI
import UIKit

/// What is open in the conversation: one large card over it, on the ground of its kind. The conversation stays behind, where it was. The last one opened is in
/// front; the others wait under it as they were left.
struct OrbiInsideStack: View {
    let model: OrbiModel
    /// He listens: what plays goes down.
    let lowered: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            ForEach(model.inside) { opened in
                let front = opened.id == model.inside.last?.id
                OrbiInsideCard(model: model, opened: opened, lowered: lowered, front: front)
                    .opacity(front ? 1 : 0)
                    .allowsHitTesting(front)
                    .accessibilityHidden(!front)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.9, anchor: .bottom).combined(with: .opacity))
            }
        }
        // It is watched or followed, not touched.
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }
}

private struct OrbiInsideCard: View {
    let model: OrbiModel
    let opened: OrbiOpened
    let lowered: Bool
    let front: Bool

    /// Room at the end of what scrolls, so that nothing stays under him.
    static let clear: CGFloat = 112

    var body: some View {
        switch opened.resource {
        case .training(let session, let entryId):
            // Its own controls stand at the foot: the card ends over him.
            card { OrbiTrainingPage(model: model, opened: opened, session: session, entryId: entryId, lowered: lowered, front: front) }
                .background { shaped(OrbiToneGround(tone: .move)) }
                .padding(.bottom, 98)
        case .read(let slug, let title):
            card { OrbiReadPage(model: model, slug: slug, title: title) }
                .background { shaped(HomeTheme.day.sheetTop) }
                .offGround()
        default:
            card { scrolls(page) }
                .foregroundStyle(Color.white)
                .background { shaped(OrbiToneGround(tone: tone)) }
                .stands(on: .food)
        }
    }

    @ViewBuilder
    private var page: some View {
        switch opened.resource {
        case .breath(let minutes, let card): OrbiPractice(model: model, opened: opened, card: card, minutes: minutes, breath: true, lowered: lowered, front: front)
        case .action(let card): OrbiPractice(model: model, opened: opened, card: card, minutes: card.durationMin, breath: card.cardKind == ActionCardKind.breath.rawValue, lowered: lowered, front: front)
        case .media(let media): media_(media)
        case .exercise(let exercise): OrbiExercisePage(exercise: exercise, lowered: lowered, front: front)
        case .cook(let cook, let recipe): OrbiCookPage(model: model, cook: cook, recipe: recipe)
        case .read, .training: EmptyView()
        }
    }

    private func media_(_ media: OrbiMedia) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            OrbiPageTitle(line: media.minutes.flatMap { PlanLogic.minutesLabel($0) }, title: media.title)
            OrbiMediaView(media: media, starts: opened.starts, lowered: lowered, front: front) { model.played(opened.id) }
        }
    }

    private var tone: OrbiTone {
        switch opened.resource {
        case .breath: .quiet
        case .media(let media): media.rest ? .sleep : .quiet
        case .action(let card): OrbiPractice.tone(card)
        case .exercise: .mobility
        case .cook: .kitchen
        case .read: .answer
        case .training: .move
        }
    }

    // MARK: The card

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 34, style: .continuous) }

    private func shaped(_ ground: some View) -> some View { ground.clipShape(shape) }

    private func card(@ViewBuilder _ content: () -> some View) -> some View {
        content()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .clipShape(shape)
            .modifier(DeepCardRim(radius: 34))
            .shadow(color: .black.opacity(0.28), radius: 24, y: 12)
    }

    private func scrolls(_ content: some View) -> some View {
        ScrollView(showsIndicators: false) {
            content
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 22).padding(.top, 26).padding(.bottom, Self.clear)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

/// The large serif title of something open, with one quiet line over it.
struct OrbiPageTitle: View {
    var line: String?
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let line, !line.isEmpty { Text(line).font(FATypography.sans(15, relativeTo: .callout)) }
            Text(title).font(FATypography.display(36, relativeTo: .largeTitle)).accessibilityAddTraits(.isHeader)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Beside him in the lower right corner, while something is open: what he hears, that he thinks, or what he answered. A tap on his answer goes to it.
struct OrbiAside: View {
    enum Line: Equatable {
        case hears(String), thinks, said(String), trouble(String)
    }

    let line: Line
    let onOpen: () -> Void
    let onAgain: () -> Void
    @Environment(\.orbiPaint) private var paint

    var body: some View {
        Group {
            switch line {
            case .hears(let words): text(words.isEmpty ? String(localized: "orbi.bar.listening", defaultValue: "I'm listening") : "…" + words.suffix(90)).accessibilityAddTraits(.updatesFrequently)
            case .thinks: text(String(localized: "orbi.working", defaultValue: "One moment…"))
            case .said(let words):
                Button(action: onOpen) { text(words) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "coach.a11y.orbi", defaultValue: "Orbi: \(words)"))
                    .accessibilityHint(String(localized: "orbi.inside.back", defaultValue: "Back to the conversation"))
            case .trouble(let words):
                Button(action: onAgain) { text(words) }.buttonStyle(.plain).accessibilityHint(String(localized: "action.retry", defaultValue: "Try again"))
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private func text(_ words: String) -> some View {
        Text(words).font(FATypography.display(18, relativeTo: .headline)).foregroundStyle(paint.ink)
            .lineLimit(3).multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 18).padding(.vertical, 13)
            .frame(minHeight: 56)
            .modifier(CheckinPane(paint: paint, radius: 26, firm: true))
            .contentShape(Rectangle())
    }
}
