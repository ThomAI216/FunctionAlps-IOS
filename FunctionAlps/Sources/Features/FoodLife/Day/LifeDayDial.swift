import SwiftUI

/// The dial of a day that can be changed: a tap on the ring or on a row takes a time, the knob or the stepper moves it.
struct LifeDayDial: View {
    @Binding var day: LifeDay
    @Binding var part: LifeDayPart?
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
    }

    private var handle: DialHandle? {
        guard let part, let minute = LifeDayEdit.minute(of: part, in: day) else { return nil }
        return DialHandle(minute: minute, name: LifeDayNames.name(part, in: day))
    }

    private var dial: some View {
        DayDial(day: DialDay(day), size: min(340, max(220, width)), selected: selected, handle: handle, onMove: { minute in
            guard let part else { return }
            day = LifeDayEdit.move(part, to: minute, in: day)
        }, onPick: { minute in
            let hit = LifeDayEdit.part(at: minute, in: day)
            part = hit == part ? nil : hit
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
        case .wake: return String(localized: "life.day.wake", defaultValue: "Wake up")
        case .bed: return String(localized: "life.day.bed", defaultValue: "Bed")
        case .workStart: return String(localized: "life.day.workStart", defaultValue: "Work starts")
        case .workEnd: return String(localized: "life.day.workEnd", defaultValue: "Work ends")
        case .meal(let i): return day.meals.indices.contains(i) ? DayWords.meal(day.meals[i].slot) : ""
        case .training(let i): return day.training.indices.contains(i) ? DayWords.sport(day.training[i].kind) : ""
        }
    }
}
