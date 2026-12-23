import SwiftUI

/// "Your 24 hours", folded: two amounts a line with a small bar of their colour, and one button, "Add something". It opens the things
/// that can go into the day; after one is added: repeat it, make it an action, done. Saving goes through the 24 hours page's draft.
struct HubDayCard: View {
    let day: DialDay
    /// Today's weekday: what is added goes into that day of the usual week.
    let weekday: Int
    let model: LifeEditModel

    private enum Step: Equatable {
        case folded, choosing
        case added(DayAddition, String)
    }

    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var step: Step = .folded
    @State private var preset: DayPreset = .workout
    @State private var sport: LifeTraining.Kind = .strength
    @State private var workout: String?
    @State private var slot: LifeMeal.Slot = .snack
    @State private var minute = DayAdd.nextQuarter(HomeClock.minuteOfDay())
    @State private var minutes = DayPreset.workout.usualMinutes
    @State private var repeating = false
    @State private var chosen: Set<Int> = []
    @State private var full = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(String(localized: "life.day.title", defaultValue: "Your 24 hours")).font(FATypography.display(27, relativeTo: .title2))
                .accessibilityAddTraits(.isHeader)
            amounts
            switch step {
            case .folded: addButton
            case .choosing: form
            case .added(let item, let name): done(item, name)
            }
            if let error = model.saveError { Text(error).font(FATypography.sans(14, relativeTo: .subheadline)).fixedSize(horizontal: false, vertical: true) }
        }
        .fuelGroundCard(.targets)
        .sensoryFeedback(.success, trigger: model.saves)
    }

    // MARK: The amounts

    private var amounts: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(DayShare.lines.indices, id: \.self) { i in
                HStack(alignment: .top, spacing: 12) {
                    ForEach(DayShare.lines[i], id: \.self) { kind in amount(DayShare.of(kind, day)) }
                    // A line with one amount keeps it in the left half.
                    if DayShare.lines[i].count == 1 { Color.clear.frame(maxWidth: .infinity).frame(height: 1) }
                }
            }
        }
    }

    private func amount(_ share: DayShare) -> some View {
        HStack(spacing: 12) {
            Capsule().fill(share.kind.tint).frame(width: 5, height: 38).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(share.kind.title).font(FATypography.sans(14, relativeTo: .subheadline))
                Text(share.amount).font(FATypography.sans(21, relativeTo: .title3)).monospacedDigit()
            }
            .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: Folded

    private var addButton: some View {
        Button {
            full = false
            step = .choosing
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "plus").font(.system(size: 14, weight: .semibold)).accessibilityHidden(true)
                Text(String(localized: "hub.add.something", defaultValue: "Add something")).font(FATypography.sans(17, .semibold, relativeTo: .headline))
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Color.white.opacity(0.18), in: Capsule())
            .overlay { Capsule().strokeBorder(Color.white.opacity(0.35), lineWidth: 1) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: Choosing

    private var workouts: [WorkoutChoice] {
        var library: [WorkoutLibraryItem] = []
        if case .loaded(let items) = dependencies.training.library { library = items }
        return WorkoutChoice.list(entries: dependencies.schedule.entries, library: library)
    }

    private var item: DayAddition { DayAddition(preset: preset, sport: sport, slot: slot, minute: minute, minutes: minutes) }

    private var form: some View {
        VStack(alignment: .leading, spacing: 14) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: typeSize.isAccessibilitySize ? 2 : 4), spacing: 8) {
                ForEach(DayPreset.allCases) { kind in presetButton(kind) }
            }
            if preset == .workout { workoutPick }
            if preset == .meal {
                FuelFlow {
                    ForEach(LifeDayEdit.missingMeals(model.draft.day(weekday: weekday)), id: \.self) { meal in
                        HubPill(title: DayWords.meal(meal), on: slot == meal) { slot = meal }
                    }
                }
            }
            wheels
            if full {
                Text(String(localized: "hub.add.full", defaultValue: "This day is full. Take something off first, on the 24 hours page."))
                    .font(FATypography.sans(14, relativeTo: .subheadline)).fixedSize(horizontal: false, vertical: true)
            }
            FuelButton(title: String(localized: "hub.add", defaultValue: "Add to my day"), busy: model.saving, onDeep: true) { add() }
            Button { step = .folded } label: {
                Text(String(localized: "action.cancel", defaultValue: "Cancel")).font(FATypography.sans(15, .semibold, relativeTo: .subheadline))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .task { await dependencies.training.loadLibrary() }
    }

    private var workoutPick: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(workouts) { choice in
                    HubPill(title: choice.title, on: workout == choice.id) {
                        workout = choice.id
                        sport = choice.kind
                        minutes = preset.length(near: choice.minutes ?? preset.usualMinutes)
                    }
                }
                ForEach(LifeTraining.Kind.allCases.filter { $0 != .walk }, id: \.self) { kind in
                    HubPill(title: DayWords.sport(kind), on: workout == nil && sport == kind) {
                        workout = nil
                        sport = kind
                    }
                }
            }
        }
    }

    private func presetButton(_ kind: DayPreset) -> some View {
        let on = preset == kind
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return Button {
            preset = kind
            minutes = kind.usualMinutes
            full = false
        } label: {
            VStack(spacing: 6) {
                Image(systemName: kind.symbol).font(.system(size: 18)).accessibilityHidden(true)
                Text(kind.title).font(FATypography.sans(13, on ? .semibold : .regular, relativeTo: .footnote))
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, 3)
            .frame(maxWidth: .infinity, minHeight: 80)
            .background(kind.tint.opacity(on ? 0.8 : 0.34), in: shape)
            .overlay { shape.strokeBorder(Color.white.opacity(on ? 0.95 : 0.22), lineWidth: on ? 2 : 1) }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var wheels: some View {
        HStack(spacing: 6) {
            Picker(String(localized: "hub.wheel.time", defaultValue: "Time"), selection: $minute) {
                ForEach(Array(stride(from: 0, to: DialClock.day, by: DialClock.step)), id: \.self) { Text(DialClock.text($0)).tag($0) }
            }
            .pickerStyle(.wheel)
            .frame(maxWidth: .infinity)
            .frame(height: 130)
            .clipped()
            if !preset.lengths.isEmpty {
                Picker(String(localized: "hub.wheel.length", defaultValue: "Length"), selection: $minutes) {
                    ForEach(preset.lengths, id: \.self) { Text(DialWords.duration($0)).tag($0) }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: .infinity)
                .frame(height: 130)
                .clipped()
            }
        }
        .environment(\.colorScheme, .dark)
    }

    private func name(_ addition: DayAddition) -> String {
        switch addition.preset {
        case .workout: workouts.first { $0.id == workout }?.title ?? DayWords.sport(addition.sport)
        case .meal: DayWords.meal(addition.slot)
        case .snack, .walk, .breath, .quiet, .journal: addition.preset.title
        }
    }

    private func add() {
        let next = item
        guard next.fits(model.draft.day(weekday: weekday)) else {
            full = true
            return
        }
        let title = name(next)
        model.edit { life in life = DayAdd.add(next, on: [weekday], in: life) }
        Task {
            if await model.save() {
                step = .added(next, title)
                repeating = false
            }
        }
    }

    // MARK: Added

    private func done(_ addition: DayAddition, _ title: String) -> some View {
        let time = DialClock.text(addition.minute)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(HomeTheme.day.ink)
                    .frame(width: 32, height: 32).background(Color.white, in: Circle()).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "\(title), \(time)").font(FATypography.display(22, relativeTo: .title3))
                    Text(String(localized: "hub.added", defaultValue: "Added to your usual \(DayWords.weekday(weekday))"))
                        .font(FATypography.sans(15, relativeTo: .callout))
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            FuelFlow {
                HubPill(title: String(localized: "hub.repeat", defaultValue: "Repeat it"), on: repeating) {
                    repeating.toggle()
                    chosen = [weekday]
                }
                HubPill(title: String(localized: "hub.action", defaultValue: "Make it an action")) { router.push(.actionBank) }
            }
            if repeating {
                HubWeekdays(chosen: $chosen)
                FuelButton(title: String(localized: "hub.repeat.save", defaultValue: "Repeat on these days"), busy: model.saving, onDeep: true) { repeatIt(addition) }
                    .disabled(chosen.subtracting([weekday]).isEmpty)
            }
            FuelButton(title: String(localized: "action.done", defaultValue: "Done"), onDeep: true) { step = .folded }
        }
    }

    private func repeatIt(_ addition: DayAddition) {
        let days = chosen.sorted()
        model.edit { life in life = DayAdd.add(addition, on: days, in: life) }
        Task { if await model.save() { repeating = false } }
    }
}
