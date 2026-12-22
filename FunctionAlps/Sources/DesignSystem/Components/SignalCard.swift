import SwiftUI

/// One signal as a coloured card with its instrument. All words come from the caller.
/// `score == nil` means no answer yet: the okay palette, muted, with a still instrument.
struct SignalCard: View {
    let kind: SignalKind
    let title: String
    let score: Double?
    let value: String
    let unit: String
    let word: String
    var hours: Double? = nil
    var dark = false

    private var drawn: Double { score ?? 5 }
    private var shown: String { score == nil ? "–" : value }
    private var height: CGFloat { kind == .focus ? 176 : 168 }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)
        ZStack(alignment: .topLeading) {
            SignalField(kind: kind, score: drawn, dark: dark)
            if kind != .energy, score != nil {
                SignalPulse(kind: kind, score: drawn)
            }
            content
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipShape(shape)
        .overlay { edge(shape) }
        .saturation(score == nil ? 0.55 : 1)
        .foregroundStyle(Color.white)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
    }

    private var spoken: String {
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
            case .energy: standard(instrumentTop: 61)
            case .sleep: standard(instrumentTop: 46)
            case .mood: standard(instrumentTop: 48)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var instrument: some View {
        SignalInstrument(kind: kind, score: drawn, hours: score == nil ? nil : hours, still: score == nil)
    }

    /// Number inside the ring on the right, the word large at bottom left.
    private var focus: some View {
        ZStack(alignment: .topLeading) {
            ZStack {
                instrument
                number(shown, size: 42, height: 42)
                    .frame(maxWidth: 84)
            }
            .padding(.top, 22)
            .padding(.trailing, 14)
            .frame(maxWidth: .infinity, alignment: .topTrailing)

            number(word, size: 42, height: 44)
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
                line(word, size: 14, height: 17)
            }
            .frame(maxWidth: 84)
        }
        .padding(.top, 41)
        .frame(maxWidth: .infinity, alignment: .top)
    }

    private func standard(instrumentTop: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            instrument
                .padding(.leading, 20)
                .padding(.top, instrumentTop)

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

/// A coloured rim that breathes, faster the higher the score.
private struct SignalPulse: View {
    let kind: SignalKind
    let score: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = false
    @State private var start = Date()

    var body: some View {
        let paused: Bool = reduceMotion || !visible || scenePhase != .active
        let period: Double = 4.6 - score * 0.3
        let color = Color(SignalPalette.line(kind, score: min(10, score + 1), light: true).to)
        TimelineView(.animation(minimumInterval: 1.0 / 15.0, paused: paused)) { timeline in
            let elapsed: Double = timeline.date.timeIntervalSince(start)
            let phase: Double = (elapsed / period).truncatingRemainder(dividingBy: 1)
            rim(color)
                .opacity(reduceMotion ? 0 : Self.strength(phase))
        }
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// 0 at the start, 0.4 at 40 % of the cycle, 0 at the end, eased.
    private static func strength(_ phase: Double) -> Double {
        let u: Double = phase < 0.4 ? phase / 0.4 : (1 - phase) / 0.6
        let c: Double = max(0, min(1, u))
        return 0.4 * c * c * (3 - 2 * c)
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
    case .energy, .mood: break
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
