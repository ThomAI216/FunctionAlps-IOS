import SwiftUI

/// The profile: a colour hero (name, care team), then on the cream sheet the access window, the functional trend,
/// the care plan, results and documents, the baseline, and the app's own pages.
struct ProfileView: View {
    @Environment(AppDependencies.self) private var dependencies
    @State private var model: ProfileViewModel?

    var body: some View {
        ZStack {
            if let model { ProfileScreen(model: model) }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            if model == nil {
                let m = ProfileViewModel(members: dependencies.members, auth: dependencies.auth, profile: dependencies.profile, backend: dependencies.backend)
                model = m
                await m.load()
            }
        }
    }
}

private struct ProfileScreen: View {
    @Bindable var model: ProfileViewModel
    @Environment(AppRouter.self) private var router
    @Environment(AppDependencies.self) private var dependencies
    @Environment(\.openURL) private var openURL
    /// Read again on every appearance, so the energy card follows a baseline just saved.
    @State private var fresh: Member?

    var body: some View {
        switch model.state {
        case .loading:
            FALoadingState().frame(maxWidth: .infinity, maxHeight: .infinity).fuelSheet()
        case .failed(let error):
            FAErrorState(title: String(localized: "profile.error.title", defaultValue: "Couldn't load your profile"), message: error.userMessage) {
                Task { await model.load() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).fuelSheet()
        case .empty:
            VStack(spacing: FASpacing.lg) {
                FAEmptyState(
                    title: String(localized: "home.notRegistered.title", defaultValue: "Almost there"),
                    message: String(localized: "home.notRegistered.message", defaultValue: "This account isn't linked to a FunctionAlps client profile yet. Finish onboarding on the FunctionAlps web app, then come back."),
                    systemImage: "person.crop.circle.badge.questionmark"
                )
                FAButton(title: String(localized: "profile.signOut", defaultValue: "Sign out"), style: .destructive, isLoading: model.isSigningOut) {
                    Task { await model.signOut() }
                }
            }
            .padding(FASpacing.lg)
            .frame(maxWidth: .infinity, maxHeight: .infinity).fuelSheet()
        case .loaded(let member):
            page(member)
        }
    }

    private func page(_ member: Member) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                hero(member)
                sheet(member)
                    .padding(.horizontal, 20)
                    .padding(.top, 24)
                    .padding(.bottom, FASpacing.navBarClearance)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background { FloatGround().clipShape(UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30, style: .continuous)) }
                    .reportsUnderClock()
                    .padding(.top, -30)
            }
        }
        #if DEBUG
        .defaultScrollAnchor(Showcase.anchor(0.78))
        #endif
        .ignoresSafeArea(edges: .top)
        .refreshable { await model.load() }
        .clockVeil()
        .background(HomeTheme.day.sheetTop.ignoresSafeArea())
        .task { fresh = try? await dependencies.members.currentMember() }
    }

    private func sheet(_ member: Member) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            accessStrip
            trendBlock
            carePlanPreview(member).padding(.top, 28)
            planDetails
            results.padding(.top, 12)
            energyCard(fresh ?? member).padding(.top, 12)
            links.padding(.top, 24)
        }
    }

    // MARK: Hero

    private func hero(_ member: Member) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Spacer()
                Button { router.profilePath.append(.settings) } label: {
                    Image(systemName: "gearshape").font(.system(size: 18, weight: .medium))
                        .frame(width: 44, height: 44)
                        .background(Color.white.opacity(0.16), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "profile.settingsRow", defaultValue: "Account & settings"))
            }
            // "client", never "patient" — D-18.
            Text(String(localized: "profile.client", defaultValue: "FunctionAlps client"))
                .font(FATypography.sans(16, relativeTo: .body))
                .padding(.top, 96)
            Text(member.firstName)
                .font(FATypography.display(58, relativeTo: .largeTitle))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if !model.careTeam.isEmpty {
                CareTeamCard(team: model.careTeam) { router.profilePath.append(.messages) }
                    .padding(.top, 14)
            }
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 20)
        .padding(.top, 56)
        .padding(.bottom, 56)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                FuelGround(.green)
                FineArt(.contour)
                    .mask(LinearGradient(colors: [.white, .white, .white.opacity(0.3)], startPoint: .top, endPoint: .bottom))
                    .allowsHitTesting(false)
            }
            .clipped()
            .stretchesOnPull()
        }
    }

    // MARK: Access window strip (windowed tiers only; nothing for a client)

    @ViewBuilder
    private var accessStrip: some View {
        if let c = model.countdown {
            let tint: Color = c.urgent ? FAColor.gold : HomeTheme.day.green
            let strip = HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(c.label).font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).foregroundStyle(tint)
                    Text(c.headline).font(FATypography.sans(16, .semibold, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                    Text(c.detail).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                if c.tier == .discovery { PlanChevron(symbol: "arrow.up.right") }
            }
            .profileRowLine()
            .contentShape(Rectangle())
            .padding(.bottom, 16)

            if c.tier == .discovery {
                Button { openURL(AccessCountdown.membersRequestURL) } label: { strip }.buttonStyle(.plain)
            } else {
                strip
            }
        }
    }

    // MARK: Functional trend

    private var trendBlock: some View {
        Button { router.tab = .trends } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(trendHeadline).font(FATypography.display(26, relativeTo: .title2)).foregroundStyle(HomeTheme.day.ink)
                        if model.scores?.composite.score != nil {
                            Text(String(localized: "profile.trend.caption", defaultValue: "Your functional score, last 14 days"))
                                .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if let score = model.scores?.composite.score {
                        Text("\(Int(score.rounded()))")
                            .font(.system(size: 46, weight: .light)).monospacedDigit().foregroundStyle(HomeTheme.day.ink)
                    }
                }
                TrendSparkline(series: model.scores?.crownSeries ?? [])
                    .frame(height: 64)
                    .padding(.top, 10)
                FuelFlow(spacing: 20) {
                    ForEach(pillarChips) { chip in
                        HStack(spacing: 7) {
                            Circle().fill(chip.dot).frame(width: 10, height: 10)
                            Text(chip.name).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                            Text(chip.arrow).font(FATypography.sans(16, .semibold, relativeTo: .body)).foregroundStyle(chip.arrowColor)
                        }
                    }
                }
                .padding(.top, 12)
                Text(String(localized: "profile.trend.open", defaultValue: "Open Health ›"))
                    .font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.green)
                    .frame(minHeight: 44)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var trendHeadline: String {
        guard let scores = model.scores, scores.composite.score != nil else {
            return String(localized: "profile.trend.none", defaultValue: "No trend yet · log a few days")
        }
        switch scores.trend {
        case .up: return String(localized: "profile.trend.word.up", defaultValue: "Trending up")
        case .down: return String(localized: "profile.trend.word.down", defaultValue: "Trending down")
        default: return String(localized: "profile.trend.word.flat", defaultValue: "Holding steady")
        }
    }

    private struct PillarChip: Identifiable {
        let name: String
        let arrow: String
        let arrowColor: Color
        let dot: Color
        var id: String { name }
    }

    /// `Energy ↑ · Sleep → · Digestion ↑` from the three pillar breakdowns' 14-day series.
    private var pillarChips: [PillarChip] {
        func arrow(_ series: [Double?]) -> (String, Color) {
            let values = series.compactMap { $0 }
            guard values.count >= 4 else { return ("→", HomeTheme.day.muted) }
            let half = values.count / 2
            let early = values.prefix(half).reduce(0, +) / Double(half)
            let late = values.suffix(values.count - half).reduce(0, +) / Double(values.count - half)
            if late - early >= 2 { return ("↑", HomeTheme.day.green) }
            if early - late >= 2 { return ("↓", FAColor.warning) }
            return ("→", HomeTheme.day.muted)
        }
        let flat: (String, Color) = ("→", HomeTheme.day.muted)
        let e = model.scores.map { arrow($0.vitality.series14d) } ?? flat
        let sl = model.scores.map { arrow($0.metabolic.series14d) } ?? flat
        let d = model.scores.map { arrow($0.gut.series14d) } ?? flat
        return [
            PillarChip(name: String(localized: "profile.chip.energy", defaultValue: "Energy"), arrow: e.0, arrowColor: e.1, dot: Color(hex: 0xEE9B0C)),
            PillarChip(name: String(localized: "profile.chip.sleep", defaultValue: "Sleep"), arrow: sl.0, arrowColor: sl.1, dot: Color(hex: 0x8B55D6)),
            PillarChip(name: String(localized: "profile.chip.digestion", defaultValue: "Digestion"), arrow: d.0, arrowColor: d.1, dot: Color(hex: 0x2F9466)),
        ]
    }

    // MARK: Care plan preview

    @ViewBuilder
    private func carePlanPreview(_ member: Member) -> some View {
        if let plan = model.plan {
            Button { router.profilePath.append(.carePlan) } label: { planCard(plan, member: member) }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
        } else {
            Text(model.planLoading
                 ? String(localized: "careplan.loading", defaultValue: "Loading your plan…")
                 : String(localized: "careplan.waiting", defaultValue: "Your personalised care plan appears here once your practitioner publishes it after your call."))
                .font(FATypography.sans(15, relativeTo: .body))
                .fixedSize(horizontal: false, vertical: true)
                .fuelGroundCard(.minerals, radius: 26)
        }
    }

    private func planCard(_ plan: CarePlan, member: Member) -> some View {
        let complaints = (member.profile?.currentComplaints ?? []).map(ComplaintLabels.label)
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            Text(String(localized: "profile.carePlan", defaultValue: "Your care plan"))
                .font(FATypography.sans(15, relativeTo: .subheadline))
            Text(plan.title).font(FATypography.display(26, relativeTo: .title2))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            Text(plan.practitioner + (plan.startDate.isEmpty ? "" : String(localized: "profile.carePlan.since", defaultValue: " · since \(plan.startDate)")))
                .font(FATypography.sans(15, relativeTo: .subheadline))
                .padding(.top, 6)
            if !complaints.isEmpty {
                Text(String(localized: "profile.carePlan.addressing", defaultValue: "Addressing"))
                    .font(FATypography.sans(15, .semibold, relativeTo: .subheadline))
                    .padding(.top, 14).padding(.bottom, 8)
                FuelFlow(spacing: 8) {
                    ForEach(complaints, id: \.self) { c in
                        Text(c)
                            .font(FATypography.sans(15, relativeTo: .subheadline))
                            .padding(.horizontal, 14).padding(.vertical, 7)
                            .background(Color.white.opacity(0.16), in: Capsule())
                            .overlay { Capsule().strokeBorder(Color.white.opacity(0.2), lineWidth: 1) }
                    }
                }
            }
            Spacer(minLength: 110)
            Text(String(localized: "profile.carePlan.open", defaultValue: "View full plan ›"))
                .font(FATypography.sans(15, .semibold, relativeTo: .subheadline))
        }
        .foregroundStyle(Color.white)
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: 300, alignment: .topLeading)
        .background {
            ZStack(alignment: .bottom) {
                FuelGround(.minerals)
                FineArt(.ridge)
                    .frame(height: 170)
                    .mask(LinearGradient(colors: [.white.opacity(0), .white, .white.opacity(0.45)], startPoint: .top, endPoint: .bottom))
                    .allowsHitTesting(false)
            }
        }
        .clipShape(shape)
        .contentShape(shape)
    }

    /// The plan's objectives and first tip, as lines under the card.
    @ViewBuilder
    private var planDetails: some View {
        if let plan = model.plan {
            let goals = Array(plan.goals.prefix(3))
            let tip = plan.sections.first(where: { $0.category == "Lifestyle" })?.items.first?.text ?? plan.sections.first?.items.first?.text
            VStack(alignment: .leading, spacing: 0) {
                if !goals.isEmpty {
                    Text(String(localized: "profile.carePlan.objectives", defaultValue: "Objectives"))
                        .font(FATypography.display(22, relativeTo: .title3)).foregroundStyle(HomeTheme.day.ink)
                        .padding(.top, 20)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(goals, id: \.self) { goal in
                        Text(goal)
                            .font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .profileRowLine()
                    }
                }
                if let tip {
                    Text(tip)
                        .font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.green)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, 12)
                }
            }
        }
    }

    // MARK: Results and baseline

    private var results: some View {
        HStack(alignment: .top, spacing: 12) {
            resultCard(
                title: String(localized: "profile.results.title", defaultValue: "Lab results"),
                hint: String(localized: "profile.results.sub", defaultValue: "Blood work and other tests, explained by your nutritionist once reviewed"),
                look: .night
            ) {
                FineArt(.range(0.42)).frame(height: 92).padding(.horizontal, 14).padding(.bottom, 22)
            } action: { router.profilePath.append(.labResults) }
            resultCard(
                title: String(localized: "profile.documents.title", defaultValue: "Documents"),
                hint: String(localized: "profile.documents.sub", defaultValue: "Reports, resources and invoices your care team shared with you"),
                look: .protein
            ) {
                FineArt(.sheets).frame(width: 164, height: 164).offset(x: 18, y: 14).frame(maxWidth: .infinity, alignment: .trailing)
            } action: { router.profilePath.append(.documents) }
        }
    }

    private func resultCard<Art: View>(title: String, hint: String, look: FuelGround.Look, @ViewBuilder art: () -> Art, action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        let drawing = art()
        return Button(action: action) {
            Text(title)
                .font(FATypography.sans(16, .medium, relativeTo: .body)).foregroundStyle(Color.white)
                .multilineTextAlignment(.leading)
                .padding(20)
                .frame(maxWidth: .infinity, minHeight: 178, alignment: .topLeading)
                .background {
                    ZStack(alignment: .bottom) {
                        FuelGround(look)
                        drawing.allowsHitTesting(false)
                    }
                }
                .clipShape(shape)
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityHint(hint)
    }

    /// The daily energy is the server's (`tdee_kcal`), rounded as the baseline page rounds it.
    private func energyCard(_ member: Member) -> some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        let kcal: Int? = member.profile?.tdeeKcal.map(BaselineLogic.roundToNearest50)
        let subtitle = String(localized: "profile.baseline.sub", defaultValue: "Age, height, weight and activity. Updating them re-estimates your daily energy")
        return Button { router.profilePath.append(.baseline) } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(String(localized: "profile.baseline.title", defaultValue: "Baseline & energy compass"))
                    .font(FATypography.sans(16, .medium, relativeTo: .body))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.trailing, 110)
                Spacer(minLength: 24)
                if let kcal {
                    Text("~\(kcal.formatted())").font(.system(size: 46, weight: .light)).monospacedDigit()
                    Text(String(localized: "profile.energy.unit", defaultValue: "kcal a day, from your baseline"))
                        .font(FATypography.sans(15, relativeTo: .subheadline))
                } else {
                    Text(subtitle)
                        .font(FATypography.sans(15, relativeTo: .subheadline))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.trailing, 110)
                }
            }
            .foregroundStyle(Color.white)
            .multilineTextAlignment(.leading)
            .padding(20)
            .frame(maxWidth: .infinity, minHeight: 176, alignment: .topLeading)
            .background {
                ZStack(alignment: .topTrailing) {
                    FuelGround(.kcal)
                    FineArt(.bloom).frame(width: 196, height: 196).offset(x: 46, y: -8).allowsHitTesting(false)
                }
            }
            .clipShape(shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(subtitle)
    }

    // MARK: Rows

    private var links: some View {
        VStack(spacing: 0) {
            if CoachFeature.isOpenForMember {
                ProfileRow(title: String(localized: "orbi.knows.title", defaultValue: "What Orbi knows"),
                           sub: String(localized: "orbi.knows.sub", defaultValue: "By day, week, month and in general. Yours to correct or delete")) { router.profilePath.append(.orbiKnows) }
            }
            ProfileRow(title: String(localized: "drinks.habits.title", defaultValue: "What I drink"),
                       sub: String(localized: "drinks.habits.sub", defaultValue: "Alcohol and caffeine, or not: the drinks pages follow it")) { router.profilePath.append(.drinkHabits) }
            ProfileRow(
                title: String(localized: "profile.learn.title", defaultValue: "How this app works"),
                sub: String(localized: "profile.learn.sub.films", defaultValue: "Every screen explained, and the short films to see again")
            ) { router.profilePath.append(.guide) }
            ProfileRow(
                title: String(localized: "profile.feedback.title", defaultValue: "Tell us about the app"),
                sub: String(localized: "profile.feedback.sub", defaultValue: "What is confusing, slow or missing. It helps us a lot, and it goes to the team, not your nutritionist")
            ) { router.profilePath.append(.feedback) }
            ProfileRow(title: String(localized: "settings.help", defaultValue: "Help & FAQ"), last: true) { router.profilePath.append(.help) }
        }
    }
}

