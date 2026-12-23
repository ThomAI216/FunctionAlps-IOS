import SwiftUI

// The pieces of the Library home: the search field, the Foundation Track's row of days, the topic cards, the video
// tiles, and the read cards the habit page shares.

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
        .background(Color.white.opacity(0.8), in: Capsule())
        .overlay { Capsule().strokeBorder(HomeTheme.day.green.opacity(0.16), lineWidth: 1) }
    }
}

// MARK: - The Foundation Track's row of days

/// The open day is wide and in the middle, the others narrow beside it; a tap on a narrow one opens it in the row,
/// a tap on the wide one opens the day (a day still to come only says when it opens).
struct LibraryDayRail: View {
    let groups: [LibraryDayGroup]
    let today: Int?
    let onOpen: (LibraryDayGroup) -> Void

    @State private var openDay: Int?
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 276
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Today on the track; off it, the first open day with something left to read.
    private var currentDay: Int? {
        if let today, groups.contains(where: { $0.day == today }) { return today }
        let unread = groups.first { $0.isOpenable && !$0.allRead }
        return (unread ?? groups.last { $0.isOpenable } ?? groups.first)?.day
    }

    var body: some View {
        ScrollViewReader { rail in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(groups) { group in
                        LibraryDayPanel(group: group, open: group.day == openDay, height: height,
                                        onTap: { tap(group, rail: rail) }, onOpen: { onOpen(group) })
                            .id(group.day)
                    }
                }
                .padding(.vertical, 2)
            }
            .contentMargins(.horizontal, 80, for: .scrollContent)
            .task(id: today) {
                let day = currentDay
                openDay = day
                try? await Task.sleep(for: .milliseconds(60))
                if let day { rail.scrollTo(day, anchor: .center) }
            }
        }
    }

    private func tap(_ group: LibraryDayGroup, rail: ScrollViewProxy) {
        guard group.day != openDay else {
            onOpen(group)
            return
        }
        withAnimation(reduceMotion ? nil : .timingCurve(0.2, 1, 0.3, 1, duration: 0.6)) {
            openDay = group.day
            rail.scrollTo(group.day, anchor: .center)
        }
    }
}

private struct LibraryDayPanel: View {
    let group: LibraryDayGroup
    let open: Bool
    let height: CGFloat
    let onTap: () -> Void
    let onOpen: () -> Void

