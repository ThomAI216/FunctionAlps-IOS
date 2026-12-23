import SwiftUI

/// Any drink: searched or found in its group, then its size, how many of them and when. A name the list does not know is kept as their own.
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
            .steadyWidth()
        }
        // The list and the amount are two pages: each opens at its top.
        .id(chosen == nil)
        .scrollDismissesKeyboard(.interactively)
        .background(HomeTheme.day.sheetTop.ignoresSafeArea())
        .preferredColorScheme(.light)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        #if DEBUG
        .task { if let key = ShowcaseDrinks.opens { chosen = service.kind(key).map(Choice.kind) } }
        #endif
    }

    // MARK: Which one

    private var typed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    @ViewBuilder
    private var list: some View {
        let found = DrinkLogic.search(service.catalogue, text: text, group: group, groupName: DrinkWords.group)
        DrinkAddedLine(service: service)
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
                FuelChip(title: DrinkWords.group(option), on: group == option) { pick(option) }
            }
        }
    }

    /// A family of one opens at once: maté is one tap away.
    private func pick(_ option: DrinkGroup) {
        let kinds = service.catalogue.filter { $0.group == option }
        if kinds.count == 1, let only = kinds.first { chosen = .kind(only) } else { group = group == option ? nil : option }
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
        let start = DrinkAmount(ml: kind?.usualMl ?? 250, servings: kind?.servings(kind?.sizes.first))
        return VStack(alignment: .leading, spacing: 18) {
            Button { chosen = nil } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.left").font(.system(size: 14, weight: .semibold)).accessibilityHidden(true)
                    Text(String(localized: "drinks.all", defaultValue: "All drinks")).font(FATypography.sans(16, .medium, relativeTo: .body))
                }
                .foregroundStyle(HomeTheme.day.green)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            DrinkForm(title: own ?? kind?.name(french: Kitchen.french) ?? "", kind: kind, start: start, time: service.now(), day: day, service: service, several: true,
                      action: String(localized: "action.add", defaultValue: "Add")) { amount, times, onDay in
                if await save(amount, times, onDay, key: kind?.key, label: own) { dismiss() }
            } other: { amount, times, onDay in
                DrinkQuietButton(title: String(localized: "drinks.addAnother", defaultValue: "Add, then another drink")) {
                    guard await save(amount, times, onDay, key: kind?.key, label: own) else { return }
                    text = ""
                    group = nil
                    chosen = nil
                }
            }
        }
    }

    private func save(_ amount: DrinkAmount, _ times: [Date], _ onDay: String, key: String?, label: String?) async -> Bool {
        let drafts = times.map { at in
            // Now, untouched: the server's clock says when.
            let same = onDay == service.todayKey && abs(at.timeIntervalSince(service.now())) < 120
            return DrinkDraft(key: key, label: label, ml: amount.ml, servings: amount.servings, at: same ? nil : at, via: via)
        }
        return await service.add(drafts, day: onDay)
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
            DrinkForm(title: drink.name(french: Kitchen.french), kind: service.kind(drink.key), start: DrinkAmount(ml: drink.ml, servings: drink.servings),
                      time: drink.takenAt, day: day, service: service, several: false, action: String(localized: "action.save", defaultValue: "Save")) { amount, times, onDay in
                guard let at = times.last else { return }
                let servings = amount.servings == drink.servings && amount.ml == drink.ml ? nil : amount.servings
                if await service.update(drink, ml: amount.ml, servings: servings, at: at, day: day, to: onDay) { dismiss() }
            } other: { _, _, _ in
                DrinkQuietButton(title: String(localized: "rhythm.meals.remove", defaultValue: "Remove")) { if await service.remove(drink) { dismiss() } }
            }
            .padding(24)
            .padding(.top, 12)
            .steadyWidth()
        }
        .background(HomeTheme.day.sheetTop.ignoresSafeArea())
        .preferredColorScheme(.light)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
}
