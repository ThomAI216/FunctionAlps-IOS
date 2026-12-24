import SwiftUI

/// Orbi's own answer: his first sentence stands beside him; here the rest of it, the hours of today it was made with, and what to read.
struct OrbiAnswerCard: View {
    let model: OrbiModel
    let answer: OrbiAnswer
    let articles: [LibraryArticle]
    @Environment(\.groundInk) private var inks

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(answer.words).font(FATypography.sans(17, relativeTo: .body)).lineSpacing(5).foregroundStyle(inks.ink)
                .fixedSize(horizontal: false, vertical: true)
            let dots = OrbiRhythm.dots(answer.moments)
            if !dots.isEmpty { OrbiRhythmCard(dots: dots) }
            OrbiArticles(model: model, items: articles)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The general line of a day, said to be general, with the member's own hours on it.
struct OrbiRhythmCard: View {
    let dots: [OrbiRhythm.Dot]

    private var now: Double { Double(HomeClock.minuteOfDay()) / 60 }

    var body: some View {
        let now = self.now
        OrbiDeepCard(tone: .answer) {
            VStack(alignment: .leading, spacing: 0) {
                Text(String(localized: "orbi.rhythm.title", defaultValue: "The rhythm of a day")).font(FATypography.display(21, relativeTo: .title3))
                Text(String(localized: "orbi.rhythm.line", defaultValue: "In general, with your moments of today")).font(FATypography.sans(14, relativeTo: .footnote)).padding(.top, 2)
                LivingClock(interval: 1.0 / 20.0) { time in OrbiRhythmLine(dots: dots, now: now, time: time) }
                    .frame(height: 132).padding(.top, 6)
                labels(now).frame(height: 20).padding(.top, 6)
                legend.padding(.top, 10).padding(.bottom, 6)
            }
            .fixedSize(horizontal: false, vertical: true)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "orbi.rhythm.title", defaultValue: "The rhythm of a day"))
        .accessibilityValue(dots.map(\.words).joined(separator: "; "))
    }

    private func labels(_ now: Double) -> some View {
        GeometryReader { geo in
            ForEach(OrbiRhythm.labels(now: now)) { label in
                Text(label.words).font(FATypography.sans(13, label.now ? .semibold : .regular, relativeTo: .footnote)).monospacedDigit().fixedSize()
                    .position(x: min(geo.size.width - 18, max(18, geo.size.width * CGFloat(OrbiRhythm.place(label.hour)))), y: geo.size.height / 2)
            }
        }
    }

    private var legend: some View {
        FuelFlow(spacing: 12) {
            ForEach(dots) { dot in
                HStack(spacing: 6) {
                    Circle().fill(Color(dot.tone.mark)).frame(width: 9, height: 9)
                    Text(dot.words).font(FATypography.sans(13.5, relativeTo: .footnote)).monospacedDigit()
                }
            }
        }
    }
}

private struct OrbiRhythmLine: View {
    let dots: [OrbiRhythm.Dot]
    let now: Double
    let time: Double

    var body: some View {
        let dots = self.dots, now = min(OrbiRhythm.end, max(OrbiRhythm.start, self.now)), time = self.time
        Canvas { context, size in
            guard size.width > 1 else { return }
            let brush = FineBrush(context: context, tint: .white, size: size, t: time)
            func at(_ hour: Double, _ share: Double) -> CGPoint {
                let y: Double = brush.height * 0.95 - brush.height * 0.84 * OrbiRhythm.height(hour) * share + 1.6 * sin(hour * 1.7 + time * 0.7 + share * 3)
                return CGPoint(x: OrbiRhythm.place(hour) * brush.width, y: y)
            }
            for layer in stride(from: 8, through: 0, by: -1) {
                let l = Double(layer), share: Double = 1 - l * 0.1
                brush.line(90, layer > 0 ? 0.55 - l * 0.055 : 1, layer > 0 ? 0.95 : 2) { u in at(OrbiRhythm.start + u * (now - OrbiRhythm.start), share) }
                brush.line(90, layer > 0 ? 0.24 - l * 0.022 : 0.5, layer > 0 ? 0.85 : 1.3) { u in at(now + u * (OrbiRhythm.end - now), share) }
            }
            for dot in dots {
                let p = at(min(OrbiRhythm.end, max(OrbiRhythm.start, dot.hour)), 1)
                context.fill(FineBrush.disc(Double(p.x), Double(p.y), 5.2), with: .color(Color(dot.tone.mark)))
            }
            let p = at(now, 1), beat: Double = FineMath.frac(time * 0.45)
            brush.dot(Double(p.x), Double(p.y), 5.5, 1)
            brush.ring(Double(p.x), Double(p.y), 6 + 16 * beat, 0.8 * (1 - beat), 1.3)
        }
    }
}

/// The nutrition coach's answer, with his own cards.
struct OrbiCoachAnswer: View {
    let reply: CoachReply
    @Environment(\.groundInk) private var inks

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(reply.answer).font(FATypography.sans(17, relativeTo: .body)).lineSpacing(5).foregroundStyle(inks.ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(Array(reply.cards.enumerated()), id: \.offset) { _, card in CoachCardView(card: card).offGround() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
