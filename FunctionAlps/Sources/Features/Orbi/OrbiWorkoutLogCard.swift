import SwiftUI

/// A workout they told, with every exercise: looked over, changed with a finger or with words, then one yes.
struct OrbiWorkoutLogCard: View {
    let model: OrbiModel
    let card: OrbiCard
    let log: OrbiWorkoutLog
    /// The exercise whose numbers are open.
    @State private var open: Int?
    @State private var times = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Saved, it can still be put right with words, or taken back.
    private var changes: Bool { card.state == .asks }

    var body: some View {
        OrbiDeepCard(tone: .move) {
            VStack(alignment: .leading, spacing: 0) {
                head
                ForEach(Array(log.exercises.enumerated()), id: \.offset) { index, exercise in
                    OrbiRule()
                    row(index, exercise)
                }
                if !log.exercises.isEmpty { OrbiRule() }
                if changes, !log.missing.isEmpty {
                    Text(String(localized: "orbi.log.missing", defaultValue: "A dash is something you did not say. Tap the exercise, or tell me.")).font(FATypography.sans(15, relativeTo: .callout)).padding(.top, 12)
                }
                OrbiCardFoot(model: model, card: card, says: true).padding(.top, 14)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func move(_ change: () -> Void) { withAnimation(reduceMotion ? nil : .spring(duration: 0.35), change) }

    private func set(_ index: Int, _ change: @escaping (inout OrbiWorkoutLog.Exercise) -> Void) {
        model.changeWorkout(card.ref) { if $0.exercises.indices.contains(index) { change(&$0.exercises[index]) } }
    }

    // MARK: When, how long, how hard

    private var facts: String {
        [log.at, log.minutes.map(DialWords.duration), log.effort.flatMap(LifeTraining.Effort.init(rawValue:)).map(DayWords.effort)].compactMap { $0 }.joined(separator: ", ")
    }

    private var head: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button { move { times.toggle() } } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(log.title).font(FATypography.display(31, relativeTo: .title)).padding(.trailing, 88)
                    if !facts.isEmpty { Text(facts).font(FATypography.sans(15.5, relativeTo: .callout)).monospacedDigit() }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!changes)
            .accessibilityHint(changes ? String(localized: "orbi.letter.edit", defaultValue: "Change it") : "")
            if times, changes { tools.transition(.opacity) }
        }
        .padding(.bottom, 14)
        .background(alignment: .topTrailing) { FineArt(.move).frame(width: 96, height: 96).offset(x: 8, y: -10) }
    }

    private var tools: some View {
        VStack(alignment: .leading, spacing: 8) {
            let minutes = log.minutes ?? 0
            OrbiStepper(label: String(localized: "orbi.touch.howLong", defaultValue: "How long"), value: minutes > 0 ? DialWords.duration(minutes) : "–", canLess: minutes > 5, canMore: minutes < 360,
                        less: { model.changeWorkout(card.ref) { $0.minutes = minutes - 5 } }, more: { model.changeWorkout(card.ref) { $0.minutes = minutes + 5 } })
            FuelFlow(spacing: 8) {
                ForEach([LifeTraining.Effort.easy, .medium, .hard], id: \.self) { value in
                    OrbiPill(title: DayWords.effort(value), on: log.effort == value.rawValue) { model.changeWorkout(card.ref) { $0.effort = value.rawValue } }
                }
            }
        }
    }

    // MARK: An exercise

    private func row(_ index: Int, _ exercise: OrbiWorkoutLog.Exercise) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Button { move { open = open == index ? nil : index } } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(exercise.name).font(FATypography.display(22, relativeTo: .title3))
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(exercise.line).font(FATypography.sans(17, .semibold, relativeTo: .body)).monospacedDigit()
                        Spacer(minLength: 8)
                        if let last = last(exercise) { Text(last).font(FATypography.sans(14, relativeTo: .footnote)).monospacedDigit() }
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!changes)
            .accessibilityElement(children: .combine)
            .accessibilityHint(changes ? String(localized: "orbi.letter.edit", defaultValue: "Change it") : "")
            if open == index, changes { OrbiSetTools(exercise: exercise, change: { set(index, $0) }, onRemove: { remove(index) }).padding(.bottom, 12).transition(.opacity) }
        }
    }

    private func remove(_ index: Int) {
        open = nil
        model.changeWorkout(card.ref) { if $0.exercises.indices.contains(index) { $0.exercises.remove(at: index) } }
    }

    private func last(_ exercise: OrbiWorkoutLog.Exercise) -> String? {
        guard let last = exercise.last else { return nil }
        let was = OrbiWorkoutLog.Exercise(name: "", sets: last.sets, reps: last.reps, weightKg: last.weightKg, seconds: last.seconds, distanceM: last.distanceM).line
        return was.isEmpty ? nil : String(localized: "orbi.log.last", defaultValue: "Last time \(was)")
    }
}

