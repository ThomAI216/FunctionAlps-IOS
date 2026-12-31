import SwiftUI

/// The reader: the read's cover with the title, melting into the cream where the article starts; the floating navbar
/// is replaced by the mark-done bar. Body is `body_md` from `member_library_get`.
struct ReaderView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    let slug: String
    @State private var item: ReaderResult?
    @State private var loaded = false
    @State private var isDemo = false
    @State private var marking = false
    @State private var done = false
    @State private var patientId: String?
    /// The library list and what the member has read — for "Read next" and the day lock of a Foundation Track read.
    @State private var articles: [LibraryArticle] = []
    @State private var readSlugs: Set<String> = []

    var body: some View {
        CoverPage(cover: cover, style: .melt, backLabel: backLabel, place: CoverPlace(x: 0.5, y: 0.29, reach: 132), height: 560,
                  bottom: isLesson || marksRead ? 130 : 48) {
            if let item { heading(item) }
        } content: {
            if !loaded {
                FALoadingState().padding(.top, 60)
            } else if let item {
                article(item)
            } else {
                FAErrorState(title: String(localized: "library.read.unavailable", defaultValue: "This article isn't available"), message: "", retryTitle: String(localized: "library.back", defaultValue: "Back to the library")) { dismiss() }
                    .padding(.top, 40)
            }
        }
        .overlay(alignment: .bottom) {
            if isLesson, let item, !item.locked { markDoneBar(item) }
            else if marksRead, let item { markReadBar(item) }
        }
        .toolbar(.hidden, for: .tabBar)
        .task(id: slug) { await load() }
    }

    private var backLabel: String? {
        router.tab == .library ? String(localized: "library.title", defaultValue: "Library") : nil
    }

    /// A lesson keeps its track's colours; a read on its own has the cover of the lists.
    private var cover: LibraryCover? {
        guard let item else { return nil }
        if let lesson = item.cover { return lesson }
        if let article = item.article { return LibraryCovers.cover(for: article) }
        return LibraryCovers.cover(slug: slug, title: item.title, topic: item.pillar)
    }

    /// The practice's reading time, else counted from the text (`LibraryReading`).
    private var minutes: Int? {
        LibraryReading.minutes(tagged: item?.article?.minutes, body: item?.locked == true ? nil : item?.bodyMd)
    }

    /// The hero's words: where this read sits, its title, and the track's progress for a lesson.
    @ViewBuilder
    private func heading(_ item: ReaderResult) -> some View {
        if isDemo {
            LibraryPill(text: String(localized: "library.samplePreview", defaultValue: "Sample preview"))
        }
        CoverPageTitle(eyebrow: heroEyebrow(item), title: item.title)
        if let track = item.track {
            LibraryHeroProgress(fraction: Double(track.index + (done ? 1 : 0)) / Double(max(1, track.total)))
                .padding(.top, 10)
                .animation(.easeInOut, value: done)
        }
    }

    private func heroEyebrow(_ item: ReaderResult) -> String {
        if foundationArticle != nil { return eyebrow(item) }
        let time = minutes.map { String(localized: "library.readTime", defaultValue: "\($0) min read") }
        return [subject(item), time].compactMap { $0 }.joined(separator: " · ")
    }

    private func subject(_ item: ReaderResult) -> String {
        if let track = item.track { return String(localized: "library.read.position", defaultValue: "\(track.title) · lesson \(track.index + 1) of \(track.total)") }
        if let card = item.card, !item.locked, item.bodyMd != nil, let kicker = ResourceCardReader.kicker(card) { return kicker }
        if item.supplement { return String(localized: "library.section.supplements", defaultValue: "Supplements") }
        return LibraryLogic.topicName(item.pillar) ?? (item.pillar.prefix(1).uppercased() + String(item.pillar.dropFirst()))
    }

    private var isLesson: Bool { item?.track != nil }

    // MARK: A Foundation Track read (Thomas, 2026-11-10): eyebrow, summary, Practice it, Read next, Mark as read

    private var foundationArticle: LibraryArticle? {
        guard let item, item.kind == .resource, let article = item.article, article.isFoundationTrack else { return nil }
        return article
    }

    private var today: Int? { FoundationLibraryLogic.currentDay(dependencies.track.status) }
    /// The day this read opens on while it is still to come for the member; nil when it is open.
    private var opensOn: Int? { foundationArticle.flatMap { FoundationLibraryLogic.opensOn($0, today: today) } }
    /// The mark-as-read bar: a Foundation Track read that is open and has its body.
    private var marksRead: Bool { foundationArticle != nil && opensOn == nil && item?.locked == false && item?.bodyMd != nil }

    private func load() async {
        defer { loaded = true }
        if slug.hasPrefix("demo-") { item = LibraryDemo.reader(slug: slug); isDemo = true; return }
        guard let member = try? await dependencies.members.currentMember() else {
            item = LibraryDemo.reader(slug: slug); isDemo = true; return
        }
        patientId = member.patientId
        item = await dependencies.library.reader(slug: slug, patientId: member.patientId)
        if let article = item?.article, article.isFoundationTrack {
            // A Foundation Track read counts as read when the member says so ("Mark as read"), not by opening it.
            articles = await dependencies.library.articles(patientId: member.patientId) ?? []
            readSlugs = await dependencies.library.readSlugs(patientId: member.patientId) ?? []
            done = readSlugs.contains(slug)
        } else if let item, item.kind == .resource, !item.locked {
            await dependencies.library.recordResourceOpen(patientId: member.patientId, slug: slug)
        }
    }

    /// "Mark as read": the read is recorded once; the day's own read also ticks the track's read for the day.
    private func markRead() async {
        guard let article = foundationArticle, let patientId, !isDemo, !marking, !done else { return }
        marking = true
        defer { marking = false }
        guard await dependencies.library.markRead(patientId: patientId, slug: slug, alreadyRead: readSlugs.contains(slug)) else { return }
        done = true
        readSlugs.insert(slug)
        if let day = article.day, day == today, dependencies.track.today?.readSlug == slug {
            await dependencies.track.readOpened(day: day)
        }
    }

    private func markDone() async {
        guard let item, let track = item.track, let patientId, !isDemo, !marking else { done = true; return }
        marking = true
        defer { marking = false }
        // `notCurrent` = an earlier lesson is still open — the honest sequence rule. The button stays.
        if await dependencies.library.completeLesson(patientId: patientId, trackSlug: track.slug, contentSlug: slug) == .ok { done = true }
    }

    // MARK: Article

    @ViewBuilder
    private func article(_ item: ReaderResult) -> some View {
        if let card = item.card, !item.locked, item.bodyMd != nil {
            ResourceCardReader(bodyMd: item.bodyMd ?? "", card: card)
        } else {
            if foundationArticle != nil, let summary = item.article?.summary, !summary.isEmpty, opensOn == nil {
                Text(summary).font(FATypography.display(24, relativeTo: .title3)).foregroundStyle(HomeTheme.day.ink)
                    .lineSpacing(4).fixedSize(horizontal: false, vertical: true).padding(.bottom, 20)
            }
            if let opensOn {
                // Never openable before its day (a link, a search result): the page only says when it opens.
                lockNote(title: LibraryDayCopy.status(.locked(opensOnDay: opensOn)), message: LibrarySoftLockCopy.body(day: opensOn, today: today))
            } else if item.locked || item.bodyMd == nil {
                lockNote(title: nil, message: lockCopy(item))
            } else if let md = item.bodyMd {
                ForEach(Array(LibraryMarkdown.pieces(LibraryMarkdown.parse(md)).enumerated()), id: \.offset) { _, piece in
                    switch piece {
                    case .block(let block): MarkdownBlockView(block: block, large: true)
                    case .pages(let pages): ArticleCarousel(pages: pages)
                    }
                }
            }
        }

        if marksRead, let article = foundationArticle {
            LibraryPracticeSection(source: .article(slug: article.slug), onDeep: true).padding(.top, 22)
            let next = FoundationLibraryLogic.readNext(after: article, articles: articles, today: today, readSlugs: readSlugs)
            if !next.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    LibrarySectionHead(title: String(localized: "library.readNext.title", defaultValue: "Read next"))
                    ForEach(Array(zip(next, LibraryCovers.covers(for: next))), id: \.0.id) { read, cover in
                        let line = [read.topic, read.minutes.map { String(localized: "library.minutes", defaultValue: "\($0) min") }].compactMap { $0 }.joined(separator: " · ")
                        LibraryArtRow(cover: cover, title: read.title, subtitle: line) { router.push(.read(read.slug)) }
                    }
                }
                .padding(.top, 34)
            }
        }

        if let pair = item.pair {
            VStack(alignment: .leading, spacing: 0) {
                LibrarySectionHead(title: String(localized: "library.pair.title", defaultValue: "Connected to this"))
                // Onto the stack the reader is on (Home, Profile or the Library), not always the Library's.
                LibraryArtRow(cover: LibraryCovers.cover(slug: pair.slug, title: pair.title, topic: item.pillar), title: pair.title,
                              subtitle: String(localized: "library.pair.kicker", defaultValue: "Go deeper")) { router.push(.read(pair.slug)) }
            }
            .padding(.top, 34)
        }
    }

    private func lockNote(title: String?, message: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "lock").font(.system(size: 20)).foregroundStyle(HomeTheme.day.muted).accessibilityHidden(true)
            if let title { Text(title).font(FATypography.display(24, relativeTo: .title2)).foregroundStyle(HomeTheme.day.ink) }
            Text(message).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.muted)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(.top, 36)
    }

    /// "Sleep · 4 min · Foundation Track · Day 4" for a Foundation Track read; the pillar alone for the rest.
    private func eyebrow(_ item: ReaderResult) -> String {
        guard let article = foundationArticle else { return item.pillar }
        var parts: [String] = []
        if let topic = article.topic { parts.append(topic) }
        if let minutes = article.minutes { parts.append(String(localized: "library.minutes", defaultValue: "\(minutes) min")) }
        parts.append(String(localized: "library.track.eyebrow", defaultValue: "Foundation Track"))
        if let day = article.day { parts.append(String(localized: "library.day.n", defaultValue: "Day \(day)")) }
        return parts.joined(separator: " · ")
    }

    private func lockCopy(_ item: ReaderResult) -> String {
        if !item.locked { return String(localized: "library.read.writing", defaultValue: "This article is being written · check back soon.") }
        return item.lockReason == .membership
            ? String(localized: "library.read.lock.membership", defaultValue: "This one comes with an active membership. The lessons you already have in this track stay open to you.")
            : String(localized: "library.read.lock.programme", defaultValue: "This one opens as part of your program · your practitioner unlocks it.")
    }

    // MARK: Mark-done bar (lessons only)

    private func markDoneBar(_ item: ReaderResult) -> some View {
        readerBar(
            title: done ? String(localized: "library.lesson.done", defaultValue: "Done")
                : marking ? String(localized: "state.saving", defaultValue: "Saving…") : String(localized: "library.markDone", defaultValue: "Mark as done"),
            note: done ? String(localized: "library.done.saved", defaultValue: "Nice · progress saved")
                : String(localized: "library.read.lesson", defaultValue: "Lesson \((item.track?.index ?? 0) + 1) of \(item.track?.total ?? 0)")
        ) { Task { await markDone() } }
    }

    /// One wide glass bar: the whole of it marks the read.
    private func readerBar(title: String, note: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(FATypography.sans(16, .medium, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                    if !note.isEmpty {
                        Text(note).font(FATypography.sans(15, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                    }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Image(systemName: done ? "checkmark.circle.fill" : "circle").font(.system(size: 34, weight: .light))
                    .foregroundStyle(done ? HomeTheme.day.green : HomeTheme.day.muted)
                    .accessibilityHidden(true)
            }
            .padding(.leading, 24).padding(.trailing, 16).padding(.vertical, 10)
            .frame(minHeight: 66)
            .background(.regularMaterial, in: Capsule())
            .overlay { Capsule().strokeBorder(Color.white.opacity(0.85), lineWidth: 1) }
            .shadow(color: .black.opacity(0.16), radius: 14, y: 8)
            .contentShape(Capsule())
            .opacity(marking ? 0.7 : 1)
        }
        .buttonStyle(.plain)
        .disabled(marking || done)
        .padding(.horizontal, 20).padding(.bottom, 14)
    }
}

extension ReaderView {
    /// "Mark as read" at the foot of a Foundation Track read: the same bar as a lesson's, with this read's words.
    fileprivate func markReadBar(_ item: ReaderResult) -> some View {
        readerBar(
            title: done ? String(localized: "library.read.done", defaultValue: "Read")
                : marking ? String(localized: "state.saving", defaultValue: "Saving…") : String(localized: "library.markRead", defaultValue: "Mark as read"),
            note: done ? String(localized: "library.done.saved", defaultValue: "Nice · progress saved")
                : (item.article?.minutes).map { String(localized: "library.readTime", defaultValue: "\($0) min read") } ?? ""
        ) { Task { await markRead() } }
    }
}

// MARK: - Markdown blocks, in the reader's type scale

struct MarkdownBlockView: View {
    let block: LibraryMarkdown.Block
    /// The reader's scale; the show's notes keep the compact one.
    var large = false
    private static let ink = Color(hex: 0x33332C)

    var body: some View {
        switch block {
        case .image(let src, let alt):
            ArticleFigure(src: src, alt: alt)
        case .heading(let level, let runs):
            let size: CGFloat = large ? (level == 1 ? 28 : level == 2 ? 26 : 20) : (level == 1 ? 20 : level == 2 ? 17 : 14.5)
            runsText(runs, size: size, color: FAColor.charcoal, serif: true)
                .lineSpacing(size * 0.25)
                .padding(.top, large ? 26 : 18).padding(.bottom, large ? 10 : 7)
        case .paragraph(let runs):
            runsText(runs, size: large ? 17.5 : 13.5, color: Self.ink).lineSpacing(large ? 8 : 6).padding(.bottom, large ? 16 : 12)
        case .bullets(let items):
            VStack(alignment: .leading, spacing: 7) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, runs in
                    HStack(alignment: .top, spacing: 9) {
                        Circle().fill(FAColor.forestSoft).frame(width: 5, height: 5).padding(.top, 8)
                        runsText(runs, size: large ? 17 : 13, color: Self.ink).lineSpacing(large ? 7 : 5)
                    }
                }
            }
            .padding(.bottom, 12)
        case .numbered(let items):
            VStack(alignment: .leading, spacing: 7) {
                ForEach(Array(items.enumerated()), id: \.offset) { i, runs in
                    HStack(alignment: .firstTextBaseline, spacing: 9) {
                        Text("\(i + 1).").font(FATypography.sans(large ? 16 : 12.5, .bold, relativeTo: .footnote)).foregroundStyle(FAColor.forestSoft).frame(minWidth: 16, alignment: .leading)
                        runsText(runs, size: large ? 17 : 13, color: Self.ink).lineSpacing(large ? 7 : 5)
                    }
                }
            }
            .padding(.bottom, 12)
        }
    }

    /// Inside a serif heading the runs stay serif; in prose, bold runs go charcoal.
    private func runsText(_ runs: [LibraryMarkdown.Run], size: CGFloat, color: Color, serif: Bool = false) -> Text {
        runs.reduce(Text("")) { acc, run in
            var t = Text(run.text)
            if serif {
                t = t.font(FATypography.display(size, relativeTo: .body)).foregroundColor(color)
            } else {
                t = t.font(FATypography.sans(size, run.bold ? .bold : .regular, relativeTo: .body)).foregroundColor(run.bold ? FAColor.charcoal : color)
            }
            if run.italic { t = t.italic() }
            return acc + t
        }
    }
}

