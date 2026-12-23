import SwiftUI

/// What the page is showing. A track the member cannot read (withdrawn, not theirs, not approved) is `.missing`:
/// RLS answers with no row, never with a different error, so there is nothing more to say than "not available".
@MainActor
@Observable
final class PersonalTrackViewModel {
    enum Phase: Equatable {
        case loading
        case loaded(PersonalTrackPage)
        case missing
        case failed(String)
    }

    private(set) var phase: Phase = .loading
    /// Actions the member put off with "Later" on this page: local only, nothing is stored (an action is done when it is
    /// in the plan, and that is the member's own act).
    private(set) var deferred: Set<String> = []
    private let trackId: String
    private let messaging: MessagingService
    private let auth: AuthService
    private let library: LibraryService
    private let members: MemberService

    init(trackId: String, messaging: MessagingService, auth: AuthService, library: LibraryService, members: MemberService) {
        self.trackId = trackId
        self.messaging = messaging
        self.auth = auth
        self.library = library
        self.members = members
    }

    func load() async {
        do {
            if let page = try await messaging.personalTrackPage(id: trackId) {
                phase = .loaded(page)
            } else {
                phase = .missing
            }
        } catch {
            if case AppError.unauthorized = error { await auth.handleUnauthorized(); return }
            phase = .failed((error as? AppError)?.userMessage ?? String(localized: "error.generic", defaultValue: "Something went wrong. Please try again."))
        }
    }

    func retry() async {
        phase = .loading
        await load()
    }

    /// The member opened an article of the track: shown as opened at once (the reader writes the progress row).
    func markOpened(slug: String) {
        guard case .loaded(let page) = phase else { return }
        phase = .loaded(PersonalTrackPage(track: page.track, titles: page.titles, openedSlugs: page.openedSlugs.union([slug])))
    }

    /// "Done, next" on an article: the same progress row the reader writes (`recordResourceOpen`), shown at once.
    func markDone(slug: String) async {
        markOpened(slug: slug)
        guard let member = try? await members.currentMember() else { return }
        await library.recordResourceOpen(patientId: member.patientId, slug: slug)
    }

    func putOff(_ itemId: String) { deferred.insert(itemId) }
}

/// One personal mini track, as the practice's gift: a hero with the progress, the practitioner's note, then the path
/// (numbered steps on a line, only the current one open) closed by a check-in. A library item opens in the reader
/// (already unlocked for this member by the send); an action card opens on its card, where "Add to my plan" is.
/// The words are the practice's; the app adds the frame only.
struct PersonalTrackView: View {
    let trackId: String
    /// The practitioner's name when the caller knows it; otherwise the care team's first name, else "your practitioner".
    var practitionerName: String? = nil
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var model: PersonalTrackViewModel?
    /// The team's first member, when known: names the sender of the note and the check-in.
    @State private var teamFirstName: String?

    var body: some View {
        LibraryScene(look: .protein, backLabel: String(localized: "library.title", defaultValue: "Library"), heroHeight: 360) {
            LibraryHeroArt(kind: .mind, width: 270, height: 270)
        } head: {
            if let page {
                let progress = PersonalTrackLogic.progress(page.track, openedSlugs: page.openedSlugs, planCardIds: PlanAccess.cardIds(in: dependencies.habits.plan))
                let empty = page.track.items.isEmpty
                PersonalTrackHero(title: page.track.title, sentAt: page.track.createdAt, done: empty ? 0 : progress.done, total: empty ? 0 : progress.total)
            } else {
                LibraryHeroTitle(title: PathwayCopy.title)
            }
        } sheet: {
            content
        }
        .navigationTitle(PathwayCopy.title)
        .task {
            if model == nil {
                let m = PersonalTrackViewModel(trackId: trackId, messaging: dependencies.messaging, auth: dependencies.auth,
                                               library: dependencies.library, members: dependencies.members)
                model = m
                await m.load()
            }
        }
        .task { teamFirstName = await dependencies.messaging.careTeam().firstName }
        .task {
            // The plan says which actions are done; a link straight into the page may arrive before Home loaded it.
            if dependencies.habits.plan == nil, let member = try? await dependencies.members.currentMember() {
                await dependencies.habits.load(patientId: member.patientId, day: ISO8601.dayString(Date()))
            }
        }
        .refreshable { await model?.load() }
    }

    private var page: PersonalTrackPage? {
        if let model, case .loaded(let page) = model.phase { return page }
        return nil
    }

    private var who: PractitionerWords { PractitionerWords(name: practitionerName ?? teamFirstName) }

    @ViewBuilder
    private var content: some View {
        switch model?.phase ?? .loading {
        case .loading:
            FALoadingState()
        case .failed(let message):
            FAErrorState(title: String(localized: "personalTrack.error.title", defaultValue: "Couldn't load this track"), message: message) {
                Task { await model?.retry() }
            }
        case .missing:
            FAEmptyState(
                title: String(localized: "personalTrack.missing.title", defaultValue: "This track is not available"),
                message: String(localized: "personalTrack.missing.body", defaultValue: "Your practitioner may have changed it. Your Pathway keeps what is current.")
            )
        case .loaded(let page):
            let planIds = PlanAccess.cardIds(in: dependencies.habits.plan)
            let steps = PersonalTrackLogic.steps(page.track, openedSlugs: page.openedSlugs, planCardIds: planIds, deferred: model?.deferred ?? [])
            if steps.isEmpty {
                FAEmptyState(
                    title: String(localized: "personalTrack.empty.title", defaultValue: "Nothing in this track yet"),
                    message: String(localized: "personalTrack.empty.body", defaultValue: "When your practitioner adds something, it appears here.")
                )
            } else {
                if !page.track.intro.isEmpty { PractitionerNote(intro: page.track.intro, words: who) }
                if let current = steps.first(where: { $0.state == .current }) {
                    currentCard(current, page: page, steps: steps).padding(.top, page.track.intro.isEmpty ? 0 : 26)
                }
                path(page, steps: steps)
                footer
            }
        }
    }

