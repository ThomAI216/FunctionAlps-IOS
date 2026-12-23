import SwiftUI

/// Track page: the title and progress on the colour field, then "why this is in your plan" (priority tracks only),
/// the continue button and the numbered lesson rows (done ✓ · now · open · locked).
struct TrackView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    let slug: String
    @State private var track: TrackWithProgress?
    @State private var priority = false
    @State private var loaded = false

    var body: some View {
        LibraryScene(look: LibraryTopicArt.look(for: track?.pillar), backLabel: String(localized: "library.title", defaultValue: "Library")) {
            if let track { LibraryHeroArt(kind: LibraryTopicArt.art(for: track.pillar).kind, alignment: .top) }
        } head: {
            if let track { heading(track) }
        } sheet: {
            if let track {
                intro(track)
                lessons(track)
            } else if loaded {
                FAErrorState(title: String(localized: "library.track.unavailable", defaultValue: "This track isn't available"), message: "", retryTitle: String(localized: "library.back", defaultValue: "Back to the library")) { dismiss() }
            } else {
                FALoadingState()
            }
        }
        // The title names this page for the next screen's back button.
        .navigationTitle(track?.title ?? "")
        .task(id: slug) { await load() }
    }

    private func load() async {
        defer { loaded = true }
        if let demo = LibraryDemo.tracks.first(where: { $0.slug == slug }) { track = demo; return }
        guard let member = try? await dependencies.members.currentMember(),
              let bundle = await dependencies.library.bundle(patientId: member.patientId) else { return }
        track = bundle.tracks.first { $0.slug == slug }
        priority = bundle.prioritySlugs.contains(slug)
    }

    @ViewBuilder
    private func heading(_ t: TrackWithProgress) -> some View {
        if let label = t.state == .locked ? (t.lockLabel ?? String(localized: "library.locked", defaultValue: "Locked")) : t.badge.label {
            LibraryPill(text: label)
        }
        LibraryHeroTitle(eyebrow: eyebrow(t), title: t.title)
        if t.state != .locked, t.total > 0 {
            LibraryHeroProgress(fraction: Double(t.pct) / 100).padding(.top, 10)
            Text(String(localized: "library.lessons.done", defaultValue: "\(t.done) of \(t.total)"))
                .font(FATypography.sans(15, relativeTo: .footnote))
        }
    }

    /// "Sleep · 6 lessons".
    private func eyebrow(_ t: TrackWithProgress) -> String {
        let pillar: String = t.pillar.prefix(1).uppercased() + String(t.pillar.dropFirst())
        let count = String(localized: "library.lessons.count", defaultValue: "\(t.total) lessons")
        return "\(pillar) · \(count)"
    }

    @ViewBuilder
    private func intro(_ t: TrackWithProgress) -> some View {
        let first = LibraryLogic.firstOpenIndex(t.lessons)
        let resume = t.lessons.isEmpty ? nil : t.lessons[min(first, t.lessons.count - 1)]
        VStack(alignment: .leading, spacing: 16) {
            if !t.description.isEmpty {
                Text(t.description).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if priority {
                VStack(alignment: .leading, spacing: 6) {
                    Text(String(localized: "library.why.kicker", defaultValue: "Why this is in your plan"))
                        .font(FATypography.display(26, relativeTo: .title2)).foregroundStyle(HomeTheme.day.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(String(localized: "library.why.body", defaultValue: "Your practitioner put this first for you · start here before the rest."))
                        .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            if t.state != .locked, t.total > 0, t.state != .completed, let resume {
                FuelButton(title: t.done > 0 ? String(localized: "library.continue.cta", defaultValue: "Continue · lesson \(first + 1) of \(t.total)") : String(localized: "library.start", defaultValue: "Start the track")) {
                    router.libraryPath.append(.read(resume.contentSlug))
                }
            }
        }
        .padding(.bottom, 8)
    }

    /// The WHOLE TRACK decides whether its rows carry a preview, not each row.
    private func lessons(_ t: TrackWithProgress) -> some View {
        let first = LibraryLogic.firstOpenIndex(t.lessons)
        let illustrated = t.lessons.contains { $0.coverURL != nil }
        return VStack(spacing: 0) {
            ForEach(Array(t.lessons.enumerated()), id: \.element.id) { i, l in
                let access: LessonAccess = t.state == .locked ? .locked : LibraryLogic.lessonAccess(index: i, first: first)
                Button { router.libraryPath.append(.read(l.contentSlug)) } label: {
                    VStack(spacing: 0) {
                        HStack(spacing: 14) {
                            Text(verbatim: "\(i + 1)").font(.system(size: 30, weight: .light)).monospacedDigit()
                                .foregroundStyle(access == .current ? HomeTheme.day.green : HomeTheme.day.muted)
                                .lineLimit(1).minimumScaleFactor(0.6)
                                .frame(width: 38, alignment: .leading)
                                .accessibilityHidden(true)
                            if illustrated { ArticleCoverSlot(pillar: t.pillar, trackCover: t.cover, coverURL: l.coverURL, width: 56, height: 44, radius: 10) }
                            Text(l.title).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            mark(access)
                        }
                        .frame(minHeight: 40)
                        .padding(.vertical, 12)
                        .opacity(access == .locked ? 0.55 : 1)
                        if i < t.lessons.count - 1 { PlanRule() }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(access == .locked)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(["\(i + 1)", l.title, accessLabel(access)].filter { !$0.isEmpty }.joined(separator: ". "))
                .accessibilityAddTraits(.isButton)
            }
            if t.lessons.isEmpty {
                Text(String(localized: "library.track.empty", defaultValue: "The lessons for this track are being written · check back soon."))
                    .font(FATypography.sans(15, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity).padding(18)
            }
        }
    }

    @ViewBuilder
    private func mark(_ access: LessonAccess) -> some View {
        switch access {
        case .done:
            Image(systemName: "checkmark.circle.fill").font(.system(size: 24)).foregroundStyle(HomeTheme.day.green)
        case .current:
            Text(accessLabel(access)).font(FATypography.sans(14, .semibold, relativeTo: .footnote)).foregroundStyle(Color.white)
                .padding(.horizontal, 14).padding(.vertical, 6)
                .background(HomeTheme.day.button, in: Capsule())
        case .open:
            PlanChevron()
        case .locked:
            PlanChevron(symbol: "lock.fill")
        }
    }

    private func accessLabel(_ a: LessonAccess) -> String {
        switch a {
        case .done: String(localized: "library.lesson.done", defaultValue: "Done")
        case .current: String(localized: "library.lesson.now", defaultValue: "Now")
        case .open: String(localized: "library.lesson.open", defaultValue: "Open")
        case .locked: ""
        }
    }
}
