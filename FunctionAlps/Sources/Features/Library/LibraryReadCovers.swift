import SwiftUI

// The reads of the Library's first page, each on its cover: the one of today, large; the ones tied to a habit, upright, side by
// side; a video; a theme.

/// The read the page opens on.
struct LibraryLeadCard: View {
    let lead: LibraryReading.Lead
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            CoverCard(cover: LibraryCovers.cover(for: lead.article), place: CoverPlace(x: 0.5, y: 0.3, reach: 116), radius: 36, minHeight: 432, padding: 22) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(kicker).font(FATypography.sans(14.5, relativeTo: .subheadline))
                    Text(lead.article.title).font(FATypography.display(36, relativeTo: .largeTitle))
                    if !meta.isEmpty { Text(meta).font(FATypography.sans(14.5, relativeTo: .subheadline)).padding(.top, 3) }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 216)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var kicker: String {
        lead.isToday ? String(localized: "library.lead.today", defaultValue: "Today's reading")
                     : String(localized: "library.readNext.title", defaultValue: "Read next")
    }

    /// "4 min · Sleep".
    private var meta: String { LibraryReadMeta.line(lead.article) }
}

enum LibraryReadMeta {
    /// "4 min · Sleep", of what the practice wrote on the read.
    static func line(_ article: LibraryArticle) -> String {
        let minutes = article.minutes.map { String(localized: "library.minutes", defaultValue: "\($0) min") }
        return [minutes, article.topic].compactMap { $0 }.joined(separator: " · ")
    }
}

/// A row of covers that scrolls sideways, all of one height.
struct LibraryCoverRow<Content: View>: View {
    var spacing: CGFloat = 12
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: spacing) { content }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 2)
        }
        .contentMargins(.horizontal, 20, for: .scrollContent)
        .padding(.horizontal, -20)
    }
}

/// An upright cover: the drawing, the title, one quiet line.
struct LibraryUprightCover: View {
    let cover: LibraryCover
    let title: String
    var line: String = ""
    /// What a habit's read goes with, for VoiceOver; a video's "Video".
    var context: String? = nil
    var hint: String? = nil
    var plays = false
    let onOpen: () -> Void

    @ScaledMetric(relativeTo: .body) private var width: CGFloat = 164

    var body: some View {
        Button(action: onOpen) {
            CoverCard(cover: cover, place: CoverPlace(x: 0.5, y: 0.29, reach: 52), fade: .read, radius: 28, minHeight: 216, padding: 16, fills: true) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(title).font(FATypography.display(20, relativeTo: .title3))
                    if !line.isEmpty || plays { foot }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 102)
            }
            .frame(width: min(width, 280))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([title, line, context ?? ""].filter { !$0.isEmpty }.joined(separator: ". "))
        .accessibilityHint(hint ?? "")
        .accessibilityAddTraits(.isButton)
    }

    private var foot: some View {
        HStack(spacing: 7) {
            if plays {
                Image(systemName: "play.fill").font(.system(size: 9)).foregroundStyle(HomeTheme.day.ink)
                    .frame(width: 24, height: 24).background(Color.white, in: Circle())
            }
            Text(line).font(FATypography.sans(13.5, relativeTo: .footnote))
        }
    }
}

/// A theme: its drawing in a small square, its name under it.
struct LibraryThemeTile: View {
    let topic: LibrarySearch.Topic
    let cover: LibraryCover
    let onPress: () -> Void

    var body: some View {
        Button(action: onPress) {
            VStack(spacing: 7) {
                CoverTile(cover: cover, side: 82)
                Text(topic.name).font(FATypography.sans(13.5, relativeTo: .footnote)).foregroundStyle(LivingPage.library.ink)
                    .multilineTextAlignment(.center)
            }
            .frame(minWidth: 82)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(topic.name)
    }
}

/// The workout to start with, on the cover of movement.
struct LibraryWorkoutCover: View {
    let title: String
    let line: String
    /// "Planned for today, 18:00", when the practice planned it.
    let planned: String?
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            CoverCard(cover: LibraryCover(theme: .movement, art: .movement), place: CoverPlace(x: 0.5, y: 0.36, reach: 100), radius: 32, minHeight: 214) {
                HStack(alignment: .bottom, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        if let planned { Text(planned).font(FATypography.sans(14, .medium, relativeTo: .footnote)) }
                        Text(title).font(FATypography.display(25, relativeTo: .title2))
                        if !line.isEmpty { Text(line).font(FATypography.sans(14, relativeTo: .footnote)) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "play.fill").font(.system(size: 16)).foregroundStyle(HomeTheme.day.ink)
                        .frame(width: 46, height: 46).background(Color.white, in: Circle()).accessibilityHidden(true)
                }
                .padding(.top, 100)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}
