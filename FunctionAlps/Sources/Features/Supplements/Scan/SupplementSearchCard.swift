import SwiftUI

/// On the supplements page and on Food: a search that goes on without its page, then what it found, one tap away.
struct SupplementSearchCard: View {
    let service: SupplementService
    /// On the food page's deep colour.
    var onDeep = false
    @Environment(AppRouter.self) private var router

    var body: some View {
        if let kept = service.searches.kept {
            let found = service.searches.found
            Button { router.push(.supplementScan) } label: {
                HStack(spacing: 12) {
                    if found == nil { ProgressView().tint(ink) } else { Image(systemName: "checkmark.circle.fill").font(.system(size: 20)).accessibilityHidden(true) }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(found == nil ? String(localized: "supp.search.on", defaultValue: "Still looking for it") : String(localized: "supp.search.found", defaultValue: "I found it. Is this the one?"))
                            .font(FATypography.sans(16, .semibold, relativeTo: .body))
                        Text(found?.name ?? kept.name).font(FATypography.sans(14, relativeTo: .callout)).lineLimit(2)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).accessibilityHidden(true)
                }
                .foregroundStyle(ink)
                .padding(.horizontal, 16).padding(.vertical, 12)
                .frame(minHeight: 60)
                .background { RoundedRectangle(cornerRadius: 24, style: .continuous).fill(onDeep ? Color.white.opacity(0.16) : HomeTheme.day.ink.opacity(0.06)) }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .animation(.easeInOut(duration: 0.3), value: found == nil)
        }
    }

    private var ink: Color { onDeep ? .white : HomeTheme.day.ink }
}
