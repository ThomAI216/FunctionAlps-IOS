import SwiftUI

/// When do you train? What the practice planned comes first and is only read here, then the member's own sessions, then the
/// movement breaks between them.
struct RhythmTrainingStep: View {
    let model: LifeEditModel
    let progress: String?
    let next: () -> Void
    let back: (() -> Void)?
    /// The own session that is open to change.
    @State private var open: Session?

    private struct Session: Hashable { let weekday: Int; let index: Int }

    private var life: FoodLife { model.draft }
    private var training: [Int] { (1...7).filter { !life.day(weekday: $0).training.isEmpty } }

    var body: some View {
        OrbiAskPage(title: String(localized: "rhythm.training.title", defaultValue: "When do you train?"),
                    subtitle: model.source("training") ?? String(localized: "rhythm.training.subtitle", defaultValue: "Tap the days, then set the time."),
                    progress: progress, onBack: back) {
            RhythmPracticePlan(model: model)
            VStack(alignment: .leading, spacing: 18) {
                WeekdayStrip(on: Set(training), meaning: String(localized: "rhythm.training.day", defaultValue: "Training day")) { flip($0) }
                own
            }
            RhythmBreaks(model: model)
            RhythmNextButton(title: RhythmNextButton.next, action: next)
        }
    }

    private var own: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(training, id: \.self) { weekday in
                ForEach(Array(life.day(weekday: weekday).training.enumerated()), id: \.offset) { index, session in
                    row(Session(weekday: weekday, index: index), session)
                }
            }
            if training.isEmpty {
                Text(String(localized: "rhythm.training.none", defaultValue: "No training for now. That's fine, your meals are spread evenly."))
                    .font(FATypography.sans(16, relativeTo: .body)).lineSpacing(4).foregroundStyle(HomeTheme.day.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder
    private func row(_ place: Session, _ session: LifeTraining) -> some View {
        let isOpen = open == place
        VStack(alignment: .leading, spacing: 14) {
            LifeSettingRow(title: DayWords.weekday(place.weekday), detail: RhythmWords.session(session)) {
                FuelStepper(label: "\(DayWords.weekday(place.weekday)), \(RhythmWords.session(session))", value: session.at,
                            less: { move(place, -15) }, more: { move(place, 15) })
            }
            RhythmTextButton(title: isOpen ? String(localized: "action.done", defaultValue: "Done") : RhythmWords.change,
                             label: isOpen ? nil : RhythmWords.change + ", " + DayWords.weekday(place.weekday) + " " + session.at) {
                open = isOpen ? nil : place
            }
            .padding(.top, -14)
            if isOpen { editor(place, session) }
        }
    }

    private func editor(_ place: Session, _ session: LifeTraining) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            FuelFlow {
                ForEach(LifeTraining.Kind.allCases, id: \.self) { kind in
                    FuelChip(title: DayWords.sport(kind), on: session.kind == kind) { change(place) { $0.kind = kind } }
                }
            }
            LifeSettingRow(title: String(localized: "lifeSport.howLong", defaultValue: "How long")) {
                FuelStepper(label: String(localized: "lifeSport.howLong", defaultValue: "How long"), value: DialWords.duration(session.minutes),
                            canLess: session.minutes > 10, canMore: session.minutes < 300,
                            less: { change(place) { $0.minutes = max(10, $0.minutes - 5) } }, more: { change(place) { $0.minutes = min(300, $0.minutes + 5) } })
            }
            FuelFlow(spacing: 22) {
                if life.day(weekday: place.weekday).training.count < LifeDayEdit.maxTraining {
                    RhythmTextButton(title: String(localized: "rhythm.training.another", defaultValue: "Another one that day")) { add(place.weekday) }
                }
                RhythmTextButton(title: String(localized: "lifeSport.remove", defaultValue: "Remove this training")) { remove(place) }
            }
        }
        .padding(.bottom, 10)
    }

    // MARK: Changes

