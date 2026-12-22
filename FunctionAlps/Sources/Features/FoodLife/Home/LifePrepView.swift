import SwiftUI

/// One hour of cooking for the days ahead: the steps on their minutes, then where every portion goes.
struct LifePrepView: View {
    @Environment(AppDependencies.self) private var dependencies
    @State private var model: LifePrepModel?
    @State private var open: String?

    var body: some View {
        page
            .task {
                if model == nil { model = LifePrepModel(service: dependencies.foodLife, auth: dependencies.auth) }
                await model?.load()
            }
    }

    @ViewBuilder
    private var page: some View {
        if let model, let plan = model.plan {
            DishScene(path: plan.dishes.first { RecipePhoto.canShow($0.imagePath) }?.imagePath, look: .energy, height: 400) {} hero: {
                hero(plan)
            } sheet: {
                sheet(plan, model: model)
            }
        } else {
            FuelScene(title: String(localized: "prep.title", defaultValue: "Cook ahead"), look: .energy) {
                KitchenSteam().frame(height: 96)
            } sheet: { waiting }
        }
    }

    @ViewBuilder
    private var waiting: some View {
        switch model?.state {
        case .failed(let error):
            KitchenProblem(title: String(localized: "prep.error", defaultValue: "I can't open your cooking hour"), message: error.userMessage) {
                Task { await model?.load() }
            }
        case .empty:
            KitchenProblem(title: String(localized: "prep.empty.title", defaultValue: "Nothing to cook ahead"),
                           message: String(localized: "prep.empty.line", defaultValue: "Choose a day and how long you want to cook. When your plan has dishes that keep, they appear here."))
            KitchenLink(title: String(localized: "prep.empty.link", defaultValue: "Your cooking time"),
                        line: String(localized: "prep.empty.linkLine", defaultValue: "The day, and how long"), route: .foodLife(.household))
        default:
            FALoadingState().frame(height: 200)
        }
    }

    // MARK: Top

    @ViewBuilder
    private func hero(_ plan: PrepPlan) -> some View {
        Text(title(plan)).font(FATypography.display(36, relativeTo: .largeTitle))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
        Text(summary(plan)).font(FATypography.sans(16, relativeTo: .body))
    }

    private func title(_ plan: PrepPlan) -> String {
        let time: String? = plan.minutes.map { minutes in
            minutes == 60 ? String(localized: "prep.oneHour", defaultValue: "One hour") : String(localized: "prep.minutes", defaultValue: "\(minutes) minutes")
        }
        guard let time else { return String(localized: "prep.title", defaultValue: "Cook ahead") }
        guard let day = plan.day else { return time }
        let weekday = PlanDates.weekday(day)
        return String(localized: "prep.titleOn", defaultValue: "\(time) on \(weekday)")
    }

    private func summary(_ plan: PrepPlan) -> String {
        let portions = Kitchen.portionsText(plan.dishes.reduce(0) { $0 + $1.portions })
        let count = plan.dishes.count
        let dishes = count == 1 ? String(localized: "prep.dish.one", defaultValue: "1 dish") : String(localized: "prep.dish.many", defaultValue: "\(count) dishes")
        return dishes + ", " + portions
    }

    // MARK: Sheet

    @ViewBuilder
    private func sheet(_ plan: PrepPlan, model: LifePrepModel) -> some View {
        let steps = model.steps
        if !steps.isEmpty { hour(steps, model: model) }
        section(String(localized: "prep.intoFridge", defaultValue: "Into the fridge"), model.shares.filter { $0.place == .fridge }, model: model)
        section(String(localized: "prep.intoFreezer", defaultValue: "Into the freezer"), model.shares.filter { $0.place == .freezer }, model: model)
        KitchenNote(String(localized: "prep.note", defaultValue: "Fridge portions are for the next three days. Everything later comes from the freezer."))
        if let message = model.errorMessage {
            PlanNotice(message: message) { model.errorMessage = nil }
        }
        if model.done {
            Label(String(localized: "prep.done", defaultValue: "All put away. Enjoy your week."), systemImage: "checkmark")
                .font(FATypography.sans(17, .semibold, relativeTo: .headline)).foregroundStyle(HomeTheme.day.green)
            KitchenLink(title: String(localized: "pantry.title", defaultValue: "At home"), line: String(localized: "prep.done.link", defaultValue: "Your portions are there now"), route: .foodLife(.pantry))
        } else {
            FuelButton(title: String(localized: "prep.button", defaultValue: "It is cooked, put it away"), busy: model.saving) { Task { await model.putAway() } }
        }
    }

