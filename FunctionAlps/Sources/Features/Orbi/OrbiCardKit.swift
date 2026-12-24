import SwiftUI

// What Orbi's cards are made of: the deep ground of their kind, white words, one fine drawing, and at the foot how it stands. The page itself is Home's
// living ground, light by day: every piece takes its ink from the ground it stands on (`groundInk`), a card's or the page's.

private struct OrbiPaintKey: EnvironmentKey {
    static var defaultValue: CheckinPaint { CheckinPaint.now() }
}

private struct OrbiAloneKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// The only thing he proposes: its card is as large as it can be.
    var orbiAlone: Bool {
        get { self[OrbiAloneKey.self] }
        set { self[OrbiAloneKey.self] = newValue }
    }

    /// Home's look at the hour Orbi was opened, kept until he closes.
    var orbiPaint: CheckinPaint {
        get { self[OrbiPaintKey.self] }
        set { self[OrbiPaintKey.self] = newValue }
    }
}

/// The ground of a kind, with its two lights breathing slowly.
struct OrbiToneGround: View {
    let tone: OrbiTone

    var body: some View {
        let ground = tone.ground
        LinearGradient(stops: [
            .init(color: Color(ground.from), location: 0), .init(color: Color(ground.through), location: 0.58), .init(color: Color(ground.to), location: 1),
        ], startPoint: UnitPoint(x: 0.24, y: 0), endPoint: UnitPoint(x: 0.76, y: 1))
            .overlay {
                GeometryReader { geo in
                    light(ground.light, ground.lightShare, size: geo.size).position(x: geo.size.width * 0.88, y: geo.size.height * 0.08)
                    light(ground.under, ground.underShare, size: geo.size).position(x: geo.size.width * 0.08, y: geo.size.height * 0.96)
                }
            }
            .clipped()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func light(_ color: SignalRGB, _ share: Double, size: CGSize) -> some View {
        EllipticalGradient(colors: [Color(color).opacity(share), Color(color).opacity(0)], center: .center)
            .frame(width: size.width, height: size.height * 0.94)
    }
}

/// A card on its deep ground.
struct OrbiDeepCard<Content: View>: View {
    let tone: OrbiTone
    var padding: CGFloat = 20
    @ViewBuilder let content: Content

    var body: some View {
        content
            .foregroundStyle(Color.white)
            .padding(.horizontal, padding).padding(.top, 18).padding(.bottom, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { OrbiToneGround(tone: tone) }
            .modifier(DeepCardRim(radius: 30))
            // Inside a card the ink is white at every hour.
            .stands(on: .food)
    }
}

struct OrbiRule: View {
    @Environment(\.groundInk) private var ground
    var body: some View { Rectangle().fill(ground.ink.opacity(0.2)).frame(height: 1).accessibilityHidden(true) }
}

/// A quiet action in words.
struct OrbiLink: View {
    let title: String
    /// Across the whole card, as under a main button.
    var wide = false
    let action: () -> Void
    @Environment(\.groundInk) private var ground

