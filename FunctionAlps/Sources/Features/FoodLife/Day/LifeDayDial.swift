import SwiftUI

/// The dial of a day that can be changed: a tap on the ring or on a row takes a time, the knob or the stepper moves it.
struct LifeDayDial: View {
    @Binding var day: LifeDay
    @Binding var part: LifeDayPart?
    /// A line of the day the member tapped: the hand stays there for a while, then walks on.
    @Binding var pointed: DialPoint?
    @State private var selected: DialKind? = nil
    @State private var width: CGFloat = 330
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 14) {
            dial
            if let part, let minute = LifeDayEdit.minute(of: part, in: day) {
                mover(part, minute: minute)
            } else {
                DialLegend(day: DialDay(day), selected: $selected)
            }
            Text(String(localized: "life.day.barLength", defaultValue: "One bar is 15 minutes"))
                .font(FATypography.sans(13, relativeTo: .footnote))
                .foregroundStyle(Color.white.opacity(0.85))
        }
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { measured in
            if measured > 0 { width = measured }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: part)
        .onChange(of: part) { _, open in if open != nil { selected = nil } }
        .onChange(of: selected) { _, kind in if kind != nil { pointed = nil } }
        // The time it was told is not the time any more.
        .onChange(of: day) { pointed = nil }
        .task(id: pointed) {
            guard pointed != nil else { return }
            try? await Task.sleep(for: .seconds(9))
            if !Task.isCancelled { pointed = nil }
        }
    }

    private var handle: DialHandle? {
        guard let part, let minute = LifeDayEdit.minute(of: part, in: day) else { return nil }
        return DialHandle(minute: minute, name: LifeDayNames.name(part, in: day), focus: focus(part, minute: minute))
    }

    /// The hours the chosen part takes on the ring; an end is the bar just before it.
    private func focus(_ part: LifeDayPart, minute: Int) -> DialFocus {
        switch part {
        case .bed, .workStart: return DialFocus(start: minute, length: DialClock.step)
        case .wake, .workEnd: return DialFocus(start: DialClock.wrap(minute - DialClock.step), length: DialClock.step)
        case .meal, .training, .moment:
            let length = LifeDayNames.stop(part, in: day).map { Int(($0.aim - Double($0.minute)) * 2) } ?? DialClock.step
            return DialFocus(start: minute, length: max(DialClock.step, length))
        }
    }

    private var dial: some View {
        DayDial(day: DialDay(day), size: min(340, max(220, width)), selected: selected, handle: handle, point: pointed?.stop, onMove: { minute in
            guard let part else { return }
            day = LifeDayEdit.move(part, to: minute, in: day)
        }, onPick: { minute in
            let hit = LifeDayEdit.part(at: minute, in: day)
            part = hit == part ? nil : hit
            pointed = nil
        })
        .frame(maxWidth: .infinity)
    }

    private func mover(_ part: LifeDayPart, minute: Int) -> some View {
        let name = LifeDayNames.name(part, in: day)
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                Text(name).font(FATypography.sans(17, .medium, relativeTo: .body)).lineLimit(2)
                Button { self.part = nil } label: {
                    Text(String(localized: "action.done", defaultValue: "Done"))
                        .font(FATypography.sans(15, .semibold, relativeTo: .subheadline))
                        .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            FuelStepper(label: name, value: DialClock.text(minute), onDeep: true, less: { move(part, minute - DialClock.step) }, more: { move(part, minute + DialClock.step) })
        }
    }

    private func move(_ part: LifeDayPart, _ minute: Int) { day = LifeDayEdit.move(part, to: minute, in: day) }
}

/// The names of the times of a day.
enum LifeDayNames {
    static func name(_ part: LifeDayPart, in day: LifeDay) -> String {
        switch part {
        case .wake: return wake
        case .bed: return bed
        case .workStart: return String(localized: "life.day.workStart", defaultValue: "Work starts")
        case .workEnd: return String(localized: "life.day.workEnd", defaultValue: "Work ends")
        case .meal(let i): return day.meals.indices.contains(i) ? DayWords.meal(day.meals[i].slot) : ""
        case .training(let i): return day.training.indices.contains(i) ? DayWords.sport(day.training[i].kind) : ""
        case .moment(let i): return day.small(i).map { DayWords.moment($0.kind) } ?? ""
        }
    }

    static var wake: String { String(localized: "life.day.wake", defaultValue: "Wake up") }
    static var bed: String { String(localized: "life.day.bed", defaultValue: "Bed") }

    /// Where the hand goes when the member taps this line.
    static func stop(_ part: LifeDayPart, in day: LifeDay) -> DialStop? {
        guard let start = LifeDayEdit.minute(of: part, in: day) else { return nil }
        var length = 0
        switch part {
        case .meal(let i): length = day.meals[i].slot == .snack ? DialMath.snackMinutes : DialMath.mealMinutes
        case .training(let i): length = max(DialClock.step, day.training[i].minutes)
        case .moment(let i): length = day.small(i).map(DialMath.drawn) ?? 0
        case .wake, .bed, .workStart, .workEnd: break
        }
        return DialStop(minute: start, aim: Double(start) + Double(length) / 2, name: name(part, in: day))
    }

    /// The practice's own session on that date.
    static func stop(_ session: LifeTraining) -> DialStop? {
        guard let start = DialClock.minutes(session.at) else { return nil }
        return DialStop(minute: start, aim: Double(start) + Double(max(DialClock.step, session.minutes)) / 2, name: DayWords.training(session))
    }
}
