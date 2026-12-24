import SwiftUI

/// The six signals as squares: answered = its deep ground and its word; spoken of but not read yet = its colour around it; else a quiet outline.
struct OrbiSignalGrid: View {
    let signals: [SignalKind]
    let step: (SignalKind) -> Int?
    /// Those the member speaks of now.
    let near: [SignalKind]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(signals) { signal in
                OrbiSignalSquare(signal: signal, step: step(signal), near: near.contains(signal))
            }
        }
    }

    private var columns: [GridItem] {
        let one = GridItem(.flexible(), spacing: 12)
        return typeSize.isAccessibilitySize ? [one] : [one, one]
    }
}

private struct OrbiSignalSquare: View {
    let signal: SignalKind
    let step: Int?
    let near: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.groundInk) private var inks

    private var tone: OrbiTone { OrbiTone(signal) }
    private var mark: Color { Color(tone.tint(dark: inks.onDark)) }
    private var word: String? { step.map { SignalText.word(signal, $0) } }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            Text(SignalText.title(signal)).font(FATypography.sans(15, relativeTo: .callout))
            Spacer(minLength: 12)
            if let word { Text(word).font(FATypography.display(23, relativeTo: .title2)).transition(.opacity) }
        }
        .foregroundStyle(step == nil ? inks.ink : Color.white)
        .lineLimit(2).minimumScaleFactor(0.8)
        .padding(.horizontal, 18).padding(.vertical, 14)
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
        .background(alignment: .topTrailing) {
            if step != nil || near { OrbiFigureView(figure: OrbiCardWords.figure(signal), tint: step == nil ? mark : Color.white).frame(width: 76, height: 56).padding(10) }
        }
        .background { ground }
        .clipShape(shape)
        .overlay { shape.strokeBorder(rim, lineWidth: near && step == nil ? 1.5 : 1) }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.6), value: step)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(SignalText.title(signal))
        .accessibilityValue(word ?? "")
    }

    private var rim: Color { step != nil ? Color.white.opacity(0.24) : mark.opacity(near ? 0.9 : 0.5) }

    @ViewBuilder
    private var ground: some View {
        if step != nil { OrbiToneGround(tone: tone).transition(.opacity) } else { Color.white.opacity(inks.onDark ? 0.08 : 0.4).overlay { mark.opacity(near ? 0.14 : 0.02) } }
    }
}

extension OrbiModel {
    /// The check-in that fills a turn by itself.
    func savedCheckin(_ turn: OrbiExchange) -> (card: OrbiCard, day: String, signals: [SignalKind])? {
        guard turn.cards.count == 1, let card = turn.cards.first, card.state == .done, !corrects.contains(card.ref),
              case .checkin(let day, let signals) = card.result, signals.count > 3 else { return nil }
        return (card, day, signals)
    }
}

/// The whole check-in, saved: Orbi stands over it in the sweeps of its signals (`OrbiStand.ring`), then the answers in words.
struct OrbiCheckinSaved: View {
    let model: OrbiModel
    let card: OrbiCard
    let day: String
    let signals: [SignalKind]
    let onHome: () -> Void
    @Environment(\.groundInk) private var inks

    private func step(_ signal: SignalKind) -> Int? { model.checkins[day]?.step(signal) }

    var body: some View {
        VStack(spacing: 18) {
            Text(String(localized: "orbi.checkin.saved", defaultValue: "Your check-in is saved."))
                .font(FATypography.display(32, relativeTo: .largeTitle)).multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            answers
            VStack(spacing: 0) {
                FuelButton(title: String(localized: "orbi.home", defaultValue: "Back to Home"), action: onHome)
                HStack(spacing: 40) {
                    OrbiLink(title: String(localized: "orbi.checkin.correct", defaultValue: "Correct it")) { model.corrects.insert(card.ref) }
                    if card.canUndo { OrbiLink(title: String(localized: "story.undo", defaultValue: "Undo")) { model.undo(card.ref) } }
                }
            }
        }
        .foregroundStyle(inks.ink)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var answers: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 26), GridItem(.flexible())], alignment: .leading, spacing: 14) {
            ForEach(signals) { signal in
                HStack(spacing: 12) {
                    Capsule().fill(Color(OrbiTone(signal).tint(dark: inks.onDark))).frame(width: 5, height: 36).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(SignalText.title(signal)).font(FATypography.sans(14, relativeTo: .footnote))
                        Text(step(signal).map { SignalText.word(signal, $0) } ?? "–").font(FATypography.display(21, relativeTo: .title3))
                    }
                    .lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 6)
    }
}

/// Fine strokes in a ring, one sweep for each signal.
struct OrbiSignalRing: View {
    struct Share: Equatable, Sendable {
        let color: SignalRGB
        /// 0…1
        let value: Double
    }

    let shares: [Share]
    /// The strokes that are not reached.
    let quiet: Color
    private static let strokes = 24

    var body: some View {
        LivingClock(interval: 1.0 / 20.0, keeps: true) { time in canvas(time) }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func canvas(_ time: Double) -> some View {
        let shares = self.shares, ink = self.quiet
        return Canvas { context, size in
            guard !shares.isEmpty, size.width > 1 else { return }
            let brush = FineBrush(context: context, tint: .white, size: size, t: time)
            let part: Double = FineMath.tau / Double(shares.count), gap: Double = 0.07, radius: Double = brush.radius - 2
            for (j, share) in shares.enumerated() {
                var lit = Path(), quiet = Path()
                for i in 0..<Self.strokes {
                    let u = Double(i) / Double(Self.strokes - 1), on = u <= share.value
                    let angle: Double = -Double.pi / 2 + Double(j) * part + gap + (part - 2 * gap) * u
                    let wave: Double = 0.13 + 0.035 * sin(Double(i) * 0.7 + time * 0.9 + Double(j))
                    let inner: Double = radius - brush.radius * (on ? wave : 0.045)
                    let from = CGPoint(x: brush.cx + radius * cos(angle), y: brush.cy + radius * sin(angle))
                    let to = CGPoint(x: brush.cx + inner * cos(angle), y: brush.cy + inner * sin(angle))
                    if on { lit.move(to: from); lit.addLine(to: to) } else { quiet.move(to: from); quiet.addLine(to: to) }
                }
                context.stroke(quiet, with: .color(ink.opacity(0.4)), style: FineBrush.style(2))
                context.stroke(lit, with: .color(Color(share.color)), style: FineBrush.style(2))
            }
        }
    }
}
