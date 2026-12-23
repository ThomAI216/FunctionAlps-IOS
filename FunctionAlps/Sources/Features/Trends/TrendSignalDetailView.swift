import SwiftUI

/// One signal's page (approved mockup, 2026-12-22): its card's own colour and instrument, large, then the cream sheet with the window,
/// the sentence, the curve and the days one by one, each with its number, its word and what the member wrote that day.
/// The member's own day stands first on the sheet, lit for what matters to the signal.
/// Sleep adds the night's hours and clock; digestion adds the stool, the symptoms ticked and every meal with how it sat.
struct TrendSignalDetailView: View {
    let signal: TrendSignal

    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var showEarlier = false

    private static let firstDays = 7

    var body: some View {
        let trends = dependencies.trends
        ZStack {
            if let page = trends.page {
                content(page, trends: trends)
            } else if case .failed(let message) = trends.phase {
                FAErrorState(title: String(localized: "trends.error.load", defaultValue: "Couldn't load your trends"), message: message) {
                    Task { await trends.load() }
                }
            } else {
                FALoadingState()
            }
        }
        .background { LinearGradient(colors: [HomeTheme.day.sheetTop, HomeTheme.day.sheetBottom], startPoint: .top, endPoint: .bottom).ignoresSafeArea() }
        .foregroundStyle(HomeTheme.day.ink)
        .toolbar(.hidden, for: .navigationBar)
        .task { await trends.loadIfNeeded() }
        .task { await dependencies.signals.loadIfNeeded() }
    }

    private func content(_ page: TrendsEngine.Page, trends: TrendsService) -> some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    TrendSignalHead(signal: signal, page: page)
                    sheet(page, trends: trends)
                }
                .steadyWidth()
            }
            .ignoresSafeArea(edges: .top)
            .refreshable { await trends.load(refresh: true) }
            #if DEBUG
            .task { await Showcase.scroll(proxy, to: "trends.days", on: .trendsStressDays) }
            #endif
        }
        .clockVeil()
    }

    // MARK: The sheet

    private func sheet(_ page: TrendsEngine.Page, trends: TrendsService) -> some View {
        let line = page.line(signal)
        return VStack(alignment: .leading, spacing: 0) {
            YourDayCard(lit: Self.lit(signal)).padding(.top, 6).padding(.bottom, 14)
            TrendWindowPicker(selection: trends.window) { trends.setWindow($0) }
            Text(page.sentence(signal))
                .font(FATypography.display(23, relativeTo: .title2))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14).padding(.bottom, 6)
            if line.logged > 0 { TrendLineChart(line: line, kind: signal.kind).padding(.horizontal, -20) }
            Text(line.averageLine)
                .font(FATypography.sans(14, relativeTo: .callout)).foregroundStyle(HomeTheme.day.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
            if let key = SignalAboutKey(rawValue: signal.rawValue), dependencies.signals.content(for: key.rawValue) != nil {
                TrendTextLink(title: key.linkTitle) { router.push(.signalAbout(key.rawValue)) }.padding(.top, 2)
            }
            if signal == .digestion {
                TrendTextLink(title: String(localized: "gut.dash.title", defaultValue: "Gut Intelligence")) { router.push(.gutIntelligence) }
            }
            days(page).padding(.top, 26).id("trends.days")
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, FASpacing.navBarClearance)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous)
                .fill(LinearGradient(colors: [HomeTheme.day.sheetTop, HomeTheme.day.sheetBottom], startPoint: .top, endPoint: .bottom))
                .shadow(color: Color(hex: 0x16301F, opacity: 0.35), radius: 15, y: -10)
        }
        .reportsUnderClock()
        .padding(.top, -28)
    }

    /// The hours of the member's day this signal is about; nothing says that one makes the other.
    private static func lit(_ signal: TrendSignal) -> Set<DialKind> {
        switch signal {
        case .sleep: return [.sleep]
        case .stress, .mood: return [.calm, .writing]
        case .energy: return [.training]
        case .digestion: return [.meal, .digesting]
        case .focus: return []
        }
    }

    // MARK: Day by day

    private func days(_ page: TrendsEngine.Page) -> some View {
        let all = page.signalDays(signal)
        let shown = showEarlier ? all : Array(all.prefix(Self.firstDays))
        return VStack(alignment: .leading, spacing: 0) {
            FuelHeading(String(localized: "trends.detail.byDay", defaultValue: "Day by day")).padding(.bottom, 6)
            if all.isEmpty {
                Text(String(localized: "trends.noData", defaultValue: "Nothing logged in this period yet"))
                    .font(FATypography.sans(14, relativeTo: .callout)).foregroundStyle(HomeTheme.day.muted)
            }
            ForEach(shown) { day in
                TrendDayRow(kind: signal.kind, day: day)
            }
            if all.count > Self.firstDays {
                TrendTextLink(title: showEarlier
                    ? String(localized: "trends.detail.fewer", defaultValue: "Show fewer days")
                    : String(localized: "trends.detail.earlier", defaultValue: "Show earlier days"), chevron: !showEarlier) {
                    withAnimation(.easeOut(duration: 0.25)) { showEarlier.toggle() }
                }
            }
        }
    }
}