    var body: some View {
        Button(action: action) {
            Text(title).font(FATypography.sans(15, .semibold, relativeTo: .callout)).foregroundStyle(ground.ink)
                .multilineTextAlignment(.center)
                .frame(maxWidth: wide ? .infinity : nil, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A choice pill, on a card or on the page: filled when chosen.
struct OrbiPill: View {
    let title: String
    let on: Bool
    /// An answer to his question.
    var large = false
    let action: () -> Void
    @Environment(\.groundInk) private var ground

    private var ink: Color { on ? (ground.onDark ? HomeTheme.day.ink : Color.white) : ground.ink }
    private var fill: Color { on ? (ground.onDark ? Color.white : HomeTheme.day.button) : Color.white.opacity(ground.onDark ? 0.1 : 0.5) }

    var body: some View {
        Button(action: action) {
            Text(title).font(FATypography.sans(large ? 17 : 15, on ? .semibold : .regular, relativeTo: .callout))
                .foregroundStyle(ink)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, large ? 20 : 16).padding(.vertical, 8)
                .frame(minHeight: large ? 54 : 44)
                .background(fill, in: Capsule())
                .overlay { Capsule().strokeBorder(ground.ink.opacity(on ? 0 : 0.3), lineWidth: 1) }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The drawing of a card.
enum OrbiFigure: Hashable, Sendable {
    case art(FineArtKind)
    case sketch(OrbiSketch)
}

struct OrbiFigureView: View {
    let figure: OrbiFigure
    var tint: Color = .white

    var body: some View {
        switch figure {
        case .art(let kind): FineArt(kind, tint: tint)
        case .sketch(let sketch): OrbiDrawing(sketch: sketch, tint: tint)
        }
    }
}

// MARK: How a card stands

/// Working, done with its way back, waiting for a yes, left, failed.
struct OrbiCardFoot: View {
    let model: OrbiModel
    let card: OrbiCard
    /// "Noted" with its tick beside Undo, on the cards with room for it.
    var says = false
    @Environment(\.groundInk) private var ground

    var body: some View {
        switch card.state {
        case .working:
            HStack(spacing: 10) {
                ProgressView().tint(ground.ink)
                Text(String(localized: "orbi.working", defaultValue: "One moment…")).font(FATypography.sans(14.5, relativeTo: .footnote))
            }
            .frame(minHeight: 44)
        case .live:
            HStack(spacing: 8) {
                Image(systemName: "pencil.line").font(.system(size: 14)).accessibilityHidden(true)
                Text(String(localized: "orbi.live.soon", defaultValue: "I'll note it when you've finished")).font(FATypography.sans(14.5, relativeTo: .footnote))
                Spacer(minLength: 0)
                OrbiLink(title: String(localized: "orbi.live.drop", defaultValue: "Not this")) { model.dropLive(card.ref) }
            }
        case .done:
            if card.canUndo { done }
        case .asks:
            VStack(spacing: 0) {
                FuelButton(title: OrbiCardWords.yes(card)) { model.yes(card.ref) }
                OrbiLink(title: String(localized: "life.different.leave", defaultValue: "Leave it"), wide: true) { model.leaveIt(card.ref) }
                OrbiOfferError(model: model, key: card.ref)
            }
        case .declined:
            line(String(localized: "orbi.declined", defaultValue: "Left as it was."))
        case .undone:
            line(String(localized: "orbi.undone", defaultValue: "Taken back."))
        case .failed(let message):
            VStack(alignment: .leading, spacing: 0) {
                line(message)
                OrbiLink(title: String(localized: "action.retry", defaultValue: "Try again")) { model.retry(card.ref) }
            }
        }
    }

    private var done: some View {
        HStack(spacing: 8) {
            if says {
                Image(systemName: "checkmark").font(.system(size: 14, weight: .semibold)).accessibilityHidden(true)
                Text(String(localized: "orbi.noted", defaultValue: "Noted")).font(FATypography.sans(15, relativeTo: .callout))
                Spacer(minLength: 0)
            }
            OrbiLink(title: String(localized: "story.undo", defaultValue: "Undo")) { model.undo(card.ref) }
        }
    }

    private func line(_ words: String) -> some View {
        Text(words).font(FATypography.sans(15, relativeTo: .callout)).fixedSize(horizontal: false, vertical: true).frame(minHeight: 32)
    }
}

extension OrbiCard {
    /// The `scope` of a check-in the member fills in on the sliders.
    static let byHand = "hand"

    /// Nothing takes a payment, a message or an answer back.
    var canUndo: Bool {
        switch result {
        case .meal, .drinks, .entry, .plan, .pantry, .days, .shopList, .household, .written, .workoutLog: true
        case .shopped(let shop): !shop.lines.isEmpty || shop.step == .bought
        // Moved by hand: the sliders are the way back.
        case .checkin: act.scope != OrbiCard.byHand
        case .groceries(let added, _): !added.isEmpty
        case .ticked(let names, _): !names.isEmpty
        case .recalled(let recall): recall != .forgetAll
        case .nothing: act.type == .note
        default: false
        }
    }
}

/// Why something under a card did not work.
struct OrbiOfferError: View {
    let model: OrbiModel
    let key: String

    var body: some View {
        if let message = model.offerErrors[key] {
            Text(message).font(FATypography.sans(14.5, relativeTo: .footnote)).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 6)
        }
    }
}

/// Added with a tap; then said, with the way back.
struct OrbiOffer: View {
    let model: OrbiModel
    let key: String
    let title: String
    let done: String
    var symbol: String?
    let add: () -> Void
    let undo: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if model.added.contains(key) {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark").font(.system(size: 14, weight: .semibold)).accessibilityHidden(true)
                    Text(done).font(FATypography.sans(15, relativeTo: .callout)).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    OrbiLink(title: String(localized: "story.undo", defaultValue: "Undo"), action: undo)
                }
                .frame(minHeight: 48)
            } else {
                button
            }
            OrbiOfferError(model: model, key: key)
        }
    }

    private var busy: Bool { model.busy.contains(key) }
    @Environment(\.groundInk) private var ground

    private var button: some View {
        Button(action: add) {
            HStack(spacing: 8) {
                if busy { ProgressView().tint(ground.ink) } else if let symbol { Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).accessibilityHidden(true) }
                Text(title).font(FATypography.sans(16, .semibold, relativeTo: .body)).multilineTextAlignment(.center)
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 48)
            .foregroundStyle(ground.ink)
            .background(Color.white.opacity(ground.onDark ? 0.12 : 0.5), in: Capsule())
            .overlay { Capsule().strokeBorder(ground.ink.opacity(0.4), lineWidth: 1) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(busy)
    }
}

// MARK: Several things at once

/// The card of one thing: what it is, when, its drawing, and the way back. `tools` unfold under it to change it by touch.
struct OrbiSlimCard<Tools: View>: View {
    let model: OrbiModel
    let card: OrbiCard
    let title: String
    var detail: String?
    let tone: OrbiTone
    let figure: OrbiFigure
    /// A tap opens more.
    var open: (() -> Void)?
    @ViewBuilder let tools: Tools
    @State private var works = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// They stay open while a change is on its way.
    private var hasTools: Bool { Tools.self != EmptyView.self && (card.state == .done || card.state == .live || (works && card.state == .working)) }

    private func toggle() { withAnimation(reduceMotion ? nil : .spring(duration: 0.4)) { works.toggle() } }

    private var tap: (() -> Void)? {
        if let open { return open }
        return hasTools ? { toggle() } : nil
    }

    /// Buttons and long words need the whole width.
    private var bare: Bool { typeSize.isAccessibilitySize || card.state == .asks }

    var body: some View {
        OrbiDeepCard(tone: tone) {
            VStack(alignment: .leading, spacing: 0) {
                front
                if works, hasTools { tools.padding(.top, 10).transition(.opacity) }
            }
        }
    }

    private var front: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(FATypography.display(30, relativeTo: .title)).padding(.trailing, bare ? 0 : 128)
            if let detail, !detail.isEmpty {
                Text(detail).font(FATypography.sans(17, relativeTo: .body)).padding(.trailing, bare ? 0 : 128)
            }
            OrbiUsual(card: card)
            HStack(spacing: 22) {
                OrbiCardFoot(model: model, card: card)
                if hasTools {
                    OrbiLink(title: works ? String(localized: "action.done", defaultValue: "Done") : String(localized: "orbi.letter.edit", defaultValue: "Change it"), action: toggle)
                }
            }
            .padding(.top, 8)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, minHeight: 132, alignment: .topLeading)
        .overlay(alignment: .topTrailing) {
            if !bare { OrbiFigureView(figure: figure).frame(width: 124, height: 100).padding(.top, 6) }
        }
        .contentShape(Rectangle())
        .onTapGesture { tap?() }
        .modifier(OrbiVoice(model: model, card: card, label: [title, detail].compactMap { $0 }.joined(separator: ", "), open: tap))
    }
}

extension OrbiSlimCard where Tools == EmptyView {
    init(model: OrbiModel, card: OrbiCard, title: String, detail: String? = nil, tone: OrbiTone, figure: OrbiFigure, open: (() -> Void)? = nil) {
        self.init(model: model, card: card, title: title, detail: detail, tone: tone, figure: figure, open: open) { EmptyView() }
    }
}

/// One element for the whole card, with what it can do as actions.
struct OrbiVoice: ViewModifier {
    let model: OrbiModel
    let card: OrbiCard
    let label: String
    var open: (() -> Void)?