/// A block-level article image (the infographics), full width, with its alt as a caption. Tap it
/// to open the full-size original in the zoomable viewer — the inline copy is a CDN-resized
/// version, so the page stays light and the detail is one tap away.
struct ArticleFigure: View {
    let src: String
    let alt: String
    @State private var inline: UIImage?
    @State private var failed = false
    @State private var expanded = false

    private var url: URL? { URL(string: src) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let inline {
                Button { expanded = true } label: {
                    Image(uiImage: inline)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 28, height: 28)
                                .background(Color.black.opacity(0.45), in: Circle())
                                .padding(8)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(alt.isEmpty ? String(localized: "reader.figure.expand", defaultValue: "Expand image") : alt)
                .accessibilityHint(String(localized: "reader.figure.hint", defaultValue: "Opens the image full screen; pinch to zoom"))
            } else if !failed {
                Rectangle().fill(Color(hex: 0x1A1A16, opacity: 0.05)).frame(height: 160)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay { ProgressView().tint(FAColor.forestSoft) }
            }
            if !alt.isEmpty, inline != nil || !failed {
                Text(alt).font(FATypography.sans(14, relativeTo: .caption)).foregroundStyle(FAColor.stone)
            }
        }
        .padding(.vertical, 8)
        .task(id: src) {
            // Inline: a 1600 px render (the originals are ~2 MB); the viewer fetches the original.
            guard let url else { failed = true; return }
            let thumb = LibraryLogic.storageThumbnail(url, width: 1600, height: 1600) ?? url
            if let image = await RemoteImageCache.shared.image(for: thumb, else: url) { inline = image } else { failed = true }
        }
        .fullScreenCover(isPresented: $expanded) {
            FullImageLoader(url: url, fallback: inline, caption: alt)
        }
    }
}

/// The viewer with the ORIGINAL asset: shows the inline copy at once, swaps in the full-resolution
/// original when it arrives, so zooming never waits on the network.
private struct FullImageLoader: View {
    let url: URL?
    let fallback: UIImage?
    let caption: String
    @State private var full: UIImage?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if let image = full ?? fallback {
                ImageViewer(image: image, caption: caption)
            } else {
                ZStack { Color.black.ignoresSafeArea(); ProgressView().tint(.white) }
                    .onTapGesture { dismiss() }
            }
        }
        .task {
            guard let url else { return }
            full = await RemoteImageCache.shared.image(for: url)
        }
    }
}
