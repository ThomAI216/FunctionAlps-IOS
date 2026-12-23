import SwiftUI

/// Whatever the practice prescribed: personal tracks, what it sent, its priority tracks.
struct LibraryPathwaySection: View {
    let model: LibraryViewModel
    let onTrack: (TrackWithProgress) -> Void
    @Environment(AppRouter.self) private var router

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            LibrarySectionHead(title: String(localized: "library.tracks.title", defaultValue: "Your tracks"), note: PathwayCopy.eyebrow, page: .library)
            ForEach(model.personal) { track in
                PersonalTrackCard(track: track, unopened: PersonalTrackLogic.unopened(track, openedSlugs: model.openedSlugs).count) {
                    router.libraryPath.append(.personalTrack(track.id))
                }
                .padding(.horizontal, -4)
            }
            if !model.sent.isEmpty {
                SentTrackCard(items: model.sent) { router.libraryPath.append(.sentTrack) }.padding(.horizontal, -4)
            }
            // The priority tracks the member has started are the cards below, outside the veil.
            let waiting = model.priority.filter { $0.state != .inProgress }
            if !waiting.isEmpty, let access = model.bundle?.access {
                Veiled(open: access.tracks) {
                    VStack(spacing: 12) {
                        ForEach(waiting) { track in LibraryTrackCard(track: track) { onTrack(track) } }
                    }
                }
                .padding(.horizontal, -4)
            }
            ForEach(model.continuing) { track in LibraryTrackCard(track: track) { onTrack(track) }.padding(.horizontal, -4) }
        }
        .padding(.bottom, 40)
    }
}

/// A priority track: its cover, its name, where the member stands.
struct LibraryTrackCard: View {
    let track: TrackWithProgress
    let onPress: () -> Void

    var body: some View {
        let locked = track.state == .locked
        LibraryWideCover(cover: LibraryCovers.track(track), title: track.title, line: line,
                         pill: locked ? (track.lockLabel ?? String(localized: "library.locked", defaultValue: "Locked")) : nil,
                         progress: track.state == .inProgress ? Double(track.pct) / 100 : nil, locked: locked, onPress: onPress)
    }

    /// "Lesson 3 of 5" once started, "Read" at the end, else how many lessons.
    private var line: String {
        switch track.state {
        case .inProgress: String(localized: "library.read.lesson", defaultValue: "Lesson \(min(track.done + 1, track.total)) of \(track.total)")
        case .completed: String(localized: "library.lesson.done", defaultValue: "Done")
        case .new, .locked: String(localized: "library.lessons.count", defaultValue: "\(track.total) lessons")
        }
    }
}

/// A track as a wide cover: the drawing at the upper right, the words at the lower left, a white line for how far along.
struct LibraryWideCover: View {
    let cover: LibraryCover
    let title: String
    let line: String
    /// A few words of the practice's own, under the title.
    var note: String? = nil
    var pill: String? = nil
    var progress: Double? = nil
    var locked = false
    let onPress: () -> Void

    var body: some View {
        Button(action: onPress) {
            CoverCard(cover: cover, place: Self.place(cover.art), fade: .track, radius: 32, minHeight: 176) { words }
        }
        .buttonStyle(.plain)
        .disabled(locked)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([title, note, line, pill].compactMap { $0 }.joined(separator: ". "))
        .accessibilityAddTraits(.isButton)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 5) {
            if let pill {
                HStack(spacing: 6) {
                    if locked { Image(systemName: "lock.fill").font(.system(size: 12)) }
                    LibraryPill(text: pill)
                }
                Spacer(minLength: 20)
            }
            Text(title).font(FATypography.display(25, relativeTo: .title2))
                .frame(maxWidth: 250, alignment: .leading)
            if let note { Text(note).font(FATypography.sans(15, relativeTo: .subheadline)).lineLimit(3) }
            Text(line).font(FATypography.sans(14, relativeTo: .footnote))
            if let progress { LibraryHeroProgress(fraction: progress).frame(maxWidth: 150).padding(.top, 5) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The wide drawings run across the card; the round ones keep to the corner.
    private static func place(_ art: CoverArtKind) -> CoverPlace {
        switch art {
        case .sleep, .stress, .movement: CoverPlace(x: 0.74, y: 0.42, reach: 112)
        case .descent, .fading, .horizon, .steps, .broken, .night: CoverPlace(x: 0.7, y: 0.4, reach: 62)
        default: CoverPlace(x: 0.8, y: 0.37, reach: 58)
        }
    }
}
