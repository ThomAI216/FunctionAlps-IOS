import SwiftUI

/// "Practice it": the habits a read (or a video) goes with. A habit already in the member's actions says "Open"; one
/// that is not gets a small "+ Add" when the practice lets members add the card themselves (`member_can_add`, the
/// same write the action bank uses). A card the member can neither open nor add is simply not listed.
struct LibraryPracticeSection: View {
    enum Source: Equatable {
        case article(slug: String)
        case video(url: URL)
    }

    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    let source: Source
    /// On a colour field (the reader); else as plain rows on the sheet (the video page).
    var onDeep = false
    @State private var cards: [ActionCardRow] = []
    @State private var adding: String?
    @State private var addFailed = false

    private var items: [LibraryPracticeItem] {
        FoundationLibraryLogic.practiceItems(
            cards: cards, plan: dependencies.habits.plan,
            trackActions: FoundationLibraryLogic.trackActionRefs(days: dependencies.track.days, through: FoundationLibraryLogic.actionsThrough(status: dependencies.track.status)),
            locale: TodayFocus.locale()
        )
    }

    var body: some View {
        let shown = items
        Group {
            if !shown.isEmpty {
                if onDeep {
                    list(shown).fuelGroundCard(.green, radius: 36)
                } else {
                    list(shown)
                }
            }
        }
        .task(id: source) { await load() }
    }

    private func list(_ shown: [LibraryPracticeItem]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(String(localized: "library.practice.title", defaultValue: "Practice it"))
                .font(FATypography.display(26, relativeTo: .title2))
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 6)
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, item in
                if index > 0 { PlanRule(onDeep: onDeep) }
                row(item)
            }
            if addFailed {
                Text(String(localized: "library.practice.addFailed", defaultValue: "Couldn't add it. Try again."))
                    .font(FATypography.sans(15, relativeTo: .subheadline)).padding(.top, 6)
            }
        }
        .foregroundStyle(onDeep ? Color.white : HomeTheme.day.ink)
    }

    private func row(_ item: LibraryPracticeItem) -> some View {
        let accent: Color = onDeep ? .white : HomeTheme.day.green
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(FATypography.sans(16, .medium, relativeTo: .body)).multilineTextAlignment(.leading)
                Text(subtitle(item)).font(FATypography.sans(15, relativeTo: .subheadline)).opacity(onDeep ? 0.9 : 0.75)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            switch item.action {
            case .open(let target):
                Button { open(target) } label: {
                    Text(String(localized: "library.practice.open", defaultValue: "Open"))
                        .font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(accent)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "library.practice.openA11y", defaultValue: "Open \(item.title)"))
            case .add:
                Button { Task { await add(item) } } label: {
                    Text(adding == item.cardId ? String(localized: "state.saving", defaultValue: "Saving…") : String(localized: "library.practice.add", defaultValue: "+ Add"))
                        .font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(accent)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(adding != nil)
                .accessibilityLabel(String(localized: "library.practice.addA11y", defaultValue: "Add \(item.title) to your actions"))
            }
        }
        .padding(.vertical, 10)
    }

    private func subtitle(_ item: LibraryPracticeItem) -> String {
        let state: String
        switch item.action {
        case .open: state = String(localized: "library.practice.inActions", defaultValue: "in your actions")
        case .add: state = String(localized: "library.practice.notInActions", defaultValue: "not in your actions yet")
        }
        return [item.moment?.label, state].compactMap { $0 }.joined(separator: " · ")
    }

    private func open(_ target: LibraryHabitTarget) {
        switch target {
        case .habit(let id): router.push(.action(id))
        case .trackCard(let id, let face): router.push(.trackCard(id, face: face))
        }
    }

    private func add(_ item: LibraryPracticeItem) async {
        guard let card = cards.first(where: { $0.id == item.cardId }), adding == nil else { return }
        adding = item.cardId
        addFailed = false
        defer { adding = nil }
        await ensurePlan()
        let ok = await dependencies.habits.add(card: card, slot: card.defaultSlot.flatMap(HabitSlot.init(rawValue:)))
        addFailed = !ok
    }

    /// The member's plan, loaded when the screen is reached before Home has (a link, a restart on this tab).
    private func ensurePlan() async {
        guard dependencies.habits.plan == nil, let member = try? await dependencies.members.currentMember() else { return }
        await dependencies.habits.load(patientId: member.patientId, day: ISO8601.dayString(Date()))
    }

    private func load() async {
        await dependencies.habits.loadLadders()
        await ensurePlan()
        let all = dependencies.habits.ladderCards ?? []
        switch source {
        case .article(let slug): cards = FoundationLibraryLogic.cards(linkingArticle: slug, in: all)
        case .video(let url): cards = FoundationLibraryLogic.cards(linkingVideo: url, in: all)
        }
    }
}
