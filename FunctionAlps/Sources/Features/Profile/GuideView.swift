import SwiftUI

/// "How this app works" — the Guide hub (the Expo `guide/index.tsx`): the intro on a moving colour, the overview card,
/// then the short films, the chapters grouped, then the fall-through to Help & FAQ.
struct GuideView: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        FuelScene(title: String(localized: "profile.learn.title", defaultValue: "How this app works"), look: .vitamins,
                  backLabel: String(localized: "tab.profile", defaultValue: "Profile")) {
            GuideHero(text: String(localized: "guide.intro", defaultValue: "Every screen explained in plain language. Read the first three and you will understand the whole thing."), art: .sun)
        } sheet: {
            if let hero = HelpCatalog.entry(HelpCatalog.heroKey) { startHere(hero) }
            ExplainShelf()
            ForEach(groups) { group in section(group) }
            QuietLink(title: String(localized: "guide.stillStuck", defaultValue: "Still stuck? Help & FAQ")) { router.profilePath.append(.help) }
        }
    }

    /// The chapters, without the overview that leads the page.
    private var groups: [HelpGroup] {
        HelpCatalog.groups
            .map { HelpGroup(key: $0.key, title: $0.title, blurb: $0.blurb, entries: $0.entries.filter { $0.key != HelpCatalog.heroKey }) }
            .filter { !$0.entries.isEmpty }
    }

    private func startHere(_ hero: HelpEntry) -> some View {
        Button { router.profilePath.append(.guideChapter(hero.key)) } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(hero.title).font(FATypography.display(26, relativeTo: .title2))
                Text(hero.lede).font(FATypography.sans(15, relativeTo: .subheadline))
                Text(hero.body).font(FATypography.sans(15, relativeTo: .subheadline)).lineSpacing(4).lineLimit(3).padding(.top, 6)
                HStack(spacing: 6) {
                    Text(String(localized: "guide.startHere", defaultValue: "Start here")).font(FATypography.sans(15, .semibold, relativeTo: .subheadline))
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold))
                }
                .padding(.top, 10)
                FineArt(.ridge).frame(height: 120).padding(.horizontal, -12)
            }
            .multilineTextAlignment(.leading)
            .planDeep(.green)
        }
        .buttonStyle(.plain)
    }

    private func section(_ group: HelpGroup) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            FuelHeading(group.title)
            Text(group.blurb).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4).padding(.bottom, 4)
            ForEach(group.entries) { entry in
                QuietLink(title: entry.title, sub: entry.lede) { router.profilePath.append(.guideChapter(entry.key)) }
            }
        }
    }
}

/// The sentence on a guide page's colour, with its drawing to the right, fading under the words.
private struct GuideHero: View {
    let text: String
    let art: FineArt.Kind

    var body: some View {
        Text(text).font(FATypography.sans(15, relativeTo: .subheadline)).lineSpacing(4)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: 230, alignment: .leading)
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
            .background(alignment: .bottomTrailing) { drawing }
    }

    private var drawing: some View {
        FineArt(art)
            .frame(width: 250, height: 250)
            .mask { LinearGradient(colors: [Color.black.opacity(0.15), Color.black], startPoint: .leading, endPoint: .center) }
            .offset(x: 60, y: 40)
    }
}

/// One Guide chapter (the Expo `guide/[key].tsx`): title and lede on a moving colour, the paragraph and points on the
/// sheet, the footnote, and "Open this screen" when the chapter has one.
struct GuideChapterView: View {
    let key: String
    @Environment(AppRouter.self) private var router

    var body: some View {
        let entry = HelpCatalog.entry(key)
        FuelScene(title: entry?.title ?? String(localized: "guide.title", defaultValue: "Guide"), look: .carbs,
                  backLabel: String(localized: "guide.title", defaultValue: "Guide")) {
            if let entry { GuideHero(text: entry.lede, art: .breath) }
        } sheet: {
            if let entry {
                chapter(entry)
            } else {
                paragraph(String(localized: "guide.notFound", defaultValue: "That page of the guide could not be found. Head back and pick another."))
            }
        }
    }

    @ViewBuilder
    private func chapter(_ entry: HelpEntry) -> some View {
        Text(entry.body).font(FATypography.sans(16, relativeTo: .body)).lineSpacing(6)
            .fixedSize(horizontal: false, vertical: true)
        VStack(alignment: .leading, spacing: 22) {
            ForEach(Array(entry.points.enumerated()), id: \.element.label) { index, point in
                numbered(index + 1, point)
            }
        }
        if let footnote = entry.footnote {
            VStack(alignment: .leading, spacing: 12) {
                PlanRule()
                paragraph(footnote)
            }
        }
        if let tab = entry.opens {
            FuelButton(title: String(localized: "guide.openScreen", defaultValue: "Open this screen")) {
                router.profilePath.removeAll()
                router.tab = tab
            }
        }
    }

    private func numbered(_ number: Int, _ point: HelpEntry.Point) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Text("\(number)").font(.system(size: 40, weight: .light)).foregroundStyle(Color(hex: 0x1D6486))
                .frame(minWidth: 34, alignment: .leading)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(point.label).font(FATypography.display(20, relativeTo: .title3))
                paragraph(point.text)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func paragraph(_ text: String) -> some View {
        Text(text).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted).lineSpacing(5)
            .fixedSize(horizontal: false, vertical: true)
    }
}
