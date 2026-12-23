import SwiftUI

/// The gold and the greys the show's pages still use.
enum FALibraryColor {
    static let gold = Color(hex: 0xC48B35)
    static let goldMist = Color(hex: 0xC48B35, opacity: 0.18)
    static let stoneLight = Color(hex: 0xA8A79E)
    static let warm = Color(hex: 0xFAF7F2)
}

struct LibrarySectionHead: View {
    let title: String
    var note: String? = nil
    /// The living ground it stands on; nil on the cream.
    var page: LivingPage? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(FATypography.display(26, relativeTo: .title2)).foregroundStyle(page?.ink ?? HomeTheme.day.ink)
                .accessibilityAddTraits(.isHeader)
            if let note { Text(note).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(page?.muted ?? HomeTheme.day.muted) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 12)
    }
}

/// Waiting, on the Library's green ground.
struct LibraryGroundLoading: View {
    var body: some View {
        VStack(spacing: FASpacing.md) {
            ProgressView().tint(LivingPage.library.ink)
            Text(String(localized: "state.loading", defaultValue: "Loading…")).font(FATypography.callout).foregroundStyle(LivingPage.library.muted)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// An error or an empty state on the green ground: the shared state keeps its dark words, on a pale pane.
struct LibraryStatePane<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity)
            .background(Color(hex: 0xFAF7F2, opacity: 0.95), in: RoundedRectangle(cornerRadius: 34, style: .continuous))
    }
}

/// The per-member activation veil — fail-closed like the web's SectionVeil: content renders
/// blurred-inert behind a lock note until the practitioner enables the section from CLINICAL.
struct Veiled<Content: View>: View {
    let open: Bool
    @ViewBuilder let content: Content

    var body: some View {
        if open {
            content
        } else {
            content
                .opacity(0.45)
                .blur(radius: 1.5)
                .allowsHitTesting(false)
                .overlay {
                    VStack(spacing: 6) {
                        Image(systemName: "lock").font(.system(size: 16, weight: .medium)).foregroundStyle(FAColor.inkSecondary)
                        Text(String(localized: "library.veil", defaultValue: "Your practitioner unlocks this section as part of your program"))
                            .font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.ink)
                            .multilineTextAlignment(.center)
                    }
                    .padding(16)
                    .background(Color.white.opacity(0.9), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .padding(.horizontal, 24)
                }
                .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(String(localized: "library.veil", defaultValue: "Your practitioner unlocks this section as part of your program"))
        }
    }
}

/// One item the practice sent with a message (`MessageResource`), as a row of "Chosen for you".
/// Tapping opens the reader; the open is stamped by the caller.
struct SentResourceRow: View {
    let resource: MessageResource
    let cover: LibraryCover
    let onPress: () -> Void

    var body: some View {
        LibraryArtRow(cover: cover, title: resource.title, subtitle: subtitle,
                      end: resource.openedAt == nil ? .new : .read, onPress: onPress)
    }

    private var subtitle: String {
        let kind = resource.kind == .action
            ? String(localized: "library.badge.action", defaultValue: "Action")
            : String(localized: "library.badge.resource", defaultValue: "Resource")
        return "\(kind) · \(resource.createdAt.formatted(.dateTime.day().month(.abbreviated)))"
    }
}
