import SwiftUI

/// The lessons of a track as a path: the ones done with their covers and a tick, the one of now as a large card, the ones after
/// still pale. Which is which comes from `LibraryLogic.lessonAccess`; this only draws it.
struct TrackLessonPath: View {
    let track: TrackWithProgress
    let onOpen: (TrackLesson) -> Void

    var body: some View {
        let first = LibraryLogic.firstOpenIndex(track.lessons)
        let covers = LibraryCovers.lessons(of: track)
        VStack(spacing: 0) {
            ForEach(Array(track.lessons.enumerated()), id: \.element.id) { index, lesson in
                let access: LessonAccess = track.state == .locked ? .locked : LibraryLogic.lessonAccess(index: index, first: first)
                stop(lesson, index: index, access: access, cover: covers[index])
                    .background(alignment: .leading) {
                        LessonThread(theme: covers[index].theme, before: index == 0 ? .none : (index <= first ? .walked : .ahead),
                                     after: index == track.lessons.count - 1 ? .none : (index < first ? .walked : .ahead))
                    }
            }
        }
    }

    @ViewBuilder
    private func stop(_ lesson: TrackLesson, index: Int, access: LessonAccess, cover: LibraryCover) -> some View {
        if access == .current {
            LessonNowCard(lesson: lesson, number: index + 1, started: track.done > 0, cover: cover) { onOpen(lesson) }
                .padding(.vertical, 10)
                .padding(.horizontal, -4)
        } else {
            LessonRow(lesson: lesson, number: index + 1, access: access, cover: cover) { onOpen(lesson) }
        }
    }
}

/// The line that ties a lesson to its neighbours, behind the middle of the covers.
private struct LessonThread: View {
    enum Part { case none, walked, ahead }
    let theme: CoverTheme
    let before: Part
    let after: Part

    var body: some View {
        VStack(spacing: 0) {
            half(before)
            half(after)
        }
        .frame(width: 1.5)
        .padding(.leading, 45)
        .accessibilityHidden(true)
    }

    private func half(_ part: Part) -> some View {
        let strength: Double = switch part {
        case .none: 0
        case .walked: 1
        case .ahead: 0.24
        }
        return Rectangle().fill(Color(hex: theme.ink, opacity: strength)).frame(maxHeight: .infinity)
    }
}

/// The lesson the member is on: the only one drawn large.
private struct LessonNowCard: View {
    let lesson: TrackLesson
    let number: Int
    let started: Bool
    let cover: LibraryCover
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            CoverCard(cover: cover, place: CoverPlace(x: 0.5, y: 0.24, reach: 72), fade: .lesson, minHeight: 320) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(meta).font(FATypography.sans(14, relativeTo: .footnote))
                    Text(lesson.title).font(FATypography.display(27, relativeTo: .title))
                    Text(button).font(FATypography.sans(16.5, .semibold, relativeTo: .headline))
                        .foregroundStyle(HomeTheme.day.ink)
                        .multilineTextAlignment(.center)
                        .padding(.vertical, 12).padding(.horizontal, 16)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background { ButtonGlass(white: true, tone: .library) }
                        .padding(.top, 11)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 130)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([meta, lesson.title, String(localized: "library.lesson.now", defaultValue: "Now")].joined(separator: ". "))
        .accessibilityHint(button)
        .accessibilityAddTraits(.isButton)
    }

    private var button: String {
        started ? String(localized: "library.continue.title", defaultValue: "Continue") : String(localized: "library.start", defaultValue: "Start the track")
    }

    /// "Lesson 3 · 6 min".
    private var meta: String {
        let time = lesson.minutes.map { String(localized: "library.minutes", defaultValue: "\($0) min") }
        return [String(localized: "library.lesson.n", defaultValue: "Lesson \(number)"), time].compactMap { $0 }.joined(separator: " · ")
    }
}

/// A lesson done, open after this one, or locked.
private struct LessonRow: View {
    let lesson: TrackLesson
    let number: Int
    let access: LessonAccess
    let cover: LibraryCover
    let onOpen: () -> Void

    private var done: Bool { access == .done }

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 16) {
                CoverTile(cover: cover, side: 92, pale: !done)
                VStack(alignment: .leading, spacing: 3) {
                    Text(lesson.title).font(FATypography.display(20, relativeTo: .title3))
                        .foregroundStyle(done ? HomeTheme.day.ink : HomeTheme.day.muted)
                    Text(meta).font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                mark
            }
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(access == .locked)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(["\(number)", lesson.title, meta].joined(separator: ". "))
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private var mark: some View {
        switch access {
        case .done:
            Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Color.white)
                .frame(width: 28, height: 28)
                .background(HomeTheme.day.green, in: Circle())
        case .locked:
            PlanChevron(symbol: "lock.fill")
        case .current, .open:
            EmptyView()
        }
    }

    /// "5 min · Read", "5 min · Next".
    private var meta: String {
        let time = lesson.minutes.map { String(localized: "library.minutes", defaultValue: "\($0) min") }
        let state: String = switch access {
        case .done: String(localized: "library.day.read", defaultValue: "Read")
        case .locked: String(localized: "library.locked", defaultValue: "Locked")
        case .current, .open: String(localized: "library.lesson.next", defaultValue: "Next")
        }
        return [time, state].compactMap { $0 }.joined(separator: " · ")
    }
}
