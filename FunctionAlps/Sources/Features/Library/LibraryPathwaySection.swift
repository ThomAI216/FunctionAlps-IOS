import SwiftUI

/// Whatever the practice prescribed: personal tracks, what it sent, its priority tracks.
struct LibraryPathwaySection: View {
    let model: LibraryViewModel
    let onTrack: (TrackWithProgress) -> Void
    @Environment(AppRouter.self) private var router

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            LibrarySectionHead(title: PathwayCopy.title, note: PathwayCopy.eyebrow)
                .padding(.bottom, -12)
            ForEach(model.personal) { track in
                PersonalTrackCard(track: track, unopened: PersonalTrackLogic.unopened(track, openedSlugs: model.openedSlugs).count) {
                    router.libraryPath.append(.personalTrack(track.id))
                }
            }
            if !model.sent.isEmpty {
                SentTrackCard(items: model.sent) { router.libraryPath.append(.sentTrack) }
            }
            // The priority tracks the member has started are the cards below, outside the veil.
            let waiting = model.priority.filter { $0.state != .inProgress }
            if !waiting.isEmpty, let access = model.bundle?.access {
                Veiled(open: access.tracks) {
                    VStack(spacing: 12) {
                        ForEach(waiting) { track in LibraryTrackCard(track: track) { onTrack(track) } }
                    }
                }
            }
            ForEach(model.continuing) { track in LibraryTrackCard(track: track) { onTrack(track) } }
        }
        .padding(.bottom, 36)
    }
}

/// A priority track: its name, where the member stands, a white progress line.
struct LibraryTrackCard: View {
    let track: TrackWithProgress
    let onPress: () -> Void

    var body: some View {
        let locked = track.state == .locked
        let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)
        Button(action: onPress) {
            VStack(alignment: .leading, spacing: 6) {
                if let label = locked ? (track.lockLabel ?? String(localized: "library.locked", defaultValue: "Locked")) : track.badge.label {
                    LibraryPill(text: label)
                }
                Text(track.title).font(FATypography.display(22, relativeTo: .title3))
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Text(line).font(FATypography.sans(15, relativeTo: .subheadline)).opacity(0.92)
                    .multilineTextAlignment(.leading)
                if !locked, track.total > 0 {
                    LibraryHeroProgress(fraction: Double(track.pct) / 100).frame(maxWidth: 170).padding(.top, 6)
                }
            }
            .foregroundStyle(Color.white)
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack(alignment: .bottomTrailing) {
                    FuelGround(LibraryTopicArt.look(for: track.pillar))
                    FineArt(LibraryTopicArt.art(for: track.pillar).kind).frame(width: 150, height: 70).opacity(0.6)
                }
            }
            .clipShape(shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .disabled(locked)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(locked ? "\(track.title) · \(track.lockLabel ?? "locked")" : "\(track.title). \(line)")
        .accessibilityAddTraits(.isButton)
    }

    /// "Lesson 3 of 6 · resume" once started, else how many lessons.
    private var line: String {
        guard track.state == .inProgress else {
            return String(localized: "library.lessons.count", defaultValue: "\(track.total) lessons")
        }
        let next = track.lessons.first { !$0.done }?.title ?? String(localized: "library.reviewTrack", defaultValue: "Review the track")
        let position = String(localized: "library.resume", defaultValue: "Lesson \(min(track.done + 1, track.total)) of \(track.total) · resume")
        return "\(next)\n\(position)"
    }
}