    private var state: String {
        switch card.state {
        case .working: String(localized: "orbi.working", defaultValue: "One moment…")
        case .done: card.canUndo ? String(localized: "orbi.noted", defaultValue: "Noted") : ""
        case .asks: ""
        case .live: String(localized: "orbi.live.soon", defaultValue: "I'll note it when you've finished")
        case .declined: String(localized: "orbi.declined", defaultValue: "Left as it was.")
        case .undone: String(localized: "orbi.undone", defaultValue: "Taken back.")
        case .failed(let message): message
        }
    }

    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityValue(state)
            .accessibilityAddTraits(open == nil ? [] : .isButton)
            .accessibilityAction { open?() }
            .accessibilityActions { actions }
    }

    @ViewBuilder
    private var actions: some View {
        switch card.state {
        case .done: if card.canUndo { Button(String(localized: "story.undo", defaultValue: "Undo")) { model.undo(card.ref) } }
        case .failed: Button(String(localized: "action.retry", defaultValue: "Try again")) { model.retry(card.ref) }
        case .asks:
            Button(OrbiCardWords.yes(card)) { model.yes(card.ref) }
            Button(String(localized: "life.different.leave", defaultValue: "Leave it")) { model.leaveIt(card.ref) }
        case .live: Button(String(localized: "orbi.live.drop", defaultValue: "Not this")) { model.dropLive(card.ref) }
        case .working, .declined, .undone: EmptyView()
        }
    }
}
