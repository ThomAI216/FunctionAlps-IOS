import SwiftUI

/// The colours a check-in card writes with: white on its own colour, ink on the grey of a card that waits.
struct CheckinCardInk: Equatable {
    let waiting: Bool
    let dark: Bool

    var main: Color { waiting && !dark ? Color(hex: 0x2A3B34) : waiting ? Color(hex: 0xDCE3DD) : .white }
    var soft: Color { main.opacity(waiting ? 0.78 : 0.88) }
    var track: Color { waiting ? (dark ? Color(hex: 0xC4DECC) : Color(hex: 0x2E5438)).opacity(0.2) : Color.white.opacity(0.3) }
    var fill: Color { .white }
    /// The slider's orb: white dots on a deep ball, the brand's green on a light one while the card waits.
    var orbDots: Color { waiting && !dark ? Color(hex: 0x2E5438) : .white }
    var orbBall: Color { waiting && !dark ? Color(hex: 0xF4F7F3) : waiting ? Color(hex: 0x3B4740) : Color.black.opacity(0.42) }
    var pill: Color { waiting ? main.opacity(0.1) : Color.white.opacity(0.18) }
    var pillOn: Color { waiting && !dark ? Color(hex: 0x2E5438) : .white }
    var pillOnText: Color { waiting && !dark ? .white : Color(hex: 0x1A1A16) }
}

/// One drag, and whether it set off across the slider or along the page.
private struct SliderDrag: Equatable {
    let start: CGPoint
    let across: Bool

    init(_ drag: DragGesture.Value) {
        start = drag.startLocation
        across = abs(drag.translation.width) > abs(drag.translation.height)
    }
}

/// One to ten under the finger. Any touch is an answer, also one that lands where the knob already rests.
struct CheckinSlider: View {
    let label: String
    let value: Int?
    let spoken: String
    let ink: CheckinCardInk
    /// The energy card: a light travels along the filled part.
    var shines = false
    let onSet: (Int) -> Void

    private static let knob: CGFloat = 36
    /// Decided once, as a drag starts: a scroll that begins on a slider never changes the answer.
    @State private var drag: SliderDrag?

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width - Self.knob
            let x = CGFloat((value ?? 5) - 1) / 9 * width
            ZStack(alignment: .leading) {
                Capsule().fill(ink.track).frame(height: 6)
                if value != nil {
                    Capsule().fill(shines ? Color.white.opacity(0.35) : ink.fill).frame(width: x + Self.knob / 2, height: 6)
                    if shines {
                        SignalInstrument(kind: .energy, score: Double(value ?? 5), wide: true).frame(width: max(12, x + Self.knob / 2), height: 20)
                    }
                }
                SliderOrb(dots: ink.orbDots, ball: ink.orbBall, size: Self.knob)
                    .shadow(color: Color.black.opacity(0.2), radius: 5, y: 2)
                    .offset(x: x)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 8).onChanged { move in
                if drag?.start != move.startLocation { drag = SliderDrag(move) }
                if drag?.across == true { set(move.location.x, width) }
            })
            .simultaneousGesture(SpatialTapGesture().onEnded { set($0.location.x, width) })
        }
        .frame(height: 44)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(value == nil ? String(localized: "feel.a11y.none", defaultValue: "Not answered") : spoken)
        .accessibilityAdjustableAction { direction in
            let now = value ?? 5
            onSet(min(10, max(1, direction == .increment ? now + 1 : now - 1)))
        }
    }

    private func set(_ x: CGFloat, _ width: CGFloat) {
        guard width > 0 else { return }
        let next = min(10, max(1, Int((Double((x - Self.knob / 2) / width) * 9).rounded()) + 1))
        guard next != value else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        onSet(next)
    }
}

/// The night on one line: bedtime and wake-up, each its own handle.
struct NightSlider: View {
    let bed: String
    let wake: String
    let told: Bool
    let ink: CheckinCardInk
    let onSet: (String, String) -> Void

    private static let knob: CGFloat = 36
    @State private var held: NightRange.Handle?
    @State private var going: SliderDrag?

    private var bedAt: Int { NightRange.position(bed) ?? 150 }
    private var wakeAt: Int { NightRange.position(wake) ?? 630 }

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width - Self.knob
            let left = CGFloat(bedAt) / CGFloat(NightRange.span) * width
            let right = CGFloat(wakeAt) / CGFloat(NightRange.span) * width
            ZStack(alignment: .leading) {
                Capsule().fill(ink.track).frame(height: 6)
                Capsule().fill(told ? ink.fill : ink.track).frame(width: max(0, right - left), height: 6).offset(x: left + Self.knob / 2)
                handle(.moon, .bed).offset(x: left)
                handle(.sun, .wake).offset(x: right)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 6)
                    .onChanged { drag in
                        if going?.start != drag.startLocation { going = SliderDrag(drag); held = nil }
                        guard going?.across == true else { return }
                        let start = drag.startLocation.x - Self.knob / 2
                        let handle = held ?? (abs(start - left) <= abs(start - right) ? .bed : .wake)
                        held = handle
                        move(handle, Double((drag.location.x - Self.knob / 2) / max(1, width)) * Double(NightRange.span))
                    }
                    .onEnded { _ in held = nil }
            )
            // A tap brings the nearest handle there; on a handle it says "yes, that is my night".
            .simultaneousGesture(SpatialTapGesture().onEnded { tap in
                let at = tap.location.x - Self.knob / 2
                move(abs(at - left) <= abs(at - right) ? .bed : .wake, Double(at / max(1, width)) * Double(NightRange.span))
            })
        }
        .frame(height: 44)
    }

    private func handle(_ look: SliderOrb.Look, _ which: NightRange.Handle) -> some View {
        let label = which == .bed ? String(localized: "sleep.bedtime", defaultValue: "Bedtime") : String(localized: "sleep.wake", defaultValue: "Wake")
        return SliderOrb(look: look, size: Self.knob)
            .shadow(color: Color.black.opacity(0.2), radius: 5, y: 2)
            .scaleEffect(held == which ? 1.12 : 1)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityValue(which == .bed ? bed : wake)
            .accessibilityAdjustableAction { direction in
                move(which, Double((which == .bed ? bedAt : wakeAt) + (direction == .increment ? 15 : -15)))
            }
    }

    private func move(_ handle: NightRange.Handle, _ to: Double) {
        let next = NightRange.moved(handle, to: to, bed: bedAt, wake: wakeAt)
        guard next.bed != bedAt || next.wake != wakeAt || !told else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        onSet(NightRange.clock(next.bed), NightRange.clock(next.wake))
    }
}
