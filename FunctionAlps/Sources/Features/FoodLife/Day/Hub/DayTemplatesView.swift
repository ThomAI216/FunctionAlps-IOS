import SwiftUI

/// "Start from a template": six ready days, the weekdays to put one on, and "Use", which saves it to the member's week.
struct DayTemplatesView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(\.dismiss) private var dismiss
    @State private var model = LifeEditModel(parts: [.sleep, .meals, .places, .work, .training, .moments])
    @State private var chosen: DayTemplate = .workAtHome
    @State private var weekdays: Set<Int> = [1, 2, 3, 4, 5]

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    head
                    if model.phase == .ready {
                        ForEach(DayTemplate.allCases) { template in card(template) }
                        repeatOn
                        use
                    } else {
                        LifePhaseView(phase: model.phase) { Task { await model.load(dependencies) } }
                    }
                    Color.clear.frame(height: 1).id(FuelSceneAnchor.bottom)
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, FASpacing.navBarClearance)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            #if DEBUG
            .task { await Showcase.scrollScene(proxy) }
            #endif
        }
        .foregroundStyle(HomeTheme.day.ink)
        .fuelSheet()
        .toolbar(.hidden, for: .navigationBar)
        .task(id: dependencies.foodLife.version) { await model.load(dependencies) }
        .sensoryFeedback(.success, trigger: model.saves)
    }

    private var head: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left").font(.system(size: 16, weight: .semibold))
                    .frame(width: 44, height: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "action.back", defaultValue: "Go back"))
            Text(String(localized: "template.title", defaultValue: "Start from a template")).font(FATypography.display(34, relativeTo: .largeTitle))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(String(localized: "template.sub", defaultValue: "Take one, choose your days, and change what you like afterwards."))
                .font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(HomeTheme.day.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 4)
    }

    private func look(_ template: DayTemplate) -> FuelGround.Look {
        switch template {
        case .activeMorning: .sport
        case .calmMorning: .targets
        case .workAtHome: .green
        case .officeDay: .night
        case .softEvening: .violet
        case .weekend: .digest
        }
    }

    private func card(_ template: DayTemplate) -> some View {
        let on = chosen == template
        let day = template.day(over: model.draft.day(weekday: 1))
        return Button { chosen = template } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(template.name).font(FATypography.display(25, relativeTo: .title2))
                    Spacer(minLength: 8)
                    if on { Image(systemName: "checkmark.circle.fill").font(.system(size: 20)).accessibilityHidden(true) }
                }
                DayStrip(day: DialDay(day)).frame(height: 56)
                Text(template.line).font(FATypography.sans(15, relativeTo: .callout))
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .fuelGroundCard(look(template))
            .overlay { RoundedRectangle(cornerRadius: 34, style: .continuous).strokeBorder(HomeTheme.day.green.opacity(on ? 1 : 0), lineWidth: 3) }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    private var repeatOn: some View {
        VStack(alignment: .leading, spacing: 12) {
            FuelHeading(String(localized: "template.repeat", defaultValue: "Repeat it on"))
            WeekdayStrip(on: weekdays) { weekday in
                if weekdays.contains(weekday) { weekdays.remove(weekday) } else { weekdays.insert(weekday) }
            }
            FuelFlow {
                FuelChip(title: String(localized: "hub.days.weekdays", defaultValue: "Weekdays")) { weekdays = [1, 2, 3, 4, 5] }
                FuelChip(title: String(localized: "hub.days.weekend", defaultValue: "Weekend")) { weekdays = [6, 7] }
                FuelChip(title: String(localized: "life.days.every", defaultValue: "Every day")) { weekdays = [1, 2, 3, 4, 5, 6, 7] }
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, 8)
    }

    private var use: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let error = model.saveError { LifeNoticeLine(text: error, caution: true) }
            FuelButton(title: String(localized: "template.use", defaultValue: "Use \(chosen.name)"), busy: model.saving) { save() }
                .disabled(weekdays.isEmpty)
                .opacity(weekdays.isEmpty ? 0.4 : 1)
        }
        .padding(.horizontal, 4)
    }

    private func save() {
        let template = chosen, days = weekdays.sorted()
        model.edit { life in life = template.applied(to: life, on: days) }
        Task { if await model.save() { dismiss() } }
    }
}
