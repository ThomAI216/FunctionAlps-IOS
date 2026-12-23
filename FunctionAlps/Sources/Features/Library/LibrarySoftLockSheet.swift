import SwiftUI

// MARK: - The soft-lock sheet ("Opens on day N")

/// A day (or one read) still to come: it shows, it does not open.
struct LibrarySoftLock: Identifiable, Equatable {
    let day: Int
    let titles: [String]
    /// The cover the member tapped, pale here as there.
    var cover: LibraryCover? = nil
    var id: Int { day }
}

struct LibrarySoftLockSheet: View {
    let lock: LibrarySoftLock
    let today: Int?
    let dayTitle: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                CoverArt(kind: cover.art, place: CoverPlace(x: 0.5, y: 0.5, reach: 82), tint: Color(hex: cover.theme.ink))
                    .frame(height: 260)
                    .frame(maxWidth: .infinity)
                    .background { Color(hex: 0xFAF8F5).overlay { Color(hex: cover.theme.ink, opacity: 0.12) } }
                words
                    .padding(.horizontal, 24).padding(.top, 30).padding(.bottom, 24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(HomeTheme.day.sheetTop, in: UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30, style: .continuous))
                    .padding(.top, -30)
            }
        }
        .background(HomeTheme.day.sheetTop)
        .presentationDetents([.fraction(0.82), .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(HomeTheme.day.sheetTop)
    }

    private var cover: LibraryCover { lock.cover ?? LibraryCovers.cover(slug: "", title: lock.titles.first ?? "") }

    private var words: some View {
        let eyebrow = [String(localized: "library.day.n", defaultValue: "Day \(lock.day)"), dayTitle].compactMap { $0 }.joined(separator: " · ")
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: "lock").font(.system(size: 14)).accessibilityHidden(true)
                Text(eyebrow).font(FATypography.sans(15, relativeTo: .subheadline))
            }
            .foregroundStyle(HomeTheme.day.muted)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(lock.titles, id: \.self) { title in
                    Text(title).font(FATypography.display(lock.titles.count == 1 ? 34 : 24, relativeTo: .title2))
                        .foregroundStyle(HomeTheme.day.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, 8)
                    if title != lock.titles.last { PlanRule() }
                }
            }
            .padding(.top, 8)
            .accessibilityAddTraits(.isHeader)
            Text(LibrarySoftLockCopy.body(day: lock.day, today: today))
                .font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.muted)
                .lineSpacing(4).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)
            FuelButton(title: LibrarySoftLockCopy.button(day: lock.day, today: today)) { dismiss() }
                .padding(.top, 22)
        }
    }
}

enum LibrarySoftLockCopy {
    static func body(day: Int, today: Int?) -> String {
        let away = day - (today ?? day)
        if away == 1 {
            return String(localized: "library.soft.body.tomorrow", defaultValue: "This one opens on day \(day), tomorrow. One day at a time: each read lands on the day it belongs to.")
        }
        if away > 1 {
            return String(localized: "library.soft.body.later", defaultValue: "This one opens on day \(day), in \(away) days. One day at a time: each read lands on the day it belongs to.")
        }
        return String(localized: "library.soft.body.plain", defaultValue: "This one opens on day \(day). One day at a time: each read lands on the day it belongs to.")
    }

    static func button(day: Int, today: Int?) -> String {
        day - (today ?? day) == 1
            ? String(localized: "library.soft.ok.tomorrow", defaultValue: "OK, tomorrow")
            : String(localized: "library.soft.ok", defaultValue: "OK")
    }
}
