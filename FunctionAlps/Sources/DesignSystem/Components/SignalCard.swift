import SwiftUI

/// One signal as a coloured card with its instrument. All words come from the caller.
/// `score == nil` means no answer yet: a grey card that breathes and asks `question` in place of a number; its colour comes with the answer.
struct SignalCard: View {
    let kind: SignalKind
    let title: String
    let score: Double?
    let value: String
    let unit: String
    let word: String
    /// What the card asks while it waits.
    var question = ""
    var hours: Double? = nil
    var dark = false

    private var waiting: Bool { score == nil }
    private var drawn: Double {
        guard let score else { return 7 }
        return kind == .sleep ? SignalPalette.nightScore(score, hours: hours) : score
    }
    private var shown: String { score == nil ? "–" : value }
    private var height: CGFloat { kind == .focus || kind == .stress ? 176 : 168 }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)
        ZStack(alignment: .topLeading) {
            if waiting {
                SignalWaitingGround(kind: kind, dark: dark).transition(.opacity)
            } else {
                SignalField(kind: kind, score: drawn, dark: dark).transition(.opacity)
                if kind != .energy { SignalPulse(kind: kind, score: drawn) }
            }
            content
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipShape(shape)
        .contentShape(shape)
        .overlay { edge(shape) }
        .foregroundStyle(waiting ? (dark ? Color(hex: 0xDCE3DD) : Color(hex: 0x2A3B34)) : Color.white)
        .animation(.easeOut(duration: 0.7), value: waiting)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
    }

    private var spoken: String {
        if waiting { return "\(title), \(question)" }
        let amount: String = unit.isEmpty ? shown : "\(shown) \(unit)"
        return "\(title), \(amount), \(word)"
    }

    private var content: some View {
        ZStack(alignment: .topLeading) {
            line(title, size: 16, height: 20)
                .padding(.leading, 20)
                .padding(.trailing, 20)
                .padding(.top, 17)
            switch kind {
            case .focus: focus
            case .digestion: digestion
            case .stress: stress
            case .energy: standard(instrumentTop: 61)
            case .sleep: standard(instrumentTop: 46)
            case .mood, .motivation: standard(instrumentTop: 48)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var instrument: some View {
        SignalInstrument(kind: kind, score: drawn, hours: hours, waiting: waiting, dark: dark)
    }

    /// Number inside the ring on the right, the word large at bottom left.
    private var focus: some View {
        ZStack(alignment: .topLeading) {
            ZStack {
                instrument
                if !waiting { number(shown, size: 42, height: 42).frame(maxWidth: 84) }
            }
            .padding(.top, 22)
            .padding(.trailing, 14)
            .frame(maxWidth: .infinity, alignment: .topTrailing)

            Group {
                if waiting { ask(size: 24).frame(maxWidth: 170, alignment: .leading) } else { number(word, size: 42, height: 44) }
            }
                .padding(.leading, 19)
                .padding(.trailing, 19)
                .padding(.bottom, 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
    }

    /// Number and word inside the dial.
    private var digestion: some View {
        ZStack {
            instrument
            VStack(spacing: 0) {
                number(shown, size: 38, height: 38)
                line(waiting ? question : word, size: 14, height: 17)
            }
            .frame(maxWidth: 84)
        }
        .padding(.top, 41)
        .frame(maxWidth: .infinity, alignment: .top)
    }

    /// Number and word under the half dial, its two ends named.
    private var stress: some View {
        ZStack(alignment: .top) {
            instrument.padding(.top, 24)
            if waiting {
                ask(size: 19, alignment: .center).frame(width: 130, height: 54).padding(.top, 84)
            } else {
                VStack(spacing: 0) {
                    number(shown, size: 46, height: 46)
                    line(word, size: 16, height: 20)
                }
                .frame(width: 112)
                .padding(.top, 78)
            }
            HStack(spacing: 142) {
                line(SignalText.calm, size: 13, height: 16).frame(width: 60)
                line(SignalText.tense, size: 13, height: 16).frame(width: 60)
            }
            .padding(.top, 147)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func standard(instrumentTop: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            instrument
                .padding(.leading, 20)
                .padding(.top, instrumentTop)

            if waiting {
                ask(size: 19)
                    .padding(.horizontal, 19)
                    .padding(.bottom, 19)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            } else {
            HStack(alignment: .bottom, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    number(shown, size: 42, height: 44)
                    line(unit, size: 17, height: 44)
                }
                .layoutPriority(1)
                Spacer(minLength: 0)
                line(word, size: 16, height: 20)
                    .padding(.bottom, 6)
            }
            .padding(.leading, 19)
            .padding(.trailing, 20)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
        }
    }

    private func ask(size: CGFloat, alignment: TextAlignment = .leading) -> some View {
        Text(verbatim: question)
            .font(FATypography.sans(size, .regular, relativeTo: .title3))
            .tracking(-0.4)
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .multilineTextAlignment(alignment)
    }

    private func number(_ text: String, size: CGFloat, height: CGFloat) -> some View {
        Text(verbatim: text)
            .font(FATypography.sans(size, .regular, relativeTo: .largeTitle))
            .monospacedDigit()
            .tracking(-1.5)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .fixedSize(horizontal: false, vertical: true)
            .frame(height: height)
    }

    private func line(_ text: String, size: CGFloat, height: CGFloat) -> some View {
        Text(verbatim: text)
            .font(FATypography.sans(size, .regular, relativeTo: .body))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .fixedSize(horizontal: false, vertical: true)
            .frame(height: height)
    }

    /// The soft inner white edge.
    private func edge(_ shape: RoundedRectangle) -> some View {
        let top = LinearGradient(
            colors: [Color.white.opacity(0.35), Color.white.opacity(0)],
            startPoint: .top,
            endPoint: UnitPoint(x: 0.5, y: 0.25)
        )
        return ZStack {
            shape.stroke(Color.white.opacity(0.28), lineWidth: 22)
                .blur(radius: 11)
                .clipShape(shape)
            shape.strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
            shape.strokeBorder(top, lineWidth: 1)
        }
        .allowsHitTesting(false)
    }
}

/// A coloured rim that breathes, in step with the ground (`SignalBreath`).
private struct SignalPulse: View {
    let kind: SignalKind
    let score: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = false
    @State private var keeper = SignalBreathKeeper()

    var body: some View {
        let paused: Bool = reduceMotion || !visible || scenePhase != .active
        let color = Color(SignalPalette.line(kind, score: min(10, score + 1), light: true).to)
        TimelineView(.animation(minimumInterval: 1.0 / 15.0, paused: paused)) { timeline in
            let breath = keeper.now(kind, score: score, at: SignalClock.time(timeline.date))
            rim(color)
                .opacity(reduceMotion ? 0 : 0.2 * (1 + breath.swing()))
        }
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func rim(_ color: Color) -> some View {
        Canvas { context, size in
            let rx: CGFloat = size.width * 0.744
            let ry: CGFloat = size.height * 0.744
            guard rx > 0, ry > 0 else { return }
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.scaleBy(x: rx, y: ry)
            let area = CGRect(
                x: -size.width / 2 / rx,
                y: -size.height / 2 / ry,
                width: size.width / rx,
                height: size.height / ry
            )
            let stops: [Gradient.Stop] = [
                Gradient.Stop(color: color.opacity(0), location: 0.58),
                Gradient.Stop(color: color, location: 1),
            ]
            context.fill(Path(area), with: .radialGradient(Gradient(stops: stops), center: .zero, startRadius: 0, endRadius: 1))
        }
    }
}

private func previewCard(_ kind: SignalKind, score: Double) -> SignalCard {
    var value: String = "\(Int(score))"
    var unit: String = "/10"
    var hours: Double? = nil
    switch kind {
    case .focus: unit = ""
    case .sleep:
        unit = "h"
        hours = 3 + score / 2
    case .digestion:
        value = "\(Int(score * 10))"
        unit = ""
    case .stress:
        value = "\(kind.shown(Int(score)))"
        unit = ""
    case .energy, .mood, .motivation: break
    }
    let word: String = score < 4 ? "Low" : score < 7 ? "Okay" : "Good"
    return SignalCard(kind: kind, title: kind.rawValue.capitalized, score: score, value: value, unit: unit, word: word, hours: hours)
}

#Preview {
    let scores: [Double] = [2.5, 5, 9]
    return ScrollView {
        VStack(spacing: 12) {
            ForEach(scores, id: \.self) { (score: Double) in
                ForEach(SignalKind.allCases) { (kind: SignalKind) in
                    previewCard(kind, score: score)
                }
            }
        }
        .padding(16)
    }
}
