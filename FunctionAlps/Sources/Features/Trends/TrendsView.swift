import SwiftUI

/// The Trends tab (approved pictures, 2026-12-23): Home's ring and Home's signal cards on the page's own ground, navy that turns light.
/// Top to bottom: the functional score with its curve and the tide behind it (its name is the page's title, owner, 2026-12-23), the way to
/// its explanation and close under it the six signals (a tap opens one in place), the plan, today's meals as on Food with the three food scores, what they ate
/// and how they felt, and the ways on (order: owner, 2026-12-24). Every number is a count, an average or a plain read-back of the member's own logs (`TrendsEngine`);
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
    /// The targets the meals are read against. The member is kept by the app: no read of its own.
    @State private var profile: MemberProfile?
    @State private var capture = MealCaptureCoordinator()

    var body: some View {
        ground
            // Outside the ground: the camera and what follows it keep their own look.
            .mealCaptureHost(capture) {
                Task { await dependencies.trends.load(refresh: true) }
                Task { await dependencies.unlocks.refresh(force: true) }   // the first meal opens Food
            }
            .task { profile = try? await dependencies.members.currentMember().profile }
    }

    private var ground: some View {
        let trends = dependencies.trends
        return ZStack { content(trends) }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { Color(hex: LivingPage.trends.deepTone).ignoresSafeArea() }
            .foregroundStyle(LivingPage.trends.ink)
            .stands(on: .trends)
            .toolbar(.hidden, for: .navigationBar)
            .task { await trends.loadIfNeeded() }
            .task { await dependencies.signals.loadIfNeeded() }
            .task { await dependencies.supplements.load() }   // the plan's ticks: the same shared read
            // Written while the page stands there (Orbi over it, a meal just read): the day's card and the rest read again.
            .onChange(of: dependencies.freshness.homeVersion) { _, version in
                guard router.tab == .trends, let seen, seen != version else { return }
                self.seen = version
                Task { await trends.load(refresh: true) }
            }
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
            FALoadingState().livingGround(.trends)
        case .failed(let message):
            FAErrorState(title: String(localized: "trends.error.load", defaultValue: "Couldn't load your trends"), message: message) {
                Task { await trends.load() }
            }
            .livingGround(.trends)
        case .empty:
            FAErrorState(title: String(localized: "trends.error.load", defaultValue: "Couldn't load your trends"),
                         message: String(localized: "home.notRegistered.message", defaultValue: "This account isn't linked to a FunctionAlps client profile yet. Finish onboarding on the FunctionAlps web app, then come back."),
                         retryTitle: nil, retry: nil)
                .livingGround(.trends)
        case .loaded:
            if let page = trends.page { loaded(page, trends: trends) }
        }
    }

    private func loaded(_ page: TrendsEngine.Page, trends: TrendsService) -> some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    title
                    if page.hasAnyLog {
                        sections(page)
                    } else {
                        emptyState
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .padding(.bottom, FASpacing.navBarClearance)
                .reportsUnderClock()
                .steadyWidth().environment(\.pageScroll, proxy)
                .livingGround(.trends)
            }
            .clockVeil(on: .trends)
            .refreshable { await trends.load(refresh: true) }
            #if DEBUG
            .task { await Showcase.scroll(proxy, to: "trends.signals", on: .trendsMiddle) }
            .task { await Showcase.scroll(proxy, to: "trends.plan", on: .trendsSupplements) }
            .task { await Showcase.scroll(proxy, to: "trends.food", on: .trendsBottom) }
            .task { await Showcase.scroll(proxy, to: "trends.ways", on: .trendsEnd, anchor: .bottom) }
            .task { await Showcase.scroll(proxy, to: "trends.row.stress", on: .trendsStressOpen) }
            .task { await Showcase.scroll(proxy, to: Self.shownRow, on: .trendsEnergyOpen) }
            #endif
        }
        .onAppear {
            guard !hasOpened else { return }
            hasOpened = true
            open = Self.shown ?? TrendsEngine.fallen(page.seriesBySignal)
        }
    }

    /// What the ring shows, its name alone (owner, 2026-12-24): white on the darkest part of the page.
    private var title: some View {
        Text(picked.map(SignalText.title) ?? String(localized: "trends.score.name", defaultValue: "Functional Score"))
            .font(FATypography.display(36, relativeTo: .largeTitle))
            .contentTransition(.opacity)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.trailing, 56)   // the profile orb
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, 8)
    }

    #if DEBUG
    /// Where a picture of an open signal looks: at the row of its card.
    private static var shownRow: String {
        switch shown {
        case .digestion, .mood: "trends.row.mood"
        case .stress: "trends.row.stress"
        default: "trends.signals"
        }
    }
    #endif

    /// The showcase pictures of an open signal start with it open (there is no finger in the simulator).
    private static var shown: TrendSignal? {
        #if DEBUG
        switch Showcase.screen {
        // Another one with `-FAPage sleep`.
        case .trendsEnergyOpen: return Showcase.nutritionPage.flatMap(TrendSignal.init(rawValue:)) ?? .energy
        case .trendsStressOpen: return .stress
        default: return nil
        }
        #else
        return nil
        #endif
    }

    private func sections(_ page: TrendsEngine.Page) -> some View {
        VStack(alignment: .leading, spacing: 44) {
            VStack(alignment: .leading, spacing: 14) {
                TrendsRing(page: page, window: dependencies.trends.window, picked: $picked, onWindow: { dependencies.trends.setWindow($0) },
                           onCheckin: { router.openCheckin(card: $0) }, onLearn: learn)
                signals(page).id("trends.signals")
            }
            TrendsPlanBlock(page: page, supplementRows: TrendsEngine.supplementRows(dependencies.supplements.supplements, window: page.window)).id("trends.plan")
            VStack(alignment: .leading, spacing: 14) {
                FoodDayCard(meals: page.mealsToday, profile: profile) { capture.openScan() }
                TrendsMealQualityBlock(page: page)
            }
            .id("trends.meals")
            TrendsFoodBlock(page: page, profile: profile).id("trends.food")
            TrendsWays(page: page).id("trends.ways")
        }
    }

    /// Close under the way to the explanation, without a title (owner, 2026-12-24): only VoiceOver has one, to jump to.
    private func signals(_ page: TrendsEngine.Page) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(String(localized: "trends.signals.title", defaultValue: "Your signals"))
                .accessibilityAddTraits(.isHeader)
            TrendsSignalsBlock(page: page, window: dependencies.trends.window, open: $open, onWindow: { dependencies.trends.setWindow($0) },
                               onDays: { router.push(.trendSignal($0)) }, onLearn: learn) { router.openCheckin(card: $0) }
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
                .font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(LivingPage.trends.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 8)
            FuelButton(title: String(localized: "trends.empty.cta", defaultValue: "Start today's check-in"), onDeep: true) { router.openCheckin() }
        }
        .padding(.top, 40)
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
