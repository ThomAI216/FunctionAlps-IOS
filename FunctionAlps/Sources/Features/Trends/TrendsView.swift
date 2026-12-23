import SwiftUI

/// The Trends tab (approved mockup, 2026-12-22): Home's ring and Home's signal cards on a cream that turns green, no cards inside cards.
/// Top to bottom: the functional score with its curve (its name is the page's title, owner, 2026-12-23), the way to its explanation, the six signals (a tap opens one in place), the plan, what they ate and how
/// they felt, the member's day, and the ways on. Every number is a count, an average or a plain read-back of the member's own logs (`TrendsEngine`);
/// the one sentence per signal comes from a fixed, owner-approved set (`TrendSentence`). Nothing here scores or diagnoses.
struct TrendsView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var open: TrendSignal?
    /// The signal in the ring; nil = the functional score. The title of the page says which.
    @State private var picked: SignalKind?
    /// The page has chosen what to open once; after that only the member does.
    @State private var hasOpened = false
    /// What the member had written when the page was last seen: a meal answered on its own page shows here at once.
    @State private var seen: Int?

    var body: some View {
        let trends = dependencies.trends
        ZStack { content(trends) }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { TrendsGround().ignoresSafeArea() }
            .foregroundStyle(HomeTheme.day.ink)
            .toolbar(.hidden, for: .navigationBar)
            .task { await trends.loadIfNeeded() }
            .task { await dependencies.signals.loadIfNeeded() }
            .task { await dependencies.supplements.load() }   // the dots follow every tick: this is the same shared read
            .onAppear {
                let version = dependencies.freshness.homeVersion
                let changed = seen.map { $0 != version } ?? false
                seen = version
                Task { if changed { await trends.load(refresh: true) } else { await trends.refreshIfStale() } }
            }
    }

    @ViewBuilder
    private func content(_ trends: TrendsService) -> some View {
        switch trends.phase {
        case .idle, .loading:
            FALoadingState()
        case .failed(let message):
            FAErrorState(title: String(localized: "trends.error.load", defaultValue: "Couldn't load your trends"), message: message) {
                Task { await trends.load() }
            }
        case .empty:
            FAErrorState(title: String(localized: "trends.error.load", defaultValue: "Couldn't load your trends"),
                         message: String(localized: "home.notRegistered.message", defaultValue: "This account isn't linked to a FunctionAlps client profile yet. Finish onboarding on the FunctionAlps web app, then come back."),
                         retryTitle: nil, retry: nil)
        case .loaded:
            if let page = trends.page { loaded(page, trends: trends) }
        }
    }

    private func loaded(_ page: TrendsEngine.Page, trends: TrendsService) -> some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(picked.map(SignalText.title) ?? String(localized: "trends.score.name", defaultValue: "Functional Score"))
                        .font(FATypography.display(34, relativeTo: .largeTitle))
                        .contentTransition(.opacity)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.trailing, 56)   // the profile orb
                        .accessibilityAddTraits(.isHeader)
                    if page.hasAnyLog {
                        sections(page)
                    } else {
                        emptyState
                        YourDayCard(style: .tall, actions: HomeRows.dots(dependencies)).padding(.top, 40)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, FASpacing.navBarClearance)
                .reportsUnderClock()
                .steadyWidth().environment(\.pageScroll, proxy)
            }
            .clockVeil()
            .refreshable { await trends.load(refresh: true) }
            #if DEBUG
            .task { await Showcase.scroll(proxy, to: "trends.signals", on: .trendsMiddle) }
            .task { await Showcase.scroll(proxy, to: "trends.plan", on: .trendsSupplements) }
            .task { await Showcase.scroll(proxy, to: "trends.food", on: .trendsBottom) }
            .task { await Showcase.scroll(proxy, to: "trends.row.stress", on: .trendsStressOpen) }
            .task { await Showcase.scroll(proxy, to: "trends.signals", on: .trendsEnergyOpen) }
            #endif
        }
        .onAppear {
            guard !hasOpened else { return }
            hasOpened = true
            open = Self.shown ?? TrendsEngine.fallen(page.seriesBySignal)
        }
    }

    /// The showcase pictures of an open signal start with it open (there is no finger in the simulator).
    private static var shown: TrendSignal? {
        #if DEBUG
        switch Showcase.screen {
        case .trendsEnergyOpen: return .energy
        case .trendsStressOpen: return .stress
        default: return nil
        }
        #else
        return nil
        #endif
    }

    private func sections(_ page: TrendsEngine.Page) -> some View {
        VStack(alignment: .leading, spacing: 48) {
            TrendsRing(page: page, window: dependencies.trends.window, picked: $picked, onWindow: { dependencies.trends.setWindow($0) }, onLearn: learn)
                .padding(.top, 6)
            VStack(alignment: .leading, spacing: 14) {
                FuelHeading(String(localized: "trends.signals.title", defaultValue: "Your signals"))
                TrendsSignalsBlock(page: page, open: $open, onDays: { router.push(.trendSignal($0)) }, onLearn: learn) { router.openCheckin(card: $0) }
            }
            .id("trends.signals")
            TrendsPlanBlock(page: page, supplementRows: TrendsEngine.supplementRows(dependencies.supplements.supplements, window: page.window)).id("trends.plan")
            TrendsMealQualityBlock(page: page).id("trends.meals")
            TrendsFoodBlock(page: page).id("trends.food")
            YourDayCard(style: .tall, actions: HomeRows.dots(dependencies)).id("trends.day")
            TrendsWays(page: page)
        }
    }

    /// The way to a signal's "About" page: nil (the link is hidden) until the practice's explanation of it is loaded.
    private func learn(_ key: SignalAboutKey) -> (() -> Void)? {
        guard dependencies.signals.content(for: key.rawValue) != nil else { return nil }
        return { router.push(.signalAbout(key.rawValue)) }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 14) {
            FuelHeading(String(localized: "trends.empty.title", defaultValue: "Your trends start with a check-in"))
            Text(String(localized: "trends.empty.message", defaultValue: "Log how you feel and what you eat, and your days appear here."))
                .font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.muted)
                .fixedSize(horizontal: false, vertical: true)
            FuelButton(title: String(localized: "trends.empty.cta", defaultValue: "Start today's check-in")) { router.openCheckin() }
        }
        .padding(.top, 40)
    }
}

