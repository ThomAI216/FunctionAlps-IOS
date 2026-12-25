import SwiftUI

/// The day's drinks (owner, 2026-12-25, approved mockup B): one deep ground, the counters at the top right, one timeline with all the glasses and
/// what they do, the glasses large under it, and four buttons that know what one usually has at this hour.
struct DrinksPage: View {
    @Environment(AppDependencies.self) private var dependencies
    @State private var yesterday = false
    @State private var pour: DrinkOpening?
    @State private var chosen: String?

    private var service: DrinksService { dependencies.drinks }
    private var key: String { yesterday ? service.yesterdayKey : service.todayKey }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                DrinkDayReader(yesterday: yesterday) { timeline, drinks in
                    VStack(alignment: .leading, spacing: 0) {
                        head(drinks)
                        days.padding(.horizontal, 18).padding(.vertical, 12)
                        if service.days[key] == nil { absent } else { day(timeline) }
                        Color.clear.frame(height: 1).id(FuelSceneAnchor.bottom)
                    }
                    .padding(.bottom, FASpacing.navBarClearance)
                    .reportsUnderClock()
                    .steadyWidth()
                }
            }
            #if DEBUG
            .task { await Showcase.scrollScene(proxy) }
            #endif
        }
        .foregroundStyle(Color.white)
        .clockVeil(dark: true)
        .background { FuelGround(.drinks).ignoresSafeArea() }
        .toolbar(.hidden, for: .navigationBar)
        .fullScreenCover(item: $pour) { what in DrinkPourScreen(service: service, day: key, editing: what.editing, first: what.first) }
        .onChange(of: yesterday) { _, _ in chosen = nil }
        #if DEBUG
        .task { if ShowcaseDrinks.opensSheet { pour = DrinkOpening() } }
        .task { if let name = ShowcaseDrinks.touches { try? await Task.sleep(for: .seconds(2)); chosen = service.days[key]?.drinks.first { $0.key == name }?.id } }
        #endif
    }

    // MARK: The top

    private func head(_ drinks: [Drink]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            QuietBack(tint: .white)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .bottom, spacing: 12) {
                    title.fixedSize()
                    Spacer(minLength: 0)
                    counters(drinks)
                }
                VStack(alignment: .leading, spacing: 12) {
                    title
                    counters(drinks)
                }
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 18)
    }

    private var title: some View {
        Text(DrinkWords.title).font(FATypography.display(36, relativeTo: .largeTitle)).accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func counters(_ drinks: [Drink]) -> some View {
        if service.days[key] != nil { DrinkCounters(drinks: drinks, service: service) }
    }

    private var days: some View {
        HStack(spacing: 8) {
            FuelChip(title: DrinkWords.today, on: !yesterday, onDeep: true) { yesterday = false }
            FuelChip(title: DrinkWords.yesterday, on: yesterday, onDeep: true) { yesterday = true }
        }
    }

    // MARK: The day

    private func day(_ timeline: DrinkTimeline) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            DrinkTimelineView(timeline: timeline, service: service, empty: yesterday ? String(localized: "drinks.empty.yesterday", defaultValue: "Nothing noted yesterday") : DrinkWords.empty, chosen: $chosen,
                              onChange: { pour = DrinkOpening(editing: $0) }, onAgain: yesterday ? nil : { again($0) }, onRemove: { drink in Task { await service.remove(drink) } })
                .background(LinearGradient(colors: [Color.white.opacity(0.11), Color.white.opacity(0.06)], startPoint: .top, endPoint: .bottom), in: card)
                .overlay { card.strokeBorder(Color.white.opacity(0.18), lineWidth: 1).allowsHitTesting(false) }
                .padding(.horizontal, 12)
                // An open bubble lies over the glasses under the card.
                .zIndex(1)
            if !timeline.groups.isEmpty { DrinkStrip(timeline: timeline, service: service, chosen: $chosen).padding(.top, 14) }
            DrinkAddedLine(service: service).padding(.horizontal, 24).padding(.top, 6)
            DrinkButtonsRow(service: service) { pour = DrinkOpening(first: $0) }.padding(.horizontal, 12).padding(.top, 12)
            if let note = DrinkEffectWords.note(caffeine: !timeline.caffeine.isEmpty, alcohol: !timeline.alcohol.isEmpty) {
                DrinkEffectsNote(note: note, caffeine: !timeline.caffeine.isEmpty, alcohol: !timeline.alcohol.isEmpty).padding(.horizontal, 24).padding(.top, 12)
            }
        }
    }

    private var card: RoundedRectangle { RoundedRectangle(cornerRadius: 32, style: .continuous) }

    private func again(_ drink: Drink) {
        Task { await service.add([DrinkDraft(key: drink.key, label: drink.label, ml: drink.ml, servings: drink.servings)], day: service.todayKey) }
    }

    /// No day yet: it is being read, or it could not be.
    @ViewBuilder
    private var absent: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch service.phase {
            case .failed(let message): problem(message)
            case .unavailable: problem(AppError.notFound.userMessage)
            default:
                if let message = service.message {
                    problem(message)
                } else {
                    HStack(spacing: 10) {
                        ProgressView().tint(Color.white)
                        Text(String(localized: "drinks.loading", defaultValue: "Reading your drinks…")).font(FATypography.sans(16, relativeTo: .body))
                    }
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 24)
    }

    @ViewBuilder
    private func problem(_ message: String) -> some View {
        Text(String(localized: "drinks.failed", defaultValue: "I couldn't read your drinks")).font(FATypography.display(25, relativeTo: .title2))
        PlanWarning(text: message, onDeep: true)
        PlanPill(title: String(localized: "action.retry", defaultValue: "Try again"), filled: false, onDeep: true) {
            Task { if yesterday { await service.loadDay(key) } else { await service.load() } }
        }
        .frame(maxWidth: 200)
    }
}

/// What the drinks screen opens with: one that is changed, one from a button, or neither.
struct DrinkOpening: Identifiable {
    let id = UUID()
    var editing: Drink?
    var first: DrinkFavourite?
}