// MARK: The colour on top

/// The signal's card opened to the width of the page: the same ground, the same instrument, the number in its middle.
private struct TrendSignalHead: View {
    let signal: TrendSignal
    let page: TrendsEngine.Page
    @Environment(\.dismiss) private var dismiss

    private var kind: SignalKind { signal.kind }
    private var step: Int? { page.series(signal)?.latest.map(TrendsEngine.step) }
    private var hours: Double? { signal == .sleep ? page.sleep.latest?.minutes.map { Double($0) / 60 } : nil }
    private var waiting: Bool { step == nil && hours == nil }
    /// What the ground and the instrument are drawn from; an unanswered signal rests in the middle of its colours.
    private var score: Double {
        let felt = step.map(Double.init) ?? 6
        return signal == .sleep ? SignalPalette.nightScore(felt, hours: hours) : felt
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { dismiss() } label: {
                HStack(spacing: 5) {
                    Image(systemName: "chevron.left").font(.system(size: 16, weight: .semibold))
                    Text(String(localized: "trends.title", defaultValue: "Trends")).font(FATypography.sans(16, relativeTo: .body)).lineLimit(1)
                }
                .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "action.back", defaultValue: "Go back"))
            Text(signal.title).font(FATypography.display(34, relativeTo: .largeTitle)).accessibilityAddTraits(.isHeader).padding(.top, 6)
            Text(source).font(FATypography.sans(14, relativeTo: .callout)).fixedSize(horizontal: false, vertical: true)
            dial.frame(maxWidth: .infinity).frame(height: 236).padding(.top, 22)
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 20)
        .padding(.top, 56)
        .padding(.bottom, 34)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { ZStack { SignalField(kind: kind, score: score); if kind != .energy { SignalPulse(kind: kind, score: score) } }.clipped() }
        // Pulling the page down shows the colour's own top, not the cream.
        .background(alignment: .bottom) { Color(SignalPalette.field(kind, score: score, dark: false).edges[0]).frame(height: 1200) }
    }

    private var source: String {
        switch signal {
        case .sleep:
            guard let night = page.sleep.latest, night.fromDevice else { return Self.fromCheckin }
            guard let updated = page.sleep.updatedAt else { return String(localized: "trends.sleep.source", defaultValue: "From \(night.source)") }
            return String(localized: "trends.sleep.sourceUpdated", defaultValue: "From \(night.source) · updated \(HealthFormat.clock(updated))")
        case .stress: return String(localized: "trends.detail.stress", defaultValue: "Stress level, 1–10 · from your daily check-in")
        case .digestion: return String(localized: "trends.detail.digestion", defaultValue: "Comfort, stool and meal reactions · as you logged them")
        case .energy, .focus, .mood: return Self.fromCheckin
        }
    }

    private static var fromCheckin: String { String(localized: "trends.detail.fromCheckin", defaultValue: "From your daily check-in") }

    /// The instrument at the size of the page; round ones hold the number, the others stand above it.
    private var dial: some View {
        ZStack(alignment: .top) {
            switch kind {
            case .stress:
                SignalInstrument(kind: kind, score: score, waiting: waiting, canvas: CGSize(width: 346, height: 169))
                number.padding(.top, 84)
            case .focus, .digestion:
                SignalInstrument(kind: kind, score: score, waiting: waiting)
                    .scaleEffect(1.7)
                    .frame(width: 226, height: 226)
                number.padding(.top, 60)
            case .sleep:
                SignalInstrument(kind: kind, score: score, hours: hours, wide: true, waiting: waiting, canvas: CGSize(width: 320, height: 96)).padding(.top, 6)
                number.padding(.top, 116)
            case .energy:
                SignalInstrument(kind: kind, score: score, waiting: waiting, canvas: CGSize(width: 310, height: 30)).padding(.top, 46)
                number.padding(.top, 112)
            case .mood, .motivation:
                SignalInstrument(kind: kind, score: score, waiting: waiting, canvas: CGSize(width: 310, height: 46)).padding(.top, 26)
                number.padding(.top, 112)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .combine)
    }

    private var number: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(value).font(.system(size: 72, weight: .light)).tracking(-3).monospacedDigit()
                if hours != nil { Text(verbatim: "h").font(FATypography.sans(26, relativeTo: .title2)) }
            }
            .frame(height: 72)
            Text(step.map { SignalText.word(kind, $0) } ?? "").font(FATypography.sans(19, relativeTo: .title3))
        }
        .lineLimit(1)
    }

    private var value: String {
        if let hours { return SignalText.average(hours) }
        guard let step else { return "–" }
        return TrendsFormat.whole(TrendsEngine.reading(signal, marker: Double(FeelingValues.stored(step))))
    }
}