    private func hour(_ steps: [PrepLogic.Step], model: LifePrepModel) -> some View {
        let done = steps.filter { model.ticked.contains($0.id) }.count
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                FuelHeading(String(localized: "prep.steps", defaultValue: "Step by step"))
                Text(String(localized: "prep.stepsDone", defaultValue: "\(done) of \(steps.count)"))
                    .font(FATypography.sans(15, relativeTo: .subheadline)).monospacedDigit().foregroundStyle(HomeTheme.day.muted)
                    .fixedSize()
            }
            ForEach(steps) { step in
                PrepStepRow(step: step, done: model.ticked.contains(step.id)) { model.tick(step) }
                if step.id != steps.last?.id { PlanHairline() }
            }
        }
    }

    @ViewBuilder
    private func section(_ title: String, _ shares: [PrepLogic.Share], model: LifePrepModel) -> some View {
        if !shares.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                FuelHeading(title)
                ForEach(shares) { share in
                    PrepShareRow(share: share, portions: model.portions(share), stored: model.stored.contains(share.id), open: open == share.id && !model.saving,
                                 onOpen: { open = open == share.id ? nil : share.id },
                                 onPortions: { model.setPortions($0, share) },
                                 onMove: { model.move(share); open = nil })
                    if share.id != shares.last?.id { PlanHairline() }
                }
            }
        }
    }
}

/// One step of the hour: about when, what, and its tick. The whole line is the tick.
private struct PrepStepRow: View {
    let step: PrepLogic.Step
    let done: Bool
    let onTick: () -> Void

    var body: some View {
        Button(action: onTick) {
            HStack(alignment: .top, spacing: 14) {
                Text(verbatim: "\(step.at)′").font(.system(size: 28, weight: .light)).monospacedDigit().foregroundStyle(HomeTheme.day.green)
                    .frame(width: 58, alignment: .leading)
                    .accessibilityLabel(String(localized: "prep.minute.a11y", defaultValue: "At minute \(step.at)"))
                VStack(alignment: .leading, spacing: 4) {
                    Text(step.text).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink).strikethrough(done)
                    Text(step.dish).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                KitchenTick(on: done).padding(.top, 3)
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
            .opacity(done ? 0.55 : 1)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(done ? .isSelected : [])
    }
}

/// A dish on its way to the fridge or the freezer; a tap opens its portions and its place.
private struct PrepShareRow: View {
    let share: PrepLogic.Share
    let portions: Double
    let stored: Bool
    let open: Bool
    let onOpen: () -> Void
    let onPortions: (Double) -> Void
    let onMove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: onOpen) {
                HStack(spacing: 14) {
                    DishThumb(path: share.dish.imagePath, size: 76)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(share.dish.title).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                        if !share.dates.isEmpty {
                            Text(Kitchen.days(share.dates)).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                        }
                        if stored {
                            Text(String(localized: "prep.stored", defaultValue: "Put away")).font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.green)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: Kitchen.portions(portions)).font(.system(size: 32, weight: .light)).monospacedDigit().foregroundStyle(HomeTheme.day.ink)
                        .accessibilityLabel(Kitchen.portionsText(portions))
                }
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(stored)
            .accessibilityHint(String(localized: "prep.share.hint", defaultValue: "Change the portions or the place"))
            if open && !stored { controls }
        }
    }

    private var controls: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { stepper; Spacer(minLength: 0); place }
            VStack(alignment: .leading, spacing: 10) { stepper; place }
        }
        .padding(.bottom, 10)
    }

    private var stepper: some View {
        FuelStepper(label: String(localized: "recipe.portions", defaultValue: "Portions"), value: Kitchen.portions(portions), canLess: portions > 0, canMore: portions < 24,
                    less: { onPortions(max(0, portions - 1)) }, more: { onPortions(portions + 1) })
    }

    private var place: some View {
        FuelChip(title: share.place == .fridge
            ? String(localized: "prep.toFreezer", defaultValue: "To the freezer")
            : String(localized: "prep.toFridge", defaultValue: "To the fridge"), action: onMove)
            .fixedSize()
    }
}
