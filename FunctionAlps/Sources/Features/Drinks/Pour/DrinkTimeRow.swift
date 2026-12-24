import SwiftUI

/// "Now · Change the time", and once it is changed the slim slider: the day's hours up to now, the other day one touch away.
struct DrinkTimeRow: View {
    @Bindable var model: DrinkPourModel

    private var now: Int { DrinkLogic.minute(of: model.service.now()) }
    private var first: Int { DrinkHour.first(today: model.today, now: now) }
    private var last: Int { DrinkHour.last(today: model.today, now: now) }

    var body: some View {
        if let minute = model.minute {
            VStack(spacing: 2) {
                HStack {
                    word(model.today ? DrinkWords.yesterday : DrinkWords.today) { model.turnDay() }
                    Spacer(minLength: 8)
                    Text((model.today ? "" : DrinkWords.yesterday + " ") + DialClock.text(minute)).font(FATypography.sans(19, .semibold, relativeTo: .headline)).monospacedDigit()
                        .contentTransition(.numericText())
                        .accessibilityHidden(true)
                    Spacer(minLength: 8)
                    word(DrinkWords.now) { model.backToNow() }.opacity(model.editing == nil ? 1 : 0).disabled(model.editing != nil)
                }
                DrinkSlider(place: DrinkHour.place(minute, first: first, last: last)) { place in
                    model.minute = DrinkHour.minute(at: place, first: first, last: last)
                }
                .accessibilityElement()
                .accessibilityLabel(String(localized: "track.time.label", defaultValue: "Time"))
                .accessibilityValue((model.today ? "" : DrinkWords.yesterday + " ") + DialClock.text(minute))
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: model.minute = min(last, minute + 15)
                    case .decrement: model.minute = max(first, minute - 15)
                    @unknown default: break
                    }
                }
            }
        } else {
            // One line, whatever a row would share out between its three parts; under each other only where the words are too large for that.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    still
                    Text(verbatim: "·").opacity(0.7).accessibilityHidden(true)
                    change
                }
                .lineLimit(1)
                .fixedSize()
                VStack(spacing: 0) { still; change }
            }
        }
    }

    private var still: some View { Text(DrinkWords.now).font(FATypography.sans(16, relativeTo: .body)) }
    private var change: some View { word(String(localized: "drinks.time.change", defaultValue: "Change the time")) { model.minute = now / 5 * 5 } }

    private func word(_ text: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(FATypography.sans(16, .semibold, relativeTo: .body))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A thin line and a white knob. The whole height takes the finger.
private struct DrinkSlider: View {
    let place: Double
    let onMove: (Double) -> Void

    private static let knob: CGFloat = 28

    var body: some View {
        GeometryReader { geo in
            let room: CGFloat = max(1, geo.size.width - Self.knob)
            let x: CGFloat = room * CGFloat(place)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.22)).frame(height: 8)
                Capsule().fill(Color.white.opacity(0.78)).frame(width: x + Self.knob / 2, height: 8)
                Circle().fill(Color.white).frame(width: Self.knob, height: Self.knob).shadow(color: Color.black.opacity(0.25), radius: 5, y: 2).offset(x: x)
            }
            .frame(height: geo.size.height)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in onMove(Double((value.location.x - Self.knob / 2) / room)) })
        }
        .frame(height: 40)
    }
}
