import SwiftUI

/// Where the week stands: a sentence, the plan's cost against the budget, and what it rests on.
struct BudgetVerdict: View {
    let state: BudgetLogic.State
    let week: FoodBudgetWeek
    let weekly: Int?
    let busy: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                FuelHeading(title)
                if busy { ProgressView().controlSize(.small).padding(.top, 8) }
            }
            if let estimate = week.estimateChf { cost(estimate) }
            KitchenNote(line)
            if state == .noPlan {
                KitchenLink(title: String(localized: "recipes.title", defaultValue: "Recipes"), line: String(localized: "budget.noPlan.link", defaultValue: "With about what a portion costs"), route: .foodLife(.recipes))
            }
        }
    }

    private var title: String {
        switch state {
        case .noPlan: String(localized: "budget.noPlan", defaultValue: "No meals planned this week")
        case .noPrices: String(localized: "budget.noPrices", defaultValue: "Not enough prices yet")
        case .noBudget: String(localized: "budget.noBudget", defaultValue: "What may a week cost?")
        case .fits: String(localized: "budget.fits", defaultValue: "Your week fits")
        case .over: week.swaps.count == 1
            ? String(localized: "budget.over.one", defaultValue: "One dinner could change")
            : String(localized: "budget.over.many", defaultValue: "A few dinners could change")
        case .floor: String(localized: "budget.floor", defaultValue: "This is as low as I would go")
        }
    }

    private var line: String {
        switch state {
        case .noPlan: return String(localized: "budget.noPlan.line", defaultValue: "When your practitioner shares a meal plan, I say about what it costs.")
        case .noPrices: return String(localized: "budget.noPrices.line", defaultValue: "I know too few prices of this week's food to add them up.")
        case .noBudget: return String(localized: "budget.noBudget.line", defaultValue: "Set it above, and I look for dinners that fit.")
        case .fits: return partial ?? String(localized: "budget.fits.line", defaultValue: "The same meals, the same portions.")
        case .over(let amount):
            let over = Kitchen.whole(max(1, amount))
            return String(localized: "budget.over.line", defaultValue: "The week is about \(over) CHF over. Other dishes can close that, with the same portions.")
        case .floor: return String(localized: "budget.floor.line", defaultValue: "Below this, meals would get smaller. I would rather talk about it with you.")
        }
    }

    /// Said when a good part of the food has no price.
    private var partial: String? {
        guard week.pricedShare < 0.8 else { return nil }
        return String(localized: "budget.partial", defaultValue: "Some of the food has no price yet, so it may cost a little more.")
    }

    private func cost(_ estimate: Double) -> some View {
        let share: Double = weekly.map { estimate / Double(max(1, $0)) } ?? 0
        let over = share > 1
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(Kitchen.about(estimate)).font(.system(size: 34, weight: .light)).tracking(-0.8).monospacedDigit().foregroundStyle(HomeTheme.day.ink)
                if let weekly {
                    Text(String(localized: "budget.of", defaultValue: "of \(weekly) CHF")).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            if weekly != nil { FuelLine(fraction: min(1, share), tint: over ? .fattyAcids : .fibre, height: 8, onDeep: false) }
        }
        .accessibilityElement(children: .combine)
    }
}

/// A dinner that costs less: asked once more in the row before the plan changes.
struct BudgetSwapRow: View {
    let swap: FoodBudgetWeek.Swap
    let busy: Bool
    let disabled: Bool
    let onApply: () -> Void
    @State private var asking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                DishThumb(path: swap.imagePath, size: 72)
                VStack(alignment: .leading, spacing: 3) {
                    Text(swap.title).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                    Text(instead).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                    Text(saving).font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.green)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                if !asking {
                    PlanPill(title: String(localized: "plan.swap", defaultValue: "Swap"), filled: false, disabled: disabled) { asking = true }
                        .fixedSize()
                }
            }
            if asking { confirm }
        }
        .padding(.vertical, 12)
    }

    private var confirm: some View {
        HStack(spacing: 10) {
            PlanPill(title: String(localized: "budget.swap.yes", defaultValue: "Yes, change it"), busy: busy, disabled: disabled && !busy, action: onApply)
            PlanPill(title: String(localized: "budget.swap.no", defaultValue: "Keep mine"), filled: false, disabled: busy) { asking = false }
        }
    }

    private var instead: String {
        let weekday = PlanDates.weekday(swap.date)
        return String(localized: "budget.swap.instead", defaultValue: "\(weekday), instead of \(swap.fromTitle)")
    }

    private var saving: String {
        let amount = Kitchen.whole(max(1, swap.savesChf))
        return String(localized: "budget.swap.saves", defaultValue: "Saves about \(amount) CHF")
    }
}

/// What was paid so far this week, and one more receipt.
struct BudgetPaidBlock: View {
    @Bindable var model: LifeBudgetModel
    let spent: Double
    @FocusState private var focus: Field?

    private enum Field { case amount, label }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            FuelHeading(String(localized: "budget.paid", defaultValue: "Paid so far"))
            Text(Kitchen.paid(spent)).font(.system(size: 34, weight: .light)).tracking(-0.8).monospacedDigit().foregroundStyle(HomeTheme.day.ink)
            HStack(spacing: 10) {
                field(String(localized: "budget.paid.amount", defaultValue: "CHF"), text: $model.paidText, focus: .amount).keyboardType(.decimalPad).frame(width: 110)
                field(String(localized: "budget.paid.where", defaultValue: "Where, or what"), text: $model.paidLabel, focus: .label)
            }
            if model.paid != nil {
                PlanPill(title: String(localized: "budget.paid.add", defaultValue: "Add what I paid"), busy: model.adding) {
                    focus = nil
                    Task { await model.addPaid() }
                }
            }
        }
    }

    private func field(_ prompt: String, text: Binding<String>, focus field: Field) -> some View {
        TextField(prompt, text: text)
            .font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
            .focused($focus, equals: field)
            .padding(.horizontal, 18)
            .frame(minHeight: 52)
            .modifier(HomeGlass(theme: .day, radius: 26))
            .contentShape(Capsule())
            .onTapGesture { focus = field }
    }
}

/// What makes food cost less without making meals smaller.
struct BudgetTips: View {
    private var tips: [String] {
        [
            String(localized: "budget.tip.beans", defaultValue: "Beans, lentils and eggs for part of your protein"),
            String(localized: "budget.tip.fish", defaultValue: "Tinned fish keeps the omega-3 and costs less"),
            String(localized: "budget.tip.fridge", defaultValue: "Use what is in the fridge before you shop"),
            String(localized: "budget.tip.season", defaultValue: "Vegetables in season, or frozen"),
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            FuelHeading(String(localized: "budget.tips", defaultValue: "What helps most"))
            ForEach(tips, id: \.self) { tip in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Image(systemName: "checkmark").font(.system(size: 14, weight: .semibold)).foregroundStyle(HomeTheme.day.green).accessibilityHidden(true)
                    Text(tip).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}