    private func flip(_ weekday: Int) {
        open = nil
        model.edit { life in
            life.editDays([weekday]) { day in day.training = day.training.isEmpty ? [LifeSession.usual(on: weekday).training] : [] }
        }
    }

    private func change(_ place: Session, _ edit: (inout LifeTraining) -> Void) {
        model.edit { life in
            life.editDays([place.weekday]) { day in
                guard day.training.indices.contains(place.index) else { return }
                edit(&day.training[place.index])
            }
        }
    }

    private func move(_ place: Session, _ delta: Int) {
        change(place) { $0.at = RhythmClock.shift($0.at, by: delta) }
    }

    private func add(_ weekday: Int) {
        model.edit { life in life.editDays([weekday]) { $0 = LifeSession.another(on: $0) } }
        open = Session(weekday: weekday, index: life.day(weekday: weekday).training.count - 1)
    }

    private func remove(_ place: Session) {
        open = nil
        model.edit { life in
            life.editDays([place.weekday]) { day in
                guard day.training.indices.contains(place.index) else { return }
                day.training.remove(at: place.index)
            }
        }
    }
}

/// The workouts of the coming week that the practice put in the calendar. The server lays them over the days; nothing here
/// changes them.
struct RhythmPracticePlan: View {
    let model: LifeEditModel

    private struct Planned: Identifiable {
        let id: String
        let weekday: Int
        let session: LifeTraining
    }

    private var planned: [Planned] {
        (model.preview?.days ?? []).flatMap { day in
            day.training.enumerated().filter { $0.element.isPractice }.map { Planned(id: "\(day.date)-\($0.offset)", weekday: day.weekday, session: $0.element) }
        }
    }

    var body: some View {
        let list = planned
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    FuelHeading(String(localized: "rhythm.training.practice", defaultValue: "From your practitioner"))
                    LifeSourceLine(text: String(localized: "lifeSport.practice", defaultValue: "Workouts your practice schedules are added on their day by themselves."))
                }
                ForEach(list) { one in
                    LifeFigureRow(figure: one.session.at, title: RhythmWords.session(one.session), detail: DayWords.weekday(one.weekday))
                }
            }
        } else if model.previewFailed {
            LifePreviewFailed { model.askPreview(after: .zero) }
        }
    }
}

/// "Movement breaks": on or off, how many a day, on which days. Where they stand is worked out (`MovementBreaks`).
struct RhythmBreaks: View {
    let model: LifeEditModel

    private var life: FoodLife { model.draft }
    private var days: [Int] { MovementBreaks.weekdays(in: life) }
    private var count: Int { MovementBreaks.perDay(life) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Toggle(isOn: Binding(get: { !days.isEmpty }, set: { on in set(on ? 3 : 0, on: Array(1...7)) })) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(String(localized: "rhythm.breaks.title", defaultValue: "Movement breaks")).font(FATypography.display(25, relativeTo: .title2))
                    Text(String(localized: "rhythm.breaks.sub", defaultValue: "Five minutes to move, spread between your meals and your sessions"))
                        .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .tint(HomeTheme.day.button)
            if let first = days.first {
                LifeSettingRow(title: String(localized: "rhythm.breaks.perDay", defaultValue: "A day"), detail: MovementBreaks.breaks(on: life.day(weekday: first)).joined(separator: ", ")) {
                    FuelStepper(label: String(localized: "rhythm.breaks.title", defaultValue: "Movement breaks"), value: "\(count)",
                                canLess: count > 1, canMore: count < MovementBreaks.most,
                                less: { set(count - 1, on: days) }, more: { set(count + 1, on: days) })
                }
                WeekdayStrip(on: Set(days), meaning: String(localized: "rhythm.breaks.title", defaultValue: "Movement breaks")) { weekday in
                    set(days.contains(weekday) ? 0 : count, on: [weekday])
                }
            }
        }
    }

    private func set(_ count: Int, on weekdays: [Int]) {
        model.edit { $0 = MovementBreaks.setting(count, on: weekdays, in: $0) }
    }
}
