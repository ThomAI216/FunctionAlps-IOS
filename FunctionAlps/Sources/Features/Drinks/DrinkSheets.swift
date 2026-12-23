import SwiftUI

/// Any drink: searched or found in its group, then its size and its time. A name the list does not know is kept as their own.
struct DrinkAddSheet: View {
    let service: DrinksService
    /// Where it goes unless they choose the other day.
    let day: String
    var via: DrinkDraft.Via = .app
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var group: DrinkGroup?
    @State private var chosen: Choice?

    /// A drink of the list, or a name of their own.
    private enum Choice: Equatable { case kind(DrinkKind), own(String) }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 24) {
                if let chosen { amount(chosen) } else { list }
            }
            .padding(24)
            .padding(.top, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(HomeTheme.day.sheetTop.ignoresSafeArea())
        .preferredColorScheme(.light)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        #if DEBUG
        .task { if ShowcaseDrinks.opensAmount { chosen = service.kind("cappuccino").map(Choice.kind) } }
        #endif
    }

    // MARK: Which one

    private var typed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    @ViewBuilder
    private var list: some View {
        let found = DrinkLogic.search(service.catalogue, text: text, group: group, groupName: DrinkWords.group)
        Text(String(localized: "drinks.add", defaultValue: "Add a drink")).font(FATypography.display(30, relativeTo: .title)).foregroundStyle(HomeTheme.day.ink)
            .accessibilityAddTraits(.isHeader)
        field
        if typed.isEmpty { groups }
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(found) { kind in
                row(kind.name(french: Kitchen.french), detail: kind.sizes.first.map { DrinkWords.size($0) }) { chosen = .kind(kind) }
                PlanHairline()
            }
            if !typed.isEmpty {
                let own = String(typed.prefix(60))
                row(String(localized: "drinks.own", defaultValue: "Add “\(own)”"), detail: String(localized: "drinks.own.detail", defaultValue: "Your own drink, without figures")) { chosen = .own(own) }
            }
        }
    }

    private var field: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .medium)).foregroundStyle(HomeTheme.day.green).accessibilityHidden(true)
            TextField(String(localized: "drinks.search", defaultValue: "Coffee, water, something else"), text: $text)
                .font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                .autocorrectionDisabled()
        }
        .padding(.horizontal, 20)
        .frame(minHeight: 56)
        .modifier(HomeGlass(theme: .day, radius: 28))
    }

    private var groups: some View {
        FuelFlow {
            ForEach(DrinkGroup.allCases, id: \.self) { option in
                FuelChip(title: DrinkWords.group(option), on: group == option) { group = group == option ? nil : option }
            }
        }
    }

    private func row(_ name: String, detail: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                if let detail { Text(detail).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted) }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    // MARK: How much and when

    private func amount(_ choice: Choice) -> some View {
        let kind: DrinkKind? = if case .kind(let kind) = choice { kind } else { nil }
        let own: String? = if case .own(let name) = choice { name } else { nil }
        return DrinkForm(
            title: own ?? kind?.name(french: Kitchen.french) ?? "", sizes: kind?.sizes ?? DrinkLogic.ownSizes, ml: kind?.usualMl ?? 250,
            time: service.now(), day: day, service: service, action: String(localized: "action.add", defaultValue: "Add")
        ) { ml, at, onDay in
            // Now, untouched: the server's clock says when.
            let same = onDay == service.todayKey && abs(at.timeIntervalSince(service.now())) < 120
            let draft = DrinkDraft(key: kind?.key, label: own, ml: ml, at: same ? nil : at, via: via)
            if await service.add(draft, day: onDay) { dismiss() }
        } other: {
            Button { chosen = nil } label: {
                Text(String(localized: "drinks.another", defaultValue: "Choose another drink")).font(FATypography.sans(16, .medium, relativeTo: .body))
                    .foregroundStyle(HomeTheme.day.green)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

/// One drink they had, opened: another amount, another time, or not at all.
struct DrinkEditSheet: View {
    let drink: Drink
    let day: String
    let service: DrinksService
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView(showsIndicators: false) {
            DrinkForm(
                title: drink.name(french: Kitchen.french), sizes: service.kind(drink.key)?.sizes ?? DrinkLogic.ownSizes, ml: drink.ml,
                time: drink.takenAt, day: day, service: service, action: String(localized: "action.save", defaultValue: "Save")
            ) { ml, at, onDay in
                if await service.update(drink, ml: ml, at: at, day: day, to: onDay) { dismiss() }
            } other: {
                Button { Task { if await service.remove(drink) { dismiss() } } } label: {
                    Text(String(localized: "rhythm.meals.remove", defaultValue: "Remove")).font(FATypography.sans(16, .medium, relativeTo: .body))
                        .foregroundStyle(HomeTheme.day.ink)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(24)
            .padding(.top, 12)
        }
        .background(HomeTheme.day.sheetTop.ignoresSafeArea())
        .preferredColorScheme(.light)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
}

/// The size in words with its ml, the exact amount, the time, and one button.
struct DrinkForm<Other: View>: View {
    let title: String
    let sizes: [DrinkSize]
    let service: DrinksService
    let action: String
    let onSave: (Int, Date, String) async -> Void
    let other: Other
    @State private var ml: Int
    @State private var time: Date
    @State private var day: String
    @State private var saving = false

    init(title: String, sizes: [DrinkSize], ml: Int, time: Date, day: String, service: DrinksService, action: String,
         onSave: @escaping (Int, Date, String) async -> Void, @ViewBuilder other: () -> Other) {
        self.title = title
        self.sizes = sizes
        self.service = service
        self.action = action
        self.onSave = onSave
        self.other = other()
        _ml = State(initialValue: ml)
        // The picker works on today's date; the chosen day is put back when it is saved.
        _time = State(initialValue: DrinkClock.onToday(time, now: service.now()))
        _day = State(initialValue: day)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            Text(title).font(FATypography.display(30, relativeTo: .title)).foregroundStyle(HomeTheme.day.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            size
            when
            if let message = service.message { PlanWarning(text: message) }
            VStack(spacing: 6) {
                FuelButton(title: action, busy: saving) { save() }
                other
            }
            .disabled(saving)
        }
    }

    private var size: some View {
        VStack(alignment: .leading, spacing: 14) {
            FuelHeading(String(localized: "drinks.howMuch", defaultValue: "How much"))
            FuelFlow {
                ForEach(sizes, id: \.self) { option in
                    FuelChip(title: DrinkWords.size(option), on: ml == option.ml) { ml = option.ml }
                }
            }
            FuelStepper(label: String(localized: "drinks.howMuch", defaultValue: "How much"), value: DrinkWords.ml(ml), canLess: ml > 10, canMore: ml < 3000,
                        less: { ml = DrinkLogic.step(ml, up: false) }, more: { ml = DrinkLogic.step(ml, up: true) })
        }
    }

    private var when: some View {
        VStack(alignment: .leading, spacing: 14) {
            FuelHeading(String(localized: "drinks.when", defaultValue: "When"))
            FuelFlow {
                FuelChip(title: String(localized: "day.today", defaultValue: "Today"), on: day == service.todayKey) { day = service.todayKey }
                FuelChip(title: String(localized: "day.yesterday", defaultValue: "Yesterday"), on: day == service.yesterdayKey) { day = service.yesterdayKey }
                DatePicker(String(localized: "track.time.label", defaultValue: "Time"), selection: $time,
                           in: DrinkClock.range(today: day == service.todayKey, now: service.now()), displayedComponents: .hourAndMinute)
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .tint(HomeTheme.day.green)
                    .frame(minHeight: 44)
            }
        }
    }

    private func save() {
        guard !saving else { return }
        saving = true
        Task {
            await onSave(ml, DrinkLogic.date(day: day, time: time, now: service.now()), day)
            saving = false
        }
    }
}

private enum DrinkClock {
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
