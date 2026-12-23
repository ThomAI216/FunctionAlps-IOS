import SwiftUI

// The pieces of the Library home: the search field, the Foundation Track's row of days, and the read cards the habit page shares.

// MARK: - Search field

struct LibrarySearchField: View {
    @Binding var text: String
    var focused: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .medium)).foregroundStyle(HomeTheme.day.muted)
                .accessibilityHidden(true)
            TextField(String(localized: "library.search.placeholder", defaultValue: "Search"), text: $text)
                .font(FATypography.sans(16, relativeTo: .body))
                .foregroundStyle(HomeTheme.day.ink)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused(focused)
                .accessibilityLabel(String(localized: "library.search.label", defaultValue: "Search the library"))
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(HomeTheme.day.muted)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "library.search.clear", defaultValue: "Clear the search"))
            }
        }
        .padding(.leading, 18).padding(.trailing, text.isEmpty ? 18 : 6)
        .frame(minHeight: 54)
        .background(Color.white.opacity(0.92), in: Capsule())
        .overlay { Capsule().strokeBorder(HomeTheme.day.green.opacity(0.16), lineWidth: 1) }
    }
}

// MARK: - The Foundation Track's row of days

/// Every day is a whole card, side by side; today's comes to the middle first, and a tap opens the day (a day still to come only
/// says when it opens).
struct LibraryDayRail: View {
    let groups: [LibraryDayGroup]
    let today: Int?
    let onOpen: (LibraryDayGroup) -> Void

    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 276

    /// Today on the track; off it, the first open day with something left to read.
    private var currentDay: Int? {
        if let today, groups.contains(where: { $0.day == today }) { return today }
        let unread = groups.first { $0.isOpenable && !$0.allRead }
        return (unread ?? groups.last { $0.isOpenable } ?? groups.first)?.day
    }

    /// A day has the cover of its first read; two days side by side never have the same drawing.
    private var days: [(group: LibraryDayGroup, cover: LibraryCover)] {
        let shown = groups.filter { !$0.reads.isEmpty }
        let covers = LibraryCovers.covers(for: shown.compactMap(\.reads.first))
        return zip(shown, covers).map { (group: $0, cover: $1) }
    }

    var body: some View {
        ScrollViewReader { rail in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(days, id: \.group.day) { day in
                        LibraryDayPanel(group: day.group, cover: day.cover, height: height) { onOpen(day.group) }
                            .id(day.group.day)
                    }
                }
                .scrollTargetLayout()
                .padding(.vertical, 2)
            }
            .scrollTargetBehavior(.viewAligned)
            .contentMargins(.horizontal, 20, for: .scrollContent)
            .task(id: today) {
                let day = currentDay
                try? await Task.sleep(for: .milliseconds(60))
                if let day { rail.scrollTo(day, anchor: .center) }
            }
        }
    }
}

private struct LibraryDayPanel: View {
    let group: LibraryDayGroup
    let cover: LibraryCover
    let height: CGFloat
    let onOpen: () -> Void

    private var locked: Bool { !group.isOpenable }
    private var ink: Color { locked ? HomeTheme.day.ink2 : .white }
    private let radius: CGFloat = 30

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        Button(action: onOpen) {
            words
                .foregroundStyle(ink)
                .frame(minHeight: height, alignment: .bottomLeading)
                .background { ground }
                .clipShape(shape)
                .overlay { if !locked { CoverRim(radius: radius) } }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(group.isOpenable
                           ? String(localized: "library.day.hint", defaultValue: "Opens this day's reads")
                           : String(localized: "library.day.hintLocked", defaultValue: "Shows when this day opens"))
        .accessibilityAddTraits(.isButton)
    }