/// The 14-day composite series as one line with its end dot (dashes when empty).
private struct TrendSparkline: View {
    let series: [Int?]

    var body: some View {
        GeometryReader { geo in
            let pts = points(in: geo.size)
            ZStack {
                if pts.count >= 2 {
                    Path { p in
                        p.move(to: pts[0])
                        for pt in pts.dropFirst() { p.addLine(to: pt) }
                    }
                    .stroke(HomeTheme.day.green, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    .shadow(color: HomeTheme.day.green.opacity(0.22), radius: 6, y: 6)
                    Circle().fill(HomeTheme.day.green).frame(width: 10, height: 10).position(pts[pts.count - 1])
                } else {
                    Path { p in
                        p.move(to: CGPoint(x: 2, y: geo.size.height * 0.6))
                        p.addLine(to: CGPoint(x: geo.size.width - 2, y: geo.size.height * 0.6))
                    }
                    .stroke(HomeTheme.day.green.opacity(0.2), style: StrokeStyle(lineWidth: 2, dash: [4, 4]))
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func points(in size: CGSize) -> [CGPoint] {
        let values = series.compactMap { $0 }
        guard values.count >= 2 else { return [] }
        let lo = Double(values.min() ?? 0), hi = Double(values.max() ?? 100)
        let span = max(1, hi - lo)
        return values.enumerated().map { i, v in
            let x = 5 + CGFloat(i) / CGFloat(values.count - 1) * (size.width - 10)
            let y = 6 + (1 - CGFloat((Double(v) - lo) / span)) * (size.height - 12)
            return CGPoint(x: x, y: y)
        }
    }
}