    /// The step the member is on: the one drawn large, above the path.
    @ViewBuilder
    private func currentCard(_ step: PersonalTrackStep, page: PersonalTrackPage, steps: [PersonalTrackStep]) -> some View {
        switch step.kind {
        case .item(let item):
            CurrentItemCard(title: page.title(for: item), item: item,
                            primary: { open(item) },
                            secondary: secondary(for: step, item: item, steps: steps))
        case .checkIn:
            CheckInCard(words: who) { router.open(PersonalTrackLogic.messagesURL) }
        }
    }

    private func path(_ page: PersonalTrackPage, steps: [PersonalTrackStep]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            LibrarySectionHead(title: String(localized: "personalTrack.path", defaultValue: "Your path"))
            ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                PathStepRow(step: step, isLast: index == steps.count - 1) {
                    stepContent(step, page: page)
                }
            }
        }
        .padding(.top, 34)
    }

    @ViewBuilder
    private func stepContent(_ step: PersonalTrackStep, page: PersonalTrackPage) -> some View {
        let here = step.state == .current ? String(localized: "personalTrack.here", defaultValue: "you are here") : nil
        switch step.kind {
        case .item(let item):
            let kind = [kindLabel(item), here].compactMap { $0 }.joined(separator: " · ")
            CollapsedStepRow(title: page.title(for: item), kindLabel: kind, done: step.state == .done) { open(item) }
        case .checkIn:
            let kind = [String(localized: "personalTrack.checkin.kind", defaultValue: "Check-in"), here].compactMap { $0 }.joined(separator: " · ")
            CollapsedStepRow(title: who.checkInTitle, kindLabel: kind, done: false) {
                router.open(PersonalTrackLogic.messagesURL)
            }
        }
    }

    private func secondary(for step: PersonalTrackStep, item: PersonalTrackItem, steps: [PersonalTrackStep]) -> CurrentItemCard.Secondary? {
        switch item.kind {
        case .article(let slug):
            return .init(title: String(localized: "personalTrack.doneNext", defaultValue: "Done, next")) {
                if let model, case .loaded(let page) = model.phase, !PersonalTrackLogic.isOpened(item, openedSlugs: page.openedSlugs) {
                    router.libraryBadge = max(0, router.libraryBadge - 1)
                }
                Task { await model?.markDone(slug: slug) }
            }
        case .action:
            guard PersonalTrackLogic.canPutOff(step, in: steps, deferred: model?.deferred ?? []) else { return nil }
            return .init(title: String(localized: "personalTrack.later", defaultValue: "Later")) { model?.putOff(item.id) }
        }
    }

    private func kindLabel(_ item: PersonalTrackItem) -> String {
        if case .action = item.kind { return String(localized: "library.badge.action", defaultValue: "Action") }
        return String(localized: "library.badge.resource", defaultValue: "Resource")
    }

    private var footer: some View {
        VStack(spacing: 10) {
            Button { router.open(PersonalTrackLogic.messagesURL) } label: {
                Text(who.questionLine)
                    .font(FATypography.sans(16, .semibold, relativeTo: .body)).foregroundStyle(HomeTheme.day.green)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(HomeTheme.day.green.opacity(0.1), in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            Text(String(localized: "personalTrack.stays", defaultValue: "It stays in your Library under Your Pathway."))
                .font(FATypography.sans(15, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 24)
    }

    private func open(_ item: PersonalTrackItem) {
        switch item.kind {
        case .article(let slug):
            if let model, case .loaded(let page) = model.phase, !PersonalTrackLogic.isOpened(item, openedSlugs: page.openedSlugs) {
                router.libraryBadge = max(0, router.libraryBadge - 1)
                model.markOpened(slug: slug)
            }
            router.libraryPath.append(.read(slug))
        case .action(let cardId):
            // An action card is offered, never opened as an article: its card has "Add to my plan".
            router.libraryPath.append(.bankCard(cardId))
        }
    }
}

/// The words that name the practitioner, or "your practitioner" while the app does not know the name.
struct PractitionerWords: Equatable {
    var name: String?

    private var clean: String? {
        let n = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return n.isEmpty ? nil : n
    }

    /// "Anna" or "Your practitioner" (a heading).
    var noteName: String { clean ?? String(localized: "personalTrack.practitioner.cap", defaultValue: "Your practitioner") }
    var initials: String? { PersonalTrackLogic.initials(clean) }
    var checkInTitle: String {
        clean.map { String(localized: "personalTrack.checkin.title", defaultValue: "Tell \($0) what changed") }
            ?? String(localized: "personalTrack.checkin.title.generic", defaultValue: "Tell your practitioner what changed")
    }
    var writeButton: String {
        clean.map { String(localized: "personalTrack.write", defaultValue: "Write to \($0)") }
            ?? String(localized: "personalTrack.write.generic", defaultValue: "Write to your practitioner")
    }
    var questionLine: String {
        clean.map { String(localized: "personalTrack.question", defaultValue: "A question? Write to \($0)") }
            ?? String(localized: "personalTrack.question.generic", defaultValue: "A question? Write to your practitioner")
    }
    /// " by Anna" on the message card's eyebrow; nil when unknown.
    var madeBy: String? { clean }
}

extension PersonalTrackLogic {
    static let messagesURL = URL(string: "functionalps://messages")!
}
