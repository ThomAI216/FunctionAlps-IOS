import SwiftUI

/// How much of a drink: its ml, and how many espressos (or spoons of matcha) are in it. Nil servings = not counted that way.
struct DrinkAmount: Equatable, Sendable {
    var ml: Int
    var servings: Double?
}

/// The size in words with its ml, the exact amount on plus, minus and a wheel, the espressos of a coffee, how many of them and when.
struct DrinkForm<Other: View>: View {
    let title: String
    let kind: DrinkKind?
    let service: DrinksService
    /// Several of the same at once, each with its own time.
    let several: Bool
    let action: String
    let onSave: (DrinkAmount, [Date], String) async -> Void
    /// Stands under the button, with what would be saved.
    let other: (DrinkAmount, [Date], String) -> Other
    @State private var amount: DrinkAmount
    /// Earliest first.
    @State private var times: [Date]
    @State private var day: String
    @State private var saving = false
    private let wheel: [Double]

    init(title: String, kind: DrinkKind?, start: DrinkAmount, time: Date, day: String, service: DrinksService, several: Bool, action: String,
         onSave: @escaping (DrinkAmount, [Date], String) async -> Void, @ViewBuilder other: @escaping (DrinkAmount, [Date], String) -> Other) {
        self.title = title
        self.kind = kind
        self.service = service
        self.several = several
        self.action = action
        self.onSave = onSave
        self.other = other
        wheel = DrinkLogic.wheel(with: start.ml).map(Double.init)
        _amount = State(initialValue: start)
        // The picker works on today's date; the chosen day is put back when it is saved.
        _times = State(initialValue: [DrinkClock.onToday(time, now: service.now())])
        _day = State(initialValue: day)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            Text(title).font(FATypography.display(30, relativeTo: .title)).foregroundStyle(HomeTheme.day.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            size
            when
            if let message = service.message { PlanWarning(text: message) }
            VStack(spacing: 6) {
                FuelButton(title: times.count > 1 ? action + " (\(times.count))" : action, busy: saving) { save() }
                other(amount, dated, day)
            }
            .disabled(saving || service.adding != nil)
        }
        #if DEBUG
        .task { if several, ShowcaseDrinks.opensSeveral { while times.count < 3 { times = DrinkLogic.oneMore(times) } } }
        #endif
    }

    // MARK: How much

    private var sizes: [DrinkSize] { kind?.sizes ?? DrinkLogic.ownSizes }

    private var size: some View {
        VStack(alignment: .leading, spacing: 12) {
            FuelHeading(String(localized: "drinks.howMuch", defaultValue: "How much"))
            FuelFlow {
                ForEach(sizes, id: \.self) { option in
                    FuelChip(title: DrinkWords.size(option), on: amount.ml == option.ml) { amount = DrinkAmount(ml: option.ml, servings: kind?.servings(option)) }
                }
            }
            VStack(spacing: 0) {
                FuelStepper(label: String(localized: "drinks.howMuch", defaultValue: "How much"), value: DrinkWords.ml(amount.ml), canLess: amount.ml > 10, canMore: amount.ml < 3000,
                            less: { amount.ml = DrinkLogic.step(amount.ml, up: false) }, more: { amount.ml = DrinkLogic.step(amount.ml, up: true) })
                RollingWheel(title: String(localized: "drinks.exact", defaultValue: "Exact amount"), values: wheel, height: 116, label: { DrinkWords.ml(Int($0)) }, selection: rolled)
            }
            .frame(maxWidth: .infinity)
            if kind?.countsEspressos == true, let shots = amount.servings {
                line(String(localized: "drinks.espressos", defaultValue: "Espressos in it"), value: DrinkWords.number(shots), canLess: shots > 1, canMore: shots < 6,
                     less: { amount.servings = max(1, shots.rounded(.up) - 1) }, more: { amount.servings = shots.rounded(.down) + 1 })
            }
        }
    }

    private var rolled: Binding<Double> { Binding(get: { Double(amount.ml) }, set: { amount.ml = Int($0) }) }

    private func line(_ title: String, value: String, canLess: Bool, canMore: Bool, less: @escaping () -> Void, more: @escaping () -> Void) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { lineTitle(title); Spacer(minLength: 8); FuelStepper(label: title, value: value, canLess: canLess, canMore: canMore, less: less, more: more) }
            VStack(alignment: .leading, spacing: 8) { lineTitle(title); FuelStepper(label: title, value: value, canLess: canLess, canMore: canMore, less: less, more: more) }
        }
    }

    private func lineTitle(_ text: String) -> some View {
        Text(text).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink).accessibilityHidden(true)
    }

    // MARK: When

    private var when: some View {
        VStack(alignment: .leading, spacing: 12) {
            FuelHeading(String(localized: "drinks.when", defaultValue: "When"))
            FuelFlow {
                FuelChip(title: String(localized: "day.today", defaultValue: "Today"), on: day == service.todayKey) { day = service.todayKey }
                FuelChip(title: String(localized: "day.yesterday", defaultValue: "Yesterday"), on: day == service.yesterdayKey) { day = service.yesterdayKey }
            }
            if several {
                line(String(localized: "drinks.howMany", defaultValue: "How many"), value: "\(times.count)", canLess: times.count > 1, canMore: times.count < DrinkLogic.most,
                     less: { times.removeFirst() }, more: { times = DrinkLogic.oneMore(times) })
            }
            FuelFlow {
                ForEach(times.indices, id: \.self) { index in
                    let number = index + 1
                    DatePicker(times.count > 1 ? String(localized: "drinks.time.number", defaultValue: "Time of number \(number)") : String(localized: "track.time.label", defaultValue: "Time"),
                               selection: time(index), in: DrinkClock.range(today: day == service.todayKey, now: service.now()), displayedComponents: .hourAndMinute)
                        .labelsHidden()
                        .datePickerStyle(.compact)
                        .tint(HomeTheme.day.green)
                        .frame(minHeight: 44)
                }
            }
        }
    }

    /// A row that has just gone may still be asked for its time.
    private func time(_ index: Int) -> Binding<Date> {
        Binding(get: { times.indices.contains(index) ? times[index] : service.now() }, set: { if times.indices.contains(index) { times[index] = $0 } })
    }

    private var dated: [Date] { times.map { DrinkLogic.date(day: day, time: $0, now: service.now()) } }

    private func save() {
        guard !saving else { return }
        saving = true
        Task {
            await onSave(amount, dated, day)
            saving = false
        }
    }
}

/// Words that act, under the button.
struct DrinkQuietButton: View {
    let title: String
    let action: () async -> Void

    var body: some View {
        Button { Task { await action() } } label: {
            Text(title).font(FATypography.sans(16, .medium, relativeTo: .body)).foregroundStyle(HomeTheme.day.green)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

enum DrinkClock {
    static func onToday(_ time: Date, now: Date) -> Date {
        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
        return Calendar.current.date(bySettingHour: c.hour ?? 12, minute: c.minute ?? 0, second: 0, of: now) ?? now
    }

    /// Today ends now; any other day is whole.
    static func range(today: Bool, now: Date) -> ClosedRange<Date> {
        let start = Calendar.current.startOfDay(for: now)
        return start...(today ? now : start.addingTimeInterval(86_340))
    }
}
