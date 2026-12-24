import SwiftUI

/// An article read in the conversation: its cover, then its words. It is counted as read the way the Library counts it.
struct OrbiReadPage: View {
    let model: OrbiModel
    let slug: String
    let title: String
    @State private var item: ReaderResult?
    @State private var phase: Phase = .loading
    @State private var patientId: String?
    @State private var done = false
    @State private var marking = false

    private enum Phase { case loading, ready, failed }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                cover
                Group {
                    switch phase {
                    case .loading: FALoadingState().padding(.top, 40)
                    case .failed:
                        FAErrorState(title: String(localized: "library.read.unavailable", defaultValue: "This article isn't available"), message: "") { Task { await load() } }
                    case .ready: if let item { words(item) }
                    }
                }
                .foregroundStyle(HomeTheme.day.ink)
                .padding(.horizontal, 22).padding(.top, 24).padding(.bottom, 120)
            }
        }
        .task(id: slug) { if phase != .ready { await load() } }
    }

    private var cover: some View {
        let minutes = LibraryReading.minutes(tagged: item?.article?.minutes, body: item?.locked == true ? nil : item?.bodyMd)
        return CoverCard(cover: item?.article.map(LibraryCovers.cover(for:)) ?? LibraryCovers.cover(slug: slug, title: title, topic: item?.pillar), place: CoverPlace(x: 0.66, y: 0.36, reach: 96), radius: 34, minHeight: 270) {
            OrbiPageTitle(line: PlanLogic.minutesLabel(minutes), title: item?.title ?? title).fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Its words

    private var today: Int? { FoundationLibraryLogic.currentDay(model.dependencies.track.status) }

    private func opensOn(_ item: ReaderResult) -> Int? {
        guard let article = item.article, article.isFoundationTrack else { return nil }
        return FoundationLibraryLogic.opensOn(article, today: today)
    }

    @ViewBuilder
    private func words(_ item: ReaderResult) -> some View {
        if let day = opensOn(item) {
            note(LibrarySoftLockCopy.body(day: day, today: today))
        } else if item.locked {
            note(item.lockReason == .membership
                ? String(localized: "library.read.lock.membership", defaultValue: "This one comes with an active membership. The lessons you already have in this track stay open to you.")
                : String(localized: "library.read.lock.programme", defaultValue: "This one opens as part of your program · your practitioner unlocks it."))
        } else if let text = item.bodyMd {
            if let card = item.card {
                ResourceCardReader(bodyMd: text, card: card)
            } else {
                ForEach(Array(LibraryMarkdown.parse(text).enumerated()), id: \.offset) { _, block in MarkdownBlockView(block: block, large: true) }
            }
            if item.article?.isFoundationTrack == true { mark(item) }
        } else {
            note(String(localized: "library.read.writing", defaultValue: "This article is being written · check back soon."))
        }
    }

    private func note(_ words: String) -> some View {
        Text(words).font(FATypography.sans(17, relativeTo: .body)).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func mark(_ item: ReaderResult) -> some View {
        if done {
            HStack(spacing: 8) {
                Image(systemName: "checkmark").font(.system(size: 15, weight: .semibold)).accessibilityHidden(true)
                Text(String(localized: "library.read.done", defaultValue: "Read")).font(FATypography.sans(16, .semibold, relativeTo: .body))
            }
            .padding(.top, 24)
        } else {
            FuelButton(title: String(localized: "library.markRead", defaultValue: "Mark as read"), busy: marking) { Task { await read(item) } }.padding(.top, 24)
        }
    }

    // MARK: Reading it

    private func load() async {
        phase = .loading
        let library = model.dependencies.library
        guard let member = try? await model.dependencies.members.currentMember(), let found = await library.reader(slug: slug, patientId: member.patientId) else {
            phase = .failed
            return
        }
        patientId = member.patientId
        item = found
        phase = .ready
        if found.article?.isFoundationTrack == true {
            done = (await library.readSlugs(patientId: member.patientId) ?? []).contains(slug)
        } else if found.kind == .resource, !found.locked {
            await library.recordResourceOpen(patientId: member.patientId, slug: slug)
        }
    }

    /// The day's own read also ticks the day.
    private func read(_ item: ReaderResult) async {
        guard let patientId, !marking, !done else { return }
        marking = true
        defer { marking = false }
        guard await model.dependencies.library.markRead(patientId: patientId, slug: slug, alreadyRead: false) else { return }
        done = true
        let track = model.dependencies.track
        if let day = item.article?.day, day == today, track.today?.readSlug == slug { await track.readOpened(day: day) }
    }
}