    private var locked: Bool { !group.isOpenable }
    private var topic: String? { group.reads.first?.topicKey }
    private var ink: Color { locked ? HomeTheme.day.ink2 : .white }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: open ? 34 : 23, style: .continuous)
        Button(action: onTap) {
            Group {
                if open { wide } else { narrow }
            }
            .foregroundStyle(ink)
            .frame(width: open ? 222 : 46, alignment: .leading)
            .frame(minHeight: height, alignment: .bottomLeading)
            .background { ground }
            .clipShape(shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(group.isOpenable
                           ? String(localized: "library.day.hint", defaultValue: "Opens this day's reads")
                           : String(localized: "library.day.hintLocked", defaultValue: "Shows when this day opens"))
        .accessibilityAddTraits(.isButton)
        // VoiceOver opens the day at once: the widening is for the eye.
        .accessibilityAction { onOpen() }
    }

    @ViewBuilder
    private var ground: some View {
        if locked {
            LinearGradient(colors: [Color(hex: 0xE9ECE8), Color(hex: 0xCBD3CD)], startPoint: .top, endPoint: .bottom)
        } else {
            FuelGround(LibraryTopicArt.look(for: topic))
        }
    }

    private var narrow: some View {
        Text(verbatim: "\(group.day)")
            .font(FATypography.sans(17, group.phase == .today ? .bold : .medium, relativeTo: .body))
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(width: 46)
            .padding(.bottom, 16)
    }

    private var wide: some View {
        VStack(alignment: .leading, spacing: 6) {
            FineArt(LibraryTopicArt.art(for: topic).kind, tint: locked ? HomeTheme.day.green : .white)
                .frame(maxWidth: .infinity)
                .frame(height: 100)
                .opacity(locked ? 0.45 : 1)
            Spacer(minLength: 4)
            if group.phase == .today { LibraryPill(text: String(localized: "library.day.todayPill", defaultValue: "Today")) }
            HStack(spacing: 6) {
                if locked { Image(systemName: "lock.fill").font(.system(size: 13)).accessibilityHidden(true) }
                Text(String(localized: "library.day.n", defaultValue: "Day \(group.day)")).font(FATypography.sans(15, relativeTo: .subheadline))
            }
            ForEach(group.reads) { read in
                Text(read.title)
                    .font(FATypography.display(group.reads.count == 1 ? 24 : 19, relativeTo: .title3))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(meta).font(FATypography.sans(15, relativeTo: .subheadline)).opacity(locked ? 1 : 0.92)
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

struct LibraryReadCard: View {
    let kicker: String?
    let title: String
    var lockedDay: Int? = nil
    let onPress: () -> Void

    var body: some View {
        Button(action: onPress) {
            FACard(padded: false) {
                VStack(alignment: .leading, spacing: 3) {
                    if let kicker, !kicker.isEmpty {
                        Text(kicker.uppercased()).font(FATypography.sans(8.5, .bold, relativeTo: .caption2)).tracking(1.0)
                            .foregroundStyle(FALibraryColor.gold).lineLimit(2).multilineTextAlignment(.leading)
                    }
                    Text(title).font(FATypography.display(14, relativeTo: .subheadline))
                        .foregroundStyle(lockedDay == nil ? FAColor.charcoal : FAColor.stone)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    if let lockedDay {
                        Label(LibraryDayCopy.status(.locked(opensOnDay: lockedDay)), systemImage: "lock.fill")
                            .font(FATypography.sans(9.5, relativeTo: .caption2)).foregroundStyle(FAColor.stone).padding(.top, 2)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel([kicker, title, lockedDay.map { LibraryDayCopy.status(.locked(opensOnDay: $0)) }].compactMap { $0 }.joined(separator: ". "))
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

// MARK: - By topic

struct LibraryTopicCard: View {
    let topic: LibrarySearch.Topic
    let onPress: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)
        Button(action: onPress) {
            ZStack(alignment: .topLeading) {
                FuelGround(LibraryTopicArt.look(for: topic.key))
                FineArt(LibraryTopicArt.art(for: topic.key).kind)
                    .frame(width: 112, height: 90)
                    .padding(10)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                Text(topic.name).font(FATypography.sans(17, .medium, relativeTo: .body)).foregroundStyle(Color.white)
                    .padding(18)
            }
            .frame(maxWidth: .infinity, minHeight: 138)
            .clipShape(shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(topic.name)
    }
}

// MARK: - A video tile

struct LibraryVideoTile: View {
    let video: LibraryVideo
    var look: FuelGround.Look = .minerals
    let onPress: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)
        Button(action: onPress) {
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: "play.fill").font(.system(size: 17)).foregroundStyle(HomeTheme.day.ink)
                    .frame(width: 46, height: 46).background(Color.white, in: Circle()).accessibilityHidden(true)
                Spacer(minLength: 12)
                Text(video.title).font(FATypography.sans(16, .medium, relativeTo: .body))
                    .multilineTextAlignment(.leading).lineLimit(2)
                Text(LibraryVideoCopy.source(video))
                    .font(FATypography.sans(14, relativeTo: .footnote)).opacity(0.9)
            }
            .foregroundStyle(Color.white)
            .padding(18)
            .frame(maxWidth: .infinity, minHeight: 156, alignment: .leading)
            .background {
                ZStack(alignment: .topTrailing) {
                    FuelGround(look)
                    FineArt(.voice).frame(width: 130, height: 56).padding(.top, 14)
                }
            }
            .clipShape(shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(video.title). \(LibraryVideoCopy.source(video)). \(String(localized: "library.video.a11y", defaultValue: "Video"))")
        .accessibilityHint(String(localized: "library.video.hint", defaultValue: "Plays in the app"))
    }
}

enum LibraryVideoCopy {
    static func source(_ video: LibraryVideo) -> String {
        video.isYouTube ? String(localized: "library.video.youtube", defaultValue: "YouTube") : String(localized: "library.video.own", defaultValue: "FunctionAlps")
    }
}