// MARK: One day

private struct TrendDayRow: View {
    let kind: SignalKind
    let day: TrendsEngine.Page.SignalDay

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 14) {
                VStack(spacing: 0) {
                    Text(TrendsFormat.weekday(day.day)).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                    Text(TrendsFormat.dayNumber(day.day)).font(FATypography.sans(17, relativeTo: .headline))
                }
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: 36)
                level
                Text(day.reading).font(.system(size: 30, weight: .light)).tracking(-1).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(width: 38)
                Text(day.word).font(FATypography.sans(15, relativeTo: .subheadline))
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(width: 66, alignment: .leading)
                VStack(alignment: .trailing, spacing: 1) {
                    ForEach(Array(day.notes.enumerated()), id: \.offset) { _, note in Text(note) }
                }
                .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            ForEach(day.meals) { meal in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(HealthFormat.clock(meal.time)).monospacedDigit().foregroundStyle(HomeTheme.day.muted)
                    Text(meal.name).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                    TrendFelt(meal: meal).frame(maxWidth: 126, alignment: .trailing)
                }
                .font(FATypography.sans(14, relativeTo: .callout))
                .padding(.leading, 50)
            }
        }
        .padding(.vertical, 8)
        .frame(minHeight: 62)
        .accessibilityElement(children: .combine)
    }

    /// A thin column filled to the number the member reads, in the day's own colour.
    private var level: some View {
        let part: Double = day.step.map { Double(kind.shown($0)) / 10 } ?? 0
        return ZStack(alignment: .bottom) {
            Capsule().fill(HomeTheme.day.tint.opacity(0.12))
            if let step = day.step { Capsule().fill(TrendLineChart.tint(kind, score: Double(step))).frame(height: 38 * CGFloat(part)) }
        }
        .frame(width: 5, height: 38)
        .accessibilityHidden(true)
    }
}
