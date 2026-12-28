import SwiftUI

/// "About <signal>" (owner, 2026-11-11; redrawn 2026-12-23): the practice's own explanation of one check-in signal or of the
/// Functional score, beside what the member's own days show. EVERY word of explanation is `signal_explanations` content
/// (rule 6); this view only lays it out. Reached from a Trends row, a signal's page, or the Functional score card.
/// States (rule 5): loading, failed with retry, empty (no approved content for this signal), loaded.
struct SignalAboutView: View {
    let key: String

    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var related: [LibraryArticle] = []

    private var about: SignalAboutKey? { SignalAboutKey(rawValue: key) }

    var body: some View {
        let signals = dependencies.signals
        ZStack {
            if let content = signals.content(for: key), let about {
                page(content, about: about)
            } else {
                waiting(signals)
            }
        }
        .background(HomeTheme.day.sheetTop.ignoresSafeArea())
        .foregroundStyle(HomeTheme.day.ink)
        .toolbar(.hidden, for: .navigationBar)
        .task { await signals.loadIfNeeded() }
        .task { await dependencies.trends.loadIfNeeded() }
        .task { await loadSupporting() }
    }

    // MARK: States

    private func waiting(_ signals: SignalContentService) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SignalAboutBack()
            if case .loaded = signals.phase {
                Text(about?.pageTitle ?? key.capitalized).font(FATypography.display(36, relativeTo: .largeTitle)).accessibilityAddTraits(.isHeader)
                FAEmptyState(title: String(localized: "signal.about.empty.title", defaultValue: "Nothing to read here yet"),
                             message: String(localized: "signal.about.empty.message", defaultValue: "Your practice has not published this explanation yet."))
            } else if case .failed(let message) = signals.phase {
                FAErrorState(title: String(localized: "signal.about.error", defaultValue: "Couldn't load this page"), message: message) {
                    Task { await signals.reload() }
                }
            } else {
                FALoadingState()
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: The page

    private func page(_ content: SignalExplanation.Content, about: SignalAboutKey) -> some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    SignalAboutHero(about: about, content: content, page: dependencies.trends.page)
                    sheet(content, about: about)
                        .padding(.horizontal, 20)
                        .padding(.top, 32)
                        .padding(.bottom, FASpacing.navBarClearance)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background {
                            UnevenRoundedRectangle(topLeadingRadius: 36, topTrailingRadius: 36, style: .continuous)
                                .fill(LinearGradient(colors: [HomeTheme.day.sheetTop, HomeTheme.day.sheetBottom], startPoint: .top, endPoint: .bottom))
                        }
                        .reportsUnderClock()
                        .padding(.top, -36)
                }
            }
            .ignoresSafeArea(edges: .top)
            #if DEBUG
            .task { await Showcase.scroll(proxy, to: "about.six", on: .signalAboutScoreSix, anchor: UnitPoint(x: 0.5, y: 0.08)) }
            .task { await Showcase.scroll(proxy, to: "about.reading", on: .signalAboutReading, anchor: UnitPoint(x: 0.5, y: 0.08)) }
            .task { await Showcase.scroll(proxy, to: "about.plate", on: .signalAboutEnergyBottom, anchor: UnitPoint(x: 0.5, y: 0.08)) }
            .task { await Showcase.scroll(proxy, to: Showcase.aboutPage.feels ? "about.feels" : "about.influences", on: .signalAboutEnergyMiddle, anchor: UnitPoint(x: 0.5, y: 0.08)) }
            .task { await Showcase.scroll(proxy, to: "about.connects", on: .signalAboutStressMiddle, anchor: UnitPoint(x: 0.5, y: 0.08)) }
            #endif
        }
        .clockVeil()
        .background(HomeTheme.day.sheetBottom.ignoresSafeArea())
    }

    private func sheet(_ content: SignalExplanation.Content, about: SignalAboutKey) -> some View {
        VStack(alignment: .leading, spacing: 40) {
            if about == .score { six.id("about.six") }
            if !content.feelsHigh.isEmpty || !content.feelsLow.isEmpty {
                section(String(localized: "signal.about.feels", defaultValue: "What it feels like")) { SignalFeels(about: about, content: content) }.id("about.feels")
            }
            if !content.influences.isEmpty { influences(content, about: about).id("about.influences") }
            if !content.connections.isEmpty { connects(content, about: about).id("about.connects") }
            if !content.plate.isEmpty {
                section(String(localized: "signal.about.plate.yours", defaultValue: "On your plate")) { SignalPlate(content: content) }.id("about.plate")
            }
            if !content.actions.isEmpty { actions(content) }
            if !related.isEmpty { reading.id("about.reading") }
            if !content.sources.isEmpty { SignalSources(sources: content.sources) }
            if let line = content.safetyLine {
                Text(line).font(FATypography.sans(14, relativeTo: .footnote)).lineSpacing(2).foregroundStyle(HomeTheme.day.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if about != .score { SignalOthersRow(about: about, published: published) { router.push($0) } }
        }
    }

    // MARK: The other pages

    private var six: some View {
        section(String(localized: "signal.about.six", defaultValue: "Your six signals")) {
            SignalSixGrid(page: dependencies.trends.page, published: published) { router.push($0) }
        }
    }

    private var published: Set<TrendSignal> {
        Set(TrendSignal.allCases.filter { dependencies.signals.content(for: $0.rawValue) != nil })
    }

    private func section<Part: View>(_ title: String, @ViewBuilder content: () -> Part) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            FuelHeading(title)
            content()
        }
    }

    private func influences(_ content: SignalExplanation.Content, about: SignalAboutKey) -> some View {
        section(String(localized: "signal.about.influences", defaultValue: "What influences it")) {
            if let intro = content.influencesIntro {
                Text(intro).font(FATypography.sans(16, relativeTo: .body)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
            }
            SignalInfluenceRail(cards: SignalInfluenceCard.cards(content.influences, on: about, page: dependencies.trends.page))
        }
    }

    private func connects(_ content: SignalExplanation.Content, about: SignalAboutKey) -> some View {
        section(String(localized: "signal.about.connects", defaultValue: "How it connects")) {
            SignalWebCard(web: SignalWeb.make(centre: about.rawValue, connections: content.connections), intro: content.connectionsIntro) {
                router.push(Route.signalAbout($0))
            }
        }
    }

    // MARK: Simple things to try

    private var bankCards: [ActionCardRow] {
        if case .loaded(let cards) = dependencies.habits.bank { return cards }
        return []
    }

    private func actions(_ content: SignalExplanation.Content) -> some View {
        section(String(localized: "signal.about.actions.simple", defaultValue: "Simple things to try")) {
            VStack(spacing: 18) {
                ForEach(Array(content.actions.enumerated()), id: \.offset) { _, action in row(action) }
            }
        }
    }

    private func row(_ action: SignalExplanation.Action) -> some View {
        let card = SignalActionMatch.card(for: action.habitHint, in: bankCards)
        let plan = dependencies.habits.plan
        let habit = card.flatMap { PlanAccess.habit(for: $0.id, in: plan) }
        let days = habit.flatMap { habit in plan.flatMap { SignalActionDays.of(habit, in: $0) } }
        return SignalActionRow(text: action.text, theme: SignalTheme(hint: action.habitHint), added: habit != nil, days: days) {
            // The matching card of the action bank (where the member adds it), else the bank itself — never an invented habit.
            router.push(card.map { Route.bankCard($0.id) } ?? Route.actionBank)
        }
    }

    // MARK: Related reading

    private var reading: some View {
        section(String(localized: "signal.about.related", defaultValue: "Related reading")) {
            VStack(spacing: 12) {
                ForEach(Array(zip(related, LibraryCovers.covers(for: related))), id: \.0.id) { article, cover in
                    NavigationLink(value: Route.read(article.slug)) {
                        SignalRelatedCard(article: article, cover: cover)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: Supporting reads (fail soft: a block without data is simply not shown)

    private func loadSupporting() async {
        await dependencies.habits.loadBank()
        guard let about, !SignalRelated.topics(for: about).isEmpty,
              let member = try? await dependencies.members.currentMember(),
              let list = await dependencies.library.articles(patientId: member.patientId) else { return }
        related = SignalRelated.articles(for: about, in: list)
    }
}