/// The numbers of one exercise: all sets alike, or each its own.
private struct OrbiSetTools: View {
    let exercise: OrbiWorkoutLog.Exercise
    let change: (@escaping (inout OrbiWorkoutLog.Exercise) -> Void) -> Void
    let onRemove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let detail = exercise.detail {
                ForEach(Array(detail.enumerated()), id: \.offset) { index, one in each(index, one, last: detail.count == 1) }
            } else if exercise.isLong {
                long
            } else {
                alike
            }
            HStack(spacing: 22) {
                if !exercise.isLong {
                    OrbiLink(title: String(localized: "orbi.log.addSet", defaultValue: "Add a set")) { change { $0.addSet() } }
                    if exercise.detail == nil, (exercise.sets ?? 0) > 1 { OrbiLink(title: String(localized: "orbi.log.each", defaultValue: "Set by set")) { change { $0.part() } } }
                }
                Spacer(minLength: 0)
                OrbiRemove(name: exercise.name, action: onRemove)
            }
        }
    }

    @ViewBuilder
    private var alike: some View {
        let sets = exercise.sets ?? 0
        OrbiStepper(label: String(localized: "orbi.log.sets", defaultValue: "Sets"), value: sets > 0 ? String(sets) : "–", canLess: sets > 1, canMore: sets < OrbiWorkoutLog.Exercise.mostSets,
                    less: { change { $0.removeSet() } }, more: { change { $0.addSet() } })
        if let seconds = exercise.seconds, exercise.reps == nil {
            time(seconds) { value in change { $0.seconds = value } }
        } else {
            reps(exercise.reps) { value in change { $0.reps = value } }
        }
        weight(exercise.weightKg) { value in change { $0.weightKg = value } }
    }

    @ViewBuilder
    private var long: some View {
        if let seconds = exercise.seconds {
            let minutes = max(1, seconds / 60)
            OrbiStepper(label: String(localized: "orbi.touch.howLong", defaultValue: "How long"), value: OrbiWorkoutLog.Exercise.time(seconds), canLess: minutes > 1, canMore: minutes < 360,
                        less: { change { $0.seconds = (minutes - 1) * 60 } }, more: { change { $0.seconds = (minutes + 1) * 60 } })
        }
        if let metres = exercise.distanceM {
            let step: Double = metres >= 5000 ? 500 : 100
            OrbiStepper(label: String(localized: "orbi.log.distance", defaultValue: "Distance"), value: OrbiWorkoutLog.Exercise.distance(metres), canLess: metres > step, canMore: metres < 200_000,
                        less: { change { $0.distanceM = metres - step } }, more: { change { $0.distanceM = metres + step } })
        }
    }

    private func each(_ index: Int, _ one: OrbiWorkoutLog.Set, last: Bool) -> some View {
        func put(_ edit: @escaping (inout OrbiWorkoutLog.Set) -> Void) { change { if $0.detail?.indices.contains(index) == true { edit(&$0.detail![index]) } } }
        let number = index + 1
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(String(localized: "orbi.log.set", defaultValue: "Set \(number)")).font(FATypography.sans(14, .semibold, relativeTo: .footnote)).frame(maxWidth: .infinity, alignment: .leading)
                if !last { OrbiRemove(name: String(localized: "orbi.log.set", defaultValue: "Set \(number)")) { change { $0.removeSet(index) } } }
            }
            .frame(minHeight: 40)
            if let seconds = one.seconds, one.reps == nil { time(seconds) { value in put { $0.seconds = value } } } else { reps(one.reps) { value in put { $0.reps = value } } }
            weight(one.weightKg) { value in put { $0.weightKg = value } }
        }
    }

    private func reps(_ now: Int?, _ put: @escaping (Int) -> Void) -> some View {
        let reps = now ?? 0
        return OrbiStepper(label: String(localized: "orbi.log.reps", defaultValue: "Repetitions"), value: reps > 0 ? String(reps) : "–", canLess: reps > 1, canMore: reps < 200, less: { put(reps - 1) }, more: { put(reps + 1) })
    }

    private func time(_ seconds: Int, _ put: @escaping (Int) -> Void) -> some View {
        OrbiStepper(label: String(localized: "orbi.touch.howLong", defaultValue: "How long"), value: OrbiWorkoutLog.Exercise.time(seconds), canLess: seconds > 5, canMore: seconds < 3600, less: { put(seconds - 5) }, more: { put(seconds + 5) })
    }

    private func weight(_ kg: Double?, _ put: @escaping (Double?) -> Void) -> some View {
        OrbiStepper(label: String(localized: "orbi.log.weight", defaultValue: "Weight"), value: kg.map(OrbiWorkoutLog.Exercise.kilos) ?? "–", canLess: kg != nil, canMore: (kg ?? 0) < 500,
                    less: { put(OrbiWorkoutLog.Exercise.lighter(kg)) }, more: { put(OrbiWorkoutLog.Exercise.heavier(kg)) })
    }
}
