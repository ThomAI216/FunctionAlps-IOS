import SwiftUI

/// Before anything is said: large, a greeting of the moment, and a few things to try.
struct OrbiOpeningView: View {
    let name: String?
    let page: String
    /// The keyboard is up: he makes room.
    let small: Bool
    /// The question he opens with: then it stands alone, without the things to try.
    var coach: OrbiCoachAsk?
    var onAnswer: (OrbiAsk.Choice) -> Void = { _ in }
    let onTry: (OrbiTry) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.orbiPaint) private var paint
    @Environment(\.groundInk) private var inks
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var hour: Double { Double(HomeClock.minuteOfDay()) / 60 }

    private var globe: CGFloat {
        if small { return 120 }
        if typeSize.isAccessibilitySize { return 160 }
        let screen: CGSize = UIScreen.main.bounds.size
        return min(312, screen.width * 0.8, screen.height * 0.365)
    }

    /// Beside a question he makes room: every answer and "Not now" stand on the page without scrolling.
    private var asking: CGFloat { min(globe, 168, UIScreen.main.bounds.height * 0.19) }

    var body: some View {
        VStack(spacing: 0) {
            OrbiSeat(size: coach == nil ? globe : asking).padding(.top, coach == nil ? 8 : 0)
            if let coach { question(coach) } else { hello }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.5), value: coach)
        .foregroundStyle(inks.ink)
        .frame(maxWidth: .infinity)
    }

    /// His question, large; the answers to tap; and the way out. The microphone may be open meanwhile: their own words answer too.
    private func question(_ ask: OrbiCoachAsk) -> some View {
        VStack(spacing: 14) {
            Text(ask.text).font(FATypography.display(ask.text.count > 70 ? 24 : 27, relativeTo: .largeTitle)).lineSpacing(3)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(String(localized: "coach.a11y.orbi", defaultValue: "Orbi: \(ask.text)")).accessibilityAddTraits(.isHeader)
            FuelFlow(spacing: 8, centred: true) {
                ForEach(ask.choices.filter { $0.key != OrbiAsk.skip }) { choice in OrbiPill(title: choice.label, on: false, large: true) { onAnswer(choice) } }
            }
            Text(String(localized: "orbi.coach.own", defaultValue: "Or tell me in your own words.")).font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(inks.muted)
            if let skip = ask.choices.first(where: { $0.key == OrbiAsk.skip }) { OrbiLink(title: skip.label) { onAnswer(skip) } }
        }
        .modifier(CheckinHush(paint: paint))
        .padding(.top, 4)
        .transition(.opacity)
    }

    private var hello: some View {
        VStack(spacing: 0) {
            Text(OrbiOpening.greeting(hour: hour, name: name)).font(FATypography.display(32, relativeTo: .largeTitle))
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .modifier(CheckinHush(paint: paint))
                .padding(.top, 6)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(OrbiOpening.tries(hour: hour, page: page)) { item in row(item) }
            }
            .fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: true)
            .modifier(CheckinHush(paint: paint))
            .padding(.top, 22)
        }
        .transition(.opacity)
    }

    private func row(_ item: OrbiTry) -> some View {
        Button { onTry(item) } label: {
            HStack(spacing: 16) {
                OrbiFigureView(figure: figure(item), tint: Color(item.tone.tint(dark: inks.onDark))).frame(width: 34, height: 34)
                Text(item.words).font(FATypography.sans(17, relativeTo: .body)).multilineTextAlignment(.leading)
            }
            .frame(minHeight: 52, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func figure(_ item: OrbiTry) -> OrbiFigure {
        switch item {
        case .meal: .art(.cloud)
        case .menu, .read: .sketch(.lines)
        case .short: .art(.move)
        case .dip: .art(.breath)
        case .night, .week: .art(.sleep)
        case .day: .art(.mind)
        case .cook: .art(.hob)
        case .team: .art(.talk)
        case .late: .art(.contour)
        }
    }
}

/// The very first words, before a card has come of them: large, what he understands in its colour, and the kind of it named under them.
struct OrbiListeningView: View {
    let model: OrbiModel
    let words: String
    /// The talk is over and its end is being written down.
    let over: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.orbiPaint) private var paint
    @Environment(\.groundInk) private var inks

    private var shown: String { words.count > 260 ? "…" + words.suffix(240) : words }
    private var size: CGFloat { shown.count > 150 ? 23 : shown.count > 70 ? 28 : 35 }

    var body: some View {
        let shown = self.shown
        let marks = OrbiEar.marks(in: shown, french: model.french), all = OrbiEar.marks(in: words, french: model.french)
        VStack(spacing: 20) {
            OrbiSeat(size: typeSize.isAccessibilitySize ? 132 : 252).padding(.top, 20)
            Text(tinted(shown, marks)).font(FATypography.display(size, relativeTo: .largeTitle)).lineSpacing(4)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .modifier(CheckinHush(paint: paint))
                .accessibilityAddTraits(.updatesFrequently)
            kinds(OrbiEar.kinds(all))
        }
        .foregroundStyle(inks.ink)
    }

    /// The last word may still change: it is a shade quieter.
    private func tinted(_ words: String, _ marks: [OrbiEar.Mark]) -> AttributedString {
        var out = AttributedString()
        var from = words.startIndex
        let last = over ? words.endIndex : (words.lastIndex(of: " ") ?? words.startIndex)
        func add(_ range: Range<String.Index>, _ color: Color) {
            guard !range.isEmpty else { return }
            var part = AttributedString(String(words[range]))
            part.foregroundColor = color
            out.append(part)
        }
        func plain(to end: String.Index) {
            guard from < end else { return }
            let split = min(end, max(from, last))
            add(from..<split, inks.ink)
            add(split..<end, inks.muted)
        }
        for mark in marks {
            plain(to: mark.range.lowerBound)
            add(mark.range, Color(mark.kind.tone.word(dark: inks.onDark)))
            from = mark.range.upperBound
        }
        plain(to: words.endIndex)
        if !over { out.append(AttributedString("…")) }
        return out
    }

    private func kinds(_ kinds: [OrbiEar.Kind]) -> some View {
        FuelFlow(spacing: 18) {
            ForEach(kinds.prefix(3), id: \.self) { kind in
                HStack(spacing: 10) {
                    OrbiFigureView(figure: figure(kind), tint: Color(kind.tone.tint(dark: inks.onDark))).frame(width: 28, height: 28)
                    Text(kind.title).font(FATypography.sans(16, relativeTo: .body))
                }
                .accessibilityElement(children: .combine)
            }
        }
        .fixedSize(horizontal: true, vertical: false)
        .frame(maxWidth: .infinity)
    }

    private func figure(_ kind: OrbiEar.Kind) -> OrbiFigure {
        switch kind {
        case .meal: .art(.cloud)
        case .drink: .sketch(.cups(1))
        case .move: .art(.move)
        case .kitchen: .art(.hob)
        case .team: .art(.talk)
        case .signal(let signal): OrbiCardWords.figure(signal)
        }
    }
}
