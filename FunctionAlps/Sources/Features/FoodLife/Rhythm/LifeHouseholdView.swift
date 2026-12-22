import SwiftUI

/// "Who do you cook for?": people, portions and cooking time. It scales recipes and groceries, never the member's targets.
struct LifeHouseholdView: View {
    @Environment(AppDependencies.self) private var dependencies
    @State private var model = LifeEditModel(parts: [.household, .cooking])

    private var household: FoodHousehold { model.draft.household ?? .usual(adults: 1, children: 0) }
    private var cooking: CookingTime { model.draft.cooking ?? CookingTime(weekdayMinutes: 30, weekendMinutes: 45, prepWeekday: nil, prepMinutes: nil) }
    private var counted: Double { FoodHousehold.usual(adults: household.adults, children: household.children).portions }

    var body: some View {
        FuelScene(title: String(localized: "lifeHouse.title", defaultValue: "Who do you cook for?"), look: .green) {
            if model.phase == .ready { hero }
        } sheet: {
            if model.phase == .ready {
                people
                time
                what
                LifeSaveBar(title: String(localized: "lifeHouse.save", defaultValue: "Save my household"), model: model)
            } else {
                LifePhaseView(phase: model.phase) { Task { await load() } }
            }
        }
        .task { await load() }
    }

    /// What the page shows is what it saves, also when nothing was told yet.
    private func load() async {
        await model.load(dependencies)
        guard model.phase == .ready else { return }
        let people = household, minutes = cooking
        model.edit { life in
            life.household = people
            life.cooking = minutes
        }
    }

    // MARK: Portions

    private var hero: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                FuelNumber(value: Self.text(household.portions), unit: String(localized: "lifeHouse.portions", defaultValue: "portions"), size: 84)
                Spacer(minLength: 0)
                stepButtons
            }
            Text(household.portions == counted
                 ? String(localized: "lifeHouse.counted", defaultValue: "For each meal you share. A child counts for half.")
                 : String(localized: "lifeHouse.own", defaultValue: "Your own number for each meal you share."))
                .font(FATypography.sans(16, relativeTo: .body)).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            if household.portions != counted {
                FuelChip(title: String(localized: "lifeHouse.back", defaultValue: "Back to \(Self.text(counted))"), onDeep: true) { adjust { $0.portions = counted } }
            }
        }
        .padding(.top, 10)
    }

    private var stepButtons: some View {
        HStack(spacing: 10) {
            stepButton("minus", String(localized: "action.decrease", defaultValue: "Decrease"), enabled: household.portions > 0.5) { adjust { $0.portions -= 0.5 } }
            stepButton("plus", String(localized: "action.increase", defaultValue: "Increase"), enabled: household.portions < 20) { adjust { $0.portions += 0.5 } }
        }
    }

    private func stepButton(_ symbol: String, _ label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 16, weight: .semibold))
                .frame(width: 48, height: 48)
                .background(Color.white.opacity(0.16), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityLabel("\(label), \(String(localized: "lifeHouse.portions", defaultValue: "portions"))")
        .accessibilityValue(Self.text(household.portions))
    }

    private static func text(_ portions: Double) -> String { portions.formatted(.number.precision(.fractionLength(0...1))) }

    private func adjust(_ change: (inout FoodHousehold) -> Void) {
        var next = household
        change(&next)
        model.edit { $0.household = next }
    }

    // MARK: People

    private var people: some View {
        VStack(alignment: .leading, spacing: 16) {
            count(String(localized: "lifeHouse.adults", defaultValue: "Adults"), String(localized: "lifeHouse.adults.sub", defaultValue: "You included"), household.adults, 1...12) { delta in
                recount(adults: household.adults + delta, children: household.children)
            }
            count(String(localized: "lifeHouse.children", defaultValue: "Children"), nil, household.children, 0...12) { delta in
                recount(adults: household.adults, children: household.children + delta)
            }
        }
    }

    /// New people, new portions: a number the member set by hand belongs to the old table.
    private func recount(adults: Int, children: Int) {
        model.edit { $0.household = .usual(adults: adults, children: children) }
    }

    private func count(_ name: String, _ detail: String?, _ value: Int, _ range: ClosedRange<Int>, _ step: @escaping (Int) -> Void) -> some View {
        LifeSettingRow(title: name, detail: detail) {
            FuelStepper(label: name, value: "\(value)", canLess: value > range.lowerBound, canMore: value < range.upperBound, less: { step(-1) }, more: { step(1) })
        }
    }

    // MARK: Time

    private var time: some View {
        VStack(alignment: .leading, spacing: 14) {
            FuelHeading(String(localized: "lifeHouse.time", defaultValue: "Time to cook"))
            minutes(String(localized: "lifeHouse.weekdays", defaultValue: "On weekdays"), cooking.weekdayMinutes) { delta in setCooking { $0.weekdayMinutes += delta } }
            minutes(String(localized: "lifeHouse.weekends", defaultValue: "At the weekend"), cooking.weekendMinutes) { delta in setCooking { $0.weekendMinutes += delta } }
        }
    }

    private func minutes(_ name: String, _ value: Int, _ step: @escaping (Int) -> Void) -> some View {
        LifeSettingRow(title: name) {
            FuelStepper(label: name, value: String(localized: "action.minutes", defaultValue: "\(value) min"), canLess: value > 5, canMore: value < 180, less: { step(-5) }, more: { step(5) })
        }
    }

    private func setCooking(_ change: (inout CookingTime) -> Void) {
        var next = cooking
        change(&next)
        model.edit { $0.cooking = next }
    }

    private var what: some View {
        Text(String(localized: "lifeHouse.what", defaultValue: "Recipes and shopping lists grow with your table. Your own targets never do."))
            .font(FATypography.sans(16, relativeTo: .body)).lineSpacing(4).foregroundStyle(HomeTheme.day.ink2)
            .fixedSize(horizontal: false, vertical: true)
    }
}
