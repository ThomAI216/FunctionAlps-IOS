import SwiftUI

/// A menu, read: the best dish large with its reasons, the others smaller, and the whole card behind them. "I'll take this one" logs it as a meal.
struct OrbiMenuCard: View {
    let model: OrbiModel
    let card: OrbiCard
    let menu: OrbiMenu
    @State private var chosen: String?
    @State private var whole = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.groundInk) private var inks

    private var picks: [OrbiMenu.Pick] { menu.picks }
    /// Any other dish of the card may take the stage.
    private var stage: MenuScan.Dish? {
        (picks.map(\.dish) + menu.dishes).first { $0.id == chosen } ?? picks.first?.dish
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            OrbiDeepCard(tone: .meal) {
                VStack(alignment: .leading, spacing: 0) {
                    if let stage { best(stage) } else { nothing }
                    ForEach(picks.filter { $0.dish.id != stage?.id }) { pick in
                        OrbiRule().padding(.top, 14)
                        OrbiDishRow(dish: pick.dish, why: pick.why) { choose(pick.dish) }
                    }
                    if let stage {
                        FuelButton(title: String(localized: "orbi.menu.take", defaultValue: "I'll take this one")) { model.take(stage, ref: card.ref) }
                            .padding(.top, 18)
                    }
                    if !menu.dishes.isEmpty {
                        OrbiLink(title: whole ? String(localized: "meal.card.fold", defaultValue: "Show less") : String(localized: "orbi.menu.whole", defaultValue: "See the whole menu"), wide: true) {
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { whole.toggle() }
                        }
                        if whole { rest }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .fuelClock()
            Text(advice).font(FATypography.sans(14.5, relativeTo: .footnote)).foregroundStyle(inks.ink)
                .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4)
        }
    }

    private func choose(_ dish: MenuScan.Dish) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { chosen = dish.id }
    }

    private func why(_ dish: MenuScan.Dish) -> String? {
        let said = picks.first { $0.dish.id == dish.id }?.why ?? ""
        return said.isEmpty ? MenuWords.line(dish) : said
    }

    private func best(_ dish: MenuScan.Dish) -> some View {
        let signs = OrbiCardWords.signs(dish.marks)
        return VStack(alignment: .leading, spacing: 0) {
            if dish.fit == .best, !dish.avoid {
                Text(OrbiCardWords.best(hour: HomeClock.hour())).font(FATypography.sans(14, relativeTo: .subheadline)).padding(.bottom, 4)
            }
            Text(dish.name).font(FATypography.display(28, relativeTo: .title))
            if let line = [why(dish), dish.price].compactMap({ $0 }).joinedOrNil(" · ") {
                Text(line).font(FATypography.sans(15.5, relativeTo: .callout)).lineSpacing(2).padding(.top, 8)
            }
            if dish.avoid { OrbiAvoidLine().padding(.top, 8) }
            if !signs.isEmpty { MealSignRow(signs: signs, ground: .lunch).padding(.top, 18) }
        }
        .multilineTextAlignment(.leading)
        .accessibilityElement(children: .combine)
    }

    private var nothing: some View {
        Text(String(localized: "menu.none.line", defaultValue: "Nothing stands out for today, and that is fine. One meal does not change your week."))
            .font(FATypography.sans(16, relativeTo: .body))
    }

    private var rest: some View {
        let shown = Set(picks.map(\.dish.id))
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(menu.dishes.filter { !shown.contains($0.id) }.enumerated()), id: \.offset) { _, dish in
                OrbiRule()
                OrbiDishRow(dish: dish, why: MenuWords.line(dish), quiet: true) { choose(dish) }
            }
        }
        .padding(.top, 6)
        .transition(.opacity)
    }

    /// The allergy line is always there. "Fancy another? Have it" only when what they avoid is known.
    private var advice: String {
        let tell = String(localized: "orbi.menu.allergy", defaultValue: "Tell the restaurant about any allergy.")
        guard menu.nothingNoted != true, !menu.dishes.isEmpty else { return tell }
        return tell + " " + String(localized: "orbi.menu.other", defaultValue: "Fancy another dish? Have it, and enjoy it.")
    }
}

private struct OrbiAvoidLine: View {
    var body: some View {
        Label(String(localized: "menu.avoid", defaultValue: "It may hold something you avoid"), systemImage: "exclamationmark.circle")
            .font(FATypography.sans(14.5, .semibold, relativeTo: .footnote))
    }
}

/// A dish that is not on the stage: a tap puts it there.
private struct OrbiDishRow: View {
    let dish: MenuScan.Dish
    let why: String?
    var quiet = false
    let onChoose: () -> Void

    var body: some View {
        Button(action: onChoose) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(dish.name).font(quiet ? FATypography.sans(16, .medium, relativeTo: .body) : FATypography.display(21, relativeTo: .title3))
                    if let line = [why, dish.price].compactMap({ $0 }).filter({ !$0.isEmpty }).joinedOrNil(" · ") {
                        Text(line).font(FATypography.sans(15, relativeTo: .callout)).opacity(0.95)
                    }
                    if dish.avoid { OrbiAvoidLine() }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                if !quiet, let sign = OrbiCardWords.signs(dish.marks).first { FineMark(sign, on: .lunch).frame(width: 40, height: 40) }
            }
            .padding(.top, 14).padding(.bottom, quiet ? 10 : 0)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(String(localized: "orbi.menu.stage", defaultValue: "Puts it first"))
    }
}

extension Array where Element == String {
    func joinedOrNil(_ separator: String) -> String? { isEmpty ? nil : joined(separator: separator) }
}
