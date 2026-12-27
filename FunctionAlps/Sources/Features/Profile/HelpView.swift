import SwiftUI

/// Help & FAQ (the Expo `profile-help.tsx`): search, three categories of expandable questions,
/// and the "Still need help?" card into Messages.
struct HelpView: View {
    @Environment(AppRouter.self) private var router
    @State private var search = ""
    @State private var open: Set<String> = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var filtered: [FAQCategory] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        guard q.count > 1 else { return FAQCategory.all }
        return FAQCategory.all.compactMap { cat in
            let items = cat.items.filter { $0.question.lowercased().contains(q) || $0.answer.lowercased().contains(q) }
            return items.isEmpty ? nil : FAQCategory(id: cat.id, symbol: cat.symbol, title: cat.title, items: items)
        }
    }

    var body: some View {
        QuietPage {
            QuietTop(title: String(localized: "settings.help", defaultValue: "Help & FAQ"))
            searchField
            ForEach(filtered) { cat in category(cat) }
            if filtered.isEmpty {
                Text(String(localized: "help.noResults", defaultValue: "No results for \"\(search)\""))
                    .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                    .frame(maxWidth: .infinity).padding(.vertical, 40)
            }
            stillNeedHelp
        }
        #if DEBUG
        .defaultScrollAnchor(Showcase.anchor(1))
        #endif
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.system(size: 16)).foregroundStyle(HomeTheme.day.muted)
                .accessibilityHidden(true)
            TextField(String(localized: "help.search", defaultValue: "Search questions..."), text: $search)
                .font(FATypography.sans(17, relativeTo: .body))
                .frame(minHeight: 44)
        }
        .padding(.horizontal, 18).padding(.vertical, 6)
        .frame(minHeight: 56)
        .background(Color.white.opacity(0.8), in: Capsule())
        .overlay { Capsule().strokeBorder(HomeTheme.day.green.opacity(search.isEmpty ? 0.16 : 0.6), lineWidth: 1) }
        .padding(.top, 18)
    }

    private func category(_ cat: FAQCategory) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            FuelHeading(cat.title).padding(.top, 30).padding(.bottom, 4)
            ForEach(cat.items) { item in question(item, key: cat.id + "/" + item.id) }
        }
    }

    private func question(_ item: FAQCategory.Item, key: String) -> some View {
        let isOpen = open.contains(key)
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                    if isOpen { open.remove(key) } else { open.insert(key) }
                }
            } label: {
                QuietRow(title: item.question, rule: false) { PlanChevron(symbol: isOpen ? "chevron.down" : "chevron.right") }
            }
            .buttonStyle(.plain)
            .accessibilityValue(isOpen ? String(localized: "quiet.expanded", defaultValue: "Expanded") : String(localized: "quiet.collapsed", defaultValue: "Collapsed"))
            if isOpen {
                Text(item.answer).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted).lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 14)
            }
            PlanRule()
        }
    }

    /// The way to a person: the website's orb solving like a Rubik's cube, top right of the card.
    private var stillNeedHelp: some View {
        Button { router.profilePath.append(.messages) } label: {
            VStack(alignment: .leading, spacing: 4) {
                FineArt(.cube)
                    .frame(width: 250, height: 250)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, -34)
                    .padding(.top, -14)
                Text(String(localized: "help.stillNeed", defaultValue: "Still need help?")).font(FATypography.display(26, relativeTo: .title2))
                Text(String(localized: "help.stillNeed.sub", defaultValue: "Send a message to your nutritionist")).font(FATypography.sans(15, relativeTo: .subheadline))
            }
            .multilineTextAlignment(.leading)
            .planDeep(.green)
        }
        .buttonStyle(.plain)
        .padding(.top, 30)
    }
}