/// Home's cream melting into sage, with slow green glows (owner, 2026-12-22). Always light enough for the page's dark words.
struct TrendsGround: View {
    private struct Glow { let color: UInt32; let alpha: Double; let x: Double; let y: Double; let size: Double }

    private static let glows: [Glow] = [
        Glow(color: 0x8FCFA0, alpha: 0.42, x: 0.92, y: 0.2, size: 1.15),
        Glow(color: 0x6FC0A8, alpha: 0.38, x: 0.04, y: 0.52, size: 1.2),
        Glow(color: 0xB9D98A, alpha: 0.42, x: 0.86, y: 0.88, size: 1.25),
    ]
    private static let base: [Gradient.Stop] = [
        .init(color: HomeTheme.day.sheetTop, location: 0),
        .init(color: Color(hex: 0xEEF3E6), location: 0.22),
        .init(color: Color(hex: 0xDDEBDA), location: 0.6),
        .init(color: Color(hex: 0xD0E4D2), location: 1),
    ]

    @State private var drift = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        LinearGradient(stops: Self.base, startPoint: .top, endPoint: .bottom)
            .overlay {
                GeometryReader { geo in
                    ForEach(Self.glows.indices, id: \.self) { index in spot(index, in: geo.size) }
                }
            }
            .clipped()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 16).repeatForever(autoreverses: true)) { drift = true }
            }
    }

    private func spot(_ index: Int, in size: CGSize) -> some View {
        let glow = Self.glows[index]
        let way: CGFloat = index == 1 ? -1 : 1
        let move: CGFloat = (drift ? 0.06 : -0.05) * way
        let side: CGFloat = size.width * CGFloat(glow.size)
        return RadialGradient(colors: [Color(hex: glow.color, opacity: glow.alpha), Color(hex: glow.color, opacity: 0)], center: .center, startRadius: 0, endRadius: side / 2)
            .frame(width: side, height: side)
            .scaleEffect(drift ? 1.1 : 1)
            .position(x: size.width * (CGFloat(glow.x) + move), y: size.height * (CGFloat(glow.y) - move * 0.6))
    }
}

/// 14 hashed vertical bars on a fixed 0–100 scale with a ruler on the right (ScoreBarTrend.tsx).
struct ScoreBarTrend: View {
    let values: [Int?]
    let color: Color
    var height: CGFloat = 78
    private let marks: [Int] = [25, 50, 75, 100]

    var body: some View {
        HStack(alignment: .bottom, spacing: 6) {
            ZStack(alignment: .bottom) {
                ForEach(marks, id: \.self) { m in
                    Rectangle().fill(FAColor.separator.opacity(0.45)).frame(height: 1)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, CGFloat(m) / 100 * height)
                }
                HStack(alignment: .bottom, spacing: 2) {
                    ForEach(Array(values.enumerated()), id: \.offset) { _, v in
                        let empty = v == nil
                        let h: CGFloat = empty ? 3 : max(3, CGFloat(max(0, min(100, v ?? 0))) / 100 * height)
                        ZStack(alignment: .top) {
                            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                                .fill(empty ? AnyShapeStyle(FAColor.separator) : AnyShapeStyle(LinearGradient(colors: [color.shaded(0.35), color, color.shaded(-0.25)], startPoint: .top, endPoint: .bottom)))
                            if !empty {
                                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                                    .fill(ImagePaint(image: Image(uiImage: HatchTile.image(color: color, cell: 6, lineWidth: 1.5, opacity: 0.35))))
                                Rectangle().fill(Color.white.opacity(0.45)).frame(height: 1.5)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: h)
                        .opacity(empty ? 0.5 : 1)
                    }
                }
            }
            .frame(height: height)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(marks.reversed(), id: \.self) { m in
                    Text("\(m)").font(FATypography.sans(8, relativeTo: .caption2)).foregroundStyle(FAColor.inkMuted)
                    if m != 25 { Spacer(minLength: 0) }
                }
            }
            .frame(width: 24, height: height * 0.75, alignment: .top)
            .offset(y: -height * 0.25 + 4)
        }
        .accessibilityHidden(true)
    }
}
