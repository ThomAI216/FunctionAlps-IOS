import SwiftUI

/// Track page: its cover with the title, the cream over it, "why this is in your plan" (priority tracks only), then the lessons as
/// a path. What is open and what is locked is `LibraryLogic`'s.
struct TrackView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    let slug: String
    @State private var track: TrackWithProgress?
    @State private var priority = false
    @State private var loaded = false

    var body: some View {
        CoverPage(cover: track.map { LibraryCovers.track($0) }, style: .sheet, backLabel: String(localized: "library.title", defaultValue: "Library")) {
            if let track { heading(track) }
        } content: {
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
        if t.state == .locked {
            LibraryPill(text: t.lockLabel ?? String(localized: "library.locked", defaultValue: "Locked"))
        }
        CoverPageTitle(eyebrow: eyebrow(t), title: t.title)
    }

    /// "Sleep · 6 lessons"; the path below says how far along.
    private func eyebrow(_ t: TrackWithProgress) -> String {
        let pillar: String = LibraryLogic.topicName(t.pillar) ?? (t.pillar.prefix(1).uppercased() + String(t.pillar.dropFirst()))
        let count = String(localized: "library.lessons.count", defaultValue: "\(t.total) lessons")
        return "\(pillar) · \(count)"
    }

    private func intro(_ t: TrackWithProgress) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            if !t.description.isEmpty {
                Text(t.description).font(FATypography.sans(16.5, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                    .lineSpacing(4)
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
        }
        .padding(.bottom, 14)
    }

    @ViewBuilder
    private func lessons(_ t: TrackWithProgress) -> some View {
        if t.lessons.isEmpty {
            Text(String(localized: "library.track.empty", defaultValue: "The lessons for this track are being written · check back soon."))
                .font(FATypography.sans(15, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity).padding(18)
        } else {
            TrackLessonPath(track: t) { router.libraryPath.append(.read($0.contentSlug)) }
        }
    }
}
