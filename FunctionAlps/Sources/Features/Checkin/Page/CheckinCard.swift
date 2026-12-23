import SwiftUI

/// The ground every check-in card stands on: its signal's living colour once answered; until then breathing grey, or the page's glass.
struct CheckinCardShell<Content: View>: View {
    let kind: SignalKind
    /// Nil while the card waits.
    let score: Double?
    let heard: Bool
    let dark: Bool
    /// In the check-in: Home's ground shows through a card that waits.
    var paint: CheckinPaint? = nil
    @ViewBuilder let content: Content

    private var scrim: Color {
        switch kind {
        case .sleep: Color(.sRGB, red: 16 / 255, green: 14 / 255, blue: 40 / 255, opacity: 0.10)
        case .energy: Color(.sRGB, red: 80 / 255, green: 34 / 255, blue: 0, opacity: 0.40)
        case .focus: Color(.sRGB, red: 16 / 255, green: 14 / 255, blue: 40 / 255, opacity: 0.14)
        case .mood: Color.black.opacity(0.12)
        case .digestion: Color.black.opacity(0.20)
        case .stress: Color(.sRGB, red: 10 / 255, green: 20 / 255, blue: 40 / 255, opacity: 0.16)
        case .motivation: Color.black.opacity(0.16)
        }
    }

    private var rim: Color {
        if score == nil, let paint { return paint.page.glassRim }
        return Color.white.opacity(0.16)
    }
    private var heardRim: Color { paint?.theme.green ?? Color(hex: 0x3B774D) }

