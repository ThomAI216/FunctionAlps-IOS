import SwiftUI

/// The top of an "About <signal>" page: the signal's own moving colour at the member's level, its name, what it is in the
/// practice's words, then the signal's own instrument from Home at that level with the number, the average and the member's line.
/// Without data the instrument waits and no number shows, never a zero.
struct SignalAboutHero: View {
    let about: SignalAboutKey
    let content: SignalExplanation.Content
    let page: TrendsEngine.Page?

    @Environment(\.dynamicTypeSize) private var typeSize

    private var line: TrendLine? { page.map { $0.line(about.trendSignal) }.flatMap { $0.last == nil ? nil : $0 } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SignalAboutBack()
            Text(about.pageTitle)
                .font(FATypography.display(44, relativeTo: .largeTitle)).lineLimit(2).minimumScaleFactor(0.6)
                .accessibilityLabel(content.title.isEmpty ? about.pageTitle : content.title)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 6)
            if !content.whatItIs.isEmpty {
                Text(content.whatItIs)
                    .font(FATypography.display(content.whatItIs.count > 110 ? 20 : 23, relativeTo: .title2))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 14)
            }
            dial.padding(.top, 28)
            if let line, let page {
                if round, let average = line.average.map(line.averageText) { self.average(average, days: page.window.days).padding(.top, 14) }
                SignalCurve(line: line, height: 88).padding(.horizontal, -10).padding(.top, 10)
            }
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 20)
        .padding(.top, 56)
        .padding(.bottom, line == nil ? 76 : 58)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { ground.stretchesOnPull() }
    }

    // MARK: The instrument and the number

    private var kind: SignalKind? { about.trendSignal?.kind }
    /// These hold their number inside; the others stand above it.
    private var round: Bool { kind != .energy && kind != .mood && kind != .sleep }

    private var hours: Double? {
        guard about == .sleep, let line, line.unit == .hours, let last = line.last else { return nil }
        return line.values[last]
    }

    private var level: Double? { line.flatMap { line in line.last.flatMap { line.scores[$0] } } }

    @ViewBuilder
    private var dial: some View {
        if let kind {
            let instrument = AboutInstrument(kind: kind, score: level, hours: hours, large: true)
            if kind == .stress {
                instrument.overlay(alignment: .top) { inside(size: 64).padding(.top, 76) }.padding(.bottom, 14)
            } else if round {
                instrument.overlay { inside(size: 64) }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    instrument
                    if let line, let page { numbers(line, days: page.window.days) }
                }
            }
        } else {
            FeelingRing(values: page?.ringValues ?? FeelingValues(), theme: .day, onPhoto: true, size: 224)
                .overlay { inside(size: 72) }
                .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private func inside(size: CGFloat) -> some View {
        if let line, let last = line.last, let value = line.values[last] {
            VStack(spacing: 0) {
                Text(line.dayText(value)).font(.system(size: size, weight: .light)).tracking(-3).monospacedDigit().frame(height: size)
                Text(kind.map { SignalText.word($0, Int((level ?? 6).rounded())) } ?? SignalText.feeling(value / 10))
                    .font(FATypography.sans(17, relativeTo: .title3))
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            .frame(width: 132)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .accessibilityElement(children: .combine)
        }
    }

    private func numbers(_ line: TrendLine, days: Int) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .lastTextBaseline, spacing: 12))
        return layout {
            latest(line)
            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            if let average = line.average.map(line.averageText) { self.average(average, days: days) }
        }
    }

    private func average(_ average: String, days: Int) -> some View {
        let stacked = !round && !typeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 1)) : AnyLayout(HStackLayout(spacing: 5))
        return layout {
            Text(String(localized: "trends.average.only", defaultValue: "Average \(average)"))
            Text(String(localized: "signal.about.window", defaultValue: "over \(days) days"))
        }
        .font(FATypography.sans(15, relativeTo: .subheadline))
        .frame(maxWidth: round ? .infinity : nil)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func latest(_ line: TrendLine) -> some View {
        if let last = line.last, let value = line.values[last] {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(line.dayText(value)).font(.system(size: 84, weight: .light)).tracking(-4).monospacedDigit()
                if line.unit == .outOfTen { Text(verbatim: "/10").font(FATypography.sans(19, relativeTo: .title3)) }
            }
            .lineLimit(1).minimumScaleFactor(0.5)
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: The colour

    /// Home's colour at the latest day's level, or a middle one when there is none.
    @ViewBuilder
    private var ground: some View {
        if let kind {
            let score = level ?? 6
            AboutSignalGround(kind: kind, score: score)
                // Pulling the page down shows the colour's own top, not the cream.
                .background(alignment: .bottom) {
                    ZStack {
                        Color(SignalPalette.field(kind, score: score, dark: false).edges[0])
                        AboutSignalGround.veil(kind, score: score)
                    }
                    .frame(height: 1400)
                }
        } else {
            FuelGround(.green).background(alignment: .bottom) { Color(hex: 0x173F3A).frame(height: 1400) }
        }
    }
}

/// The way back, on the colour or on the cream of a page that has nothing to show yet.
struct SignalAboutBack: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppRouter.self) private var router
    /// The page this one was opened from, read once: Trends, the score, or another signal.
    @State private var from: String?

    var body: some View {
        Button { dismiss() } label: {
            HStack(spacing: 6) {
                Image(systemName: "chevron.left").font(.system(size: 16, weight: .semibold))
                Text(from ?? String(localized: "trends.title", defaultValue: "Trends")).font(FATypography.sans(16, .medium, relativeTo: .body)).lineLimit(1)
            }
            .frame(minWidth: 44, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "action.back", defaultValue: "Go back"))
        .onAppear {
            guard from == nil else { return }
            from = Self.name(router.currentPath.dropLast().last)
        }
    }

    /// Nil = Trends itself.
    static func name(_ route: Route?) -> String? {
        guard case .signalAbout(let key) = route, let about = SignalAboutKey(rawValue: key) else { return nil }
        if about == .score { return String(localized: "trends.score.name", defaultValue: "Functional Score") }
        return about.trendSignal.map { SignalText.title($0.kind) }
    }
}