    /// A day to come is pale, in its theme's own ink.
    @ViewBuilder
    private var ground: some View {
        let place = CoverPlace(x: 0.5, y: 0.27, reach: 58)
        if locked {
            ZStack {
                CoverPaleGround(theme: cover.theme, radius: radius)
                CoverArt(kind: cover.art, place: place, tint: Color(hex: cover.theme.ink), fade: .read)
            }
        } else {
            CoverBack(cover: cover, place: place, fade: .read)
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 6) {
            Spacer(minLength: 118)
            if group.phase == .today { LibraryPill(text: String(localized: "library.day.todayPill", defaultValue: "Today")) }
            HStack(spacing: 6) {
                if locked { Image(systemName: "lock.fill").font(.system(size: 13)).accessibilityHidden(true) }
                Text(String(localized: "library.day.n", defaultValue: "Day \(group.day)")).font(FATypography.sans(15, relativeTo: .subheadline))
            }
            ForEach(group.reads) { read in
                Text(read.title)
                    .font(FATypography.display(group.reads.count == 1 ? 24 : 19, relativeTo: .title3))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(meta).font(FATypography.sans(15, relativeTo: .subheadline))
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.leading)
        .padding(20)
        .frame(width: 222, alignment: .leading)
    }

    /// "7 min · Not read yet", or when the day opens.
    private var meta: String {
        let minutes = group.reads.compactMap(\.minutes)
        let total: String? = !locked && !minutes.isEmpty && minutes.count == group.reads.count
            ? String(localized: "library.minutes", defaultValue: "\(minutes.reduce(0, +)) min") : nil
        return [total, LibraryDayCopy.status(group.status)].compactMap { $0 }.joined(separator: " · ")
    }

    private var accessibilityLabel: String {
        let day = group.phase == .today
            ? String(localized: "library.day.a11yToday", defaultValue: "Day \(group.day), today")
            : String(localized: "library.day.n", defaultValue: "Day \(group.day)")
        return ([day] + group.reads.map(\.title) + [LibraryDayCopy.status(group.status)]).joined(separator: ". ")
    }
}

enum LibraryDayCopy {
    static func status(_ status: LibraryDayGroup.Status) -> String {
        switch status {
        case .read: String(localized: "library.day.read", defaultValue: "Read")
        case .partial(let done, let total): String(localized: "library.day.partial", defaultValue: "\(done) of \(total) read")
        case .unread: String(localized: "library.day.unread", defaultValue: "Not read yet")
        case .new: String(localized: "library.day.new", defaultValue: "New")
        case .locked(let day): String(localized: "library.day.opensOn", defaultValue: "Opens on day \(day)")
        }
    }
}

// MARK: - A read as a card (titles only)

/// A read on its cover, two to a row; pale while its day is still to come.
struct LibraryReadCard: View {
    let kicker: String?
    let title: String
    let cover: LibraryCover
    var lockedDay: Int? = nil
    let onPress: () -> Void

    private let radius: CGFloat = 28

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        Button(action: onPress) {
            words
                .foregroundStyle(lockedDay == nil ? Color.white : HomeTheme.day.ink2)
                .padding(16)
                .frame(maxWidth: .infinity, minHeight: 200, maxHeight: .infinity, alignment: .bottomLeading)
                .background { ground }
                .clipShape(shape)
                .overlay { if lockedDay == nil { CoverRim(radius: radius) } }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([kicker, title, lock].compactMap { $0 }.joined(separator: ". "))
        .accessibilityAddTraits(.isButton)
    }

    private var lock: String? { lockedDay.map { LibraryDayCopy.status(.locked(opensOnDay: $0)) } }

    private var words: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let kicker, !kicker.isEmpty { Text(kicker).font(FATypography.sans(14, relativeTo: .footnote)) }
            Text(title).font(FATypography.display(19, relativeTo: .title3))
            if let lock { Label(lock, systemImage: "lock.fill").font(FATypography.sans(14, relativeTo: .footnote)).padding(.top, 2) }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 88)
    }

    @ViewBuilder
    private var ground: some View {
        let place = CoverPlace(x: 0.5, y: 0.27, reach: 44)
        if lockedDay == nil {
            CoverBack(cover: cover, place: place, fade: .read)
        } else {
            ZStack {
                CoverPaleGround(theme: cover.theme, radius: radius)
                CoverArt(kind: cover.art, place: place, tint: Color(hex: cover.theme.ink), fade: .read)
            }
        }
    }
}

/// Two to a row; not a lazy grid so the cards of a row share one height.
struct LibraryReadGrid<Item: Identifiable, Cell: View>: View {
    let items: [Item]
    @ViewBuilder let cell: (Item) -> Cell

    var body: some View {
        let rows = stride(from: 0, to: items.count, by: 2).map { Array(items[$0..<min($0 + 2, items.count)]) }
        VStack(spacing: 10) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(alignment: .top, spacing: 10) {
                    ForEach(row) { item in cell(item).frame(maxWidth: .infinity, alignment: .top) }
                    if row.count == 1 { Color.clear.frame(maxWidth: .infinity) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

enum LibraryVideoCopy {
    static func source(_ video: LibraryVideo) -> String {
        video.isYouTube ? String(localized: "library.video.youtube", defaultValue: "YouTube") : String(localized: "library.video.own", defaultValue: "FunctionAlps")
    }
}
