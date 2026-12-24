import SwiftUI

// What the Library's pages share: the way back, the hairline rows, the pills, the progress line.

struct LibraryBackButton: View {
    var label: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "chevron.left").font(.system(size: 16, weight: .semibold))
                if let label { Text(label).font(FATypography.sans(16, .medium, relativeTo: .body)).lineLimit(1) }
            }
            .frame(minWidth: 44, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "action.back", defaultValue: "Go back"))
    }
}

/// A thick white progress line on a colour field.
struct LibraryHeroProgress: View {
    let fraction: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.28))
                Capsule().fill(Color.white).frame(width: geo.size.width * CGFloat(max(0, min(1, fraction))))
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

/// A small pill on a colour field: a shade darker than its ground, so its white words stay readable.
struct LibraryPill: View {
    let text: String

    var body: some View {
        Text(text).font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(Color.white)
            .padding(.horizontal, 13).padding(.vertical, 6)
            .frame(minHeight: 32)
            .background(Color.black.opacity(0.16), in: Capsule())
            .overlay { Capsule().strokeBorder(Color.white.opacity(0.4), lineWidth: 1) }
    }
}

/// What stands at the end of a Library row.
enum LibraryRowEnd: Equatable {
    case chevron, locked, read, new
}

/// A hairline row: a small cover, the title, one quiet line.
struct LibraryArtRow: View {
    let cover: LibraryCover
    let title: String
    var subtitle: String = ""
    var end: LibraryRowEnd = .chevron
    let onPress: () -> Void

    var body: some View {
        Button(action: onPress) {
            VStack(spacing: 0) {
                HStack(spacing: 14) {
                    CoverTile(cover: cover, side: 64, pale: end == .locked)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                        if !subtitle.isEmpty {
                            Text(subtitle).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    endMark
                }
                .padding(.vertical, 12)
                PlanRule()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([title, subtitle, endWords].filter { !$0.isEmpty }.joined(separator: ". "))
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private var endMark: some View {
        switch end {
        case .chevron: PlanChevron()
        case .locked: PlanChevron(symbol: "lock.fill")
        case .read:
            Image(systemName: "checkmark.circle.fill").font(.system(size: 24)).foregroundStyle(HomeTheme.day.green).accessibilityHidden(true)
        case .new:
            HStack(spacing: 8) {
                Circle().fill(HomeTheme.day.green).frame(width: 8, height: 8)
                PlanChevron()
            }
        }
    }

    private var endWords: String {
        switch end {
        case .chevron, .locked: ""
        case .read: String(localized: "library.day.read", defaultValue: "Read")
        case .new: String(localized: "library.sent.new", defaultValue: "Not opened yet")
        }
    }
}