    @ViewBuilder
    private var waitingGround: some View {
        if let paint {
            SignalWaitingGround(kind: kind, dark: dark, pane: paint.page.glass, strength: CheckinTone.hint(dark: dark))
                .background { paint.foot.opacity(CheckinTone.under(dark: dark)) }
        } else {
            SignalWaitingGround(kind: kind, dark: dark)
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)
        content
            .padding(.top, 18).padding(.horizontal, 20).padding(.bottom, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(CheckinCardInk(kind: kind, waiting: score == nil, dark: dark, paint: paint).main)
            .background {
                ZStack {
                    if let score {
                        SignalField(kind: kind, score: score, dark: dark).overlay { scrim }.transition(.opacity)
                    } else {
                        waitingGround.transition(.opacity)
                    }
                }
                .animation(.easeOut(duration: 0.7), value: score == nil)
            }
            .clipShape(shape)
            .overlay { shape.strokeBorder(rim, lineWidth: 1).allowsHitTesting(false) }
            .overlay {
                if heard { shape.inset(by: -4).stroke(heardRim, lineWidth: 2).allowsHitTesting(false) }
            }
            .animation(.easeInOut(duration: 0.3), value: heard)
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
}

/// One signal of the check-in: closed first (name, word, number, instrument, slider), its questions one tap deeper.
struct CheckinCard: View {
    let model: CheckinPageModel
    let kind: SignalKind
    let dark: Bool
    @Binding var open: Bool
    /// While the member talks: the answer and what they said about it, without the questions.
    var brief = false
    /// Several cards on one screen: the name, the number and the slider, without the drawing.
    var slim = false
    /// The check-in's own ground; nil on Orbi's page.
    var paint: CheckinPaint? = nil

    private var step: Int? { model.step(kind) }
    private var ink: CheckinCardInk { CheckinCardInk(kind: kind, waiting: step == nil, dark: dark, paint: paint) }
    private var isHeard: Bool { model.heard.contains(kind) }
    private var word: String { step.map { SignalText.word(kind, $0) } ?? (kind == .motivation ? SignalText.question(.motivation) : String(localized: "checkin.card.slide", defaultValue: "Slide")) }
    /// The number the member reads (stress counts tension).
    private var shown: Int? { step.map(kind.shown) }
    private var hasRing: Bool { kind == .focus || kind == .digestion }
    private var wordIsLarge: Bool { hasRing || kind == .stress }

    var body: some View {
        CheckinCardShell(kind: kind, score: step.map(Double.init), heard: isHeard, dark: dark, paint: paint) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    CheckinCardName(kind: kind, heard: isHeard)
                    Spacer(minLength: 0)
                    if slim || !wordIsLarge { Text(word).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(ink.soft) }
                    if slim { number(size: 30) }
                }
                if slim { EmptyView() } else if kind == .stress { gaugeRow } else if hasRing { ringRow } else { numberRow }
                CheckinSlider(label: SignalText.title(kind), value: shown, spoken: shown.map { "\($0), \(word)" } ?? "", ink: ink, shines: kind == .energy) { model.set(kind, kind.shown($0)) }
                if brief {
                    if let said = model.sheet.said(kind) { Text(said).font(FATypography.sans(14, relativeTo: .callout)).foregroundStyle(ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 4) }
                } else {
                    CheckinDayLine(kind: kind, trail: model.trail(kind), again: model.canMoveAgain(kind), ink: ink)
                    CheckinMore(model: model, kind: kind, ink: ink, open: $open)
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var numberRow: some View {
        HStack(alignment: .bottom, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                number(size: 42)
                if step != nil { Text(verbatim: "/10").font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(ink.soft) }
            }
            Spacer(minLength: 0)
            if kind != .energy { instrument.frame(width: 190, height: 60) }
        }
        .frame(minHeight: 64, alignment: .bottom)
        .padding(.top, 4)
    }

    /// Focus and digestion: the number inside the living ring, the word large beside it.
    private var ringRow: some View {
        HStack(alignment: .bottom, spacing: 8) {
            Text(word).font(FATypography.sans(step == nil ? 24 : 42, relativeTo: .largeTitle)).tracking(-1)
                .lineLimit(1).minimumScaleFactor(0.5)
                .padding(.bottom, 6)
            Spacer(minLength: 0)
            ZStack { instrument; number(size: 38).frame(maxWidth: 78) }
                .frame(width: 132, height: 132)
                .padding(.top, -26).padding(.trailing, -6)
        }
        .frame(height: 106)
    }

    /// Stress: the number inside the half dial, the word large beside it.
    private var gaugeRow: some View {
        HStack(alignment: .bottom, spacing: 0) {
            Text(word).font(FATypography.sans(step == nil ? 24 : 42, relativeTo: .largeTitle)).tracking(-1)
                .lineLimit(1).minimumScaleFactor(0.5)
                .padding(.bottom, 10)
            Spacer(minLength: 0)
            instrument.frame(width: 216, height: 106)
                .overlay(alignment: .bottom) { number(size: 42).frame(maxWidth: 80).padding(.bottom, 10) }
                .padding(.trailing, -8)
        }
        .frame(height: 112)
    }

    private var instrument: some View {
        SignalInstrument(kind: kind, score: Double(step ?? 7), wide: !hasRing, waiting: step == nil, dark: dark)
    }

    private func number(size: CGFloat) -> some View {
        Text(verbatim: shown.map(String.init) ?? "–")
            .font(FATypography.sans(size, relativeTo: .largeTitle)).monospacedDigit().tracking(-1.5)
            .lineLimit(1).minimumScaleFactor(0.5)
            .accessibilityHidden(true)
    }
}

/// How the signal moved today ("09:12 7 → 14:30 5"), or that an earlier answer can still move.
struct CheckinDayLine: View {
    let kind: SignalKind
    let trail: [DayEntry]
    let again: Bool
    let ink: CheckinCardInk

    var body: some View {
        if trail.count > 1 {
            let shown = Array(trail.suffix(4))
            line(shown.map { "\(time($0))  \(kind.shown($0.step))" }.joined(separator: "  →  "))
                .accessibilityLabel(String(localized: "checkin.day.a11y", defaultValue: "Today so far") + ": "
                    + shown.map { "\(time($0)), \(kind.shown($0.step)), \(SignalText.word(kind, $0.step))" }.joined(separator: "; "))
        } else if again {
            let hint = String(localized: "checkin.day.again", defaultValue: "Changed since? Slide again")
            line(trail.last.map { "\(time($0))  ·  \(hint)" } ?? hint)
        }
    }

    private func time(_ entry: DayEntry) -> String { entry.at.formatted(date: .omitted, time: .shortened) }

    private func line(_ text: String) -> some View {
        Text(text).font(FATypography.sans(13, relativeTo: .footnote)).monospacedDigit().foregroundStyle(ink.soft)
            .lineLimit(2).minimumScaleFactor(0.8)
            .padding(.bottom, 6)
    }
}

struct CheckinCardName: View {
    let kind: SignalKind
    let heard: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(SignalText.title(kind)).font(FATypography.sans(16, relativeTo: .headline)).accessibilityAddTraits(.isHeader)
            if heard {
                Text(String(localized: "checkin.card.heard", defaultValue: "Heard you")).font(FATypography.sans(13, .semibold, relativeTo: .footnote))
            }
        }
    }
}

/// "Tell us more", with what it would ask or what was picked; opened, the questions themselves.
struct CheckinMore: View {
    let model: CheckinPageModel
    let kind: SignalKind
    let ink: CheckinCardInk
    @Binding var open: Bool

    var body: some View {
        let items = model.sheet.items(kind)
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                if open {
                    VStack(alignment: .leading, spacing: 18) {
                        ForEach(items) { CheckinItemView(model: model, item: $0, ink: ink) }
                    }
                    .padding(.top, 10).padding(.bottom, 6)
                    .transition(.opacity)
                }
                Button { withAnimation(.easeInOut(duration: 0.28)) { open.toggle() } } label: {
                    HStack(spacing: 8) {
                        Text(open ? String(localized: "checkin.card.enough", defaultValue: "That's enough") : String(localized: "checkin.card.more", defaultValue: "Tell us more"))
                            .font(FATypography.sans(14, .semibold, relativeTo: .callout))
                        if !open {
                            Text(model.sheet.teaser(kind)).font(FATypography.sans(14, relativeTo: .callout)).foregroundStyle(ink.soft).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).rotationEffect(.degrees(open ? 180 : 0)).accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 10)
        } else {
            Color.clear.frame(height: 6)
        }
    }
}
