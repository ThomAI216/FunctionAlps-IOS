import SwiftUI

/// The colours a check-in card writes with: white on its own colour, ink on the grey of a card that waits.
struct CheckinCardInk: Equatable {
    let kind: SignalKind
    let waiting: Bool
    let dark: Bool

    var main: Color { waiting && !dark ? Color(hex: 0x2A3B34) : waiting ? Color(hex: 0xDCE3DD) : .white }
    var soft: Color { main.opacity(waiting ? 0.78 : 0.88) }
    var track: Color { waiting ? (dark ? Color(hex: 0xC4DECC) : Color(hex: 0x2E5438)).opacity(0.2) : Color.white.opacity(0.3) }
    var fill: Color { .white }
    /// `value` is the number on the slider. The slider's orb and line: the brand's green (white at night) until there is an answer, then the score's own colour.
    func orb(_ value: Int?) -> SignalRGB {
        guard let value else { return waiting && !dark ? SignalRGB(hex: 0x2E5438) : SignalRGB(r: 1, g: 1, b: 1) }
        return SignalPalette.shine(kind, score: Double(kind.shown(value)), lift: 0.3)
    }
    var pill: Color { waiting ? main.opacity(0.1) : Color.white.opacity(0.18) }
    var pillOn: Color { waiting && !dark ? Color(hex: 0x2E5438) : .white }
    var pillOnText: Color { waiting && !dark ? .white : Color(hex: 0x1A1A16) }
}

/// One drag, and whether it set off across the slider or along the page.
private struct SliderDrag: Equatable {
    let start: CGPoint
    let across: Bool

    /// `handles`: where the orbs are. A drag that starts on one means the slider, so it may lean a good deal more.
    init(_ drag: DragGesture.Value, handles: [CGFloat]) {
        start = drag.startLocation
        let onHandle = handles.contains { abs($0 - drag.startLocation.x) <= 40 }
        across = abs(drag.translation.width) * (onHandle ? 2 : 1) > abs(drag.translation.height)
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
    /// How tall the area is that takes the finger.
    private static let reach: CGFloat = 60
    /// Decided once, as a drag starts: a scroll that begins on a slider never changes the answer.
    @State private var drag: SliderDrag?
    /// These two let go by themselves, also when the page takes the touch over.
    @GestureState private var going: SliderDrag? = nil
    @GestureState private var pressed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width - Self.knob
            let x = CGFloat((value ?? 5) - 1) / 9 * width
            let held = pressed || going?.across == true
            let middle = x + Self.knob / 2
            // The line stops at the orb: nothing shows through its dots.
            let gap: CGFloat = held ? AnswerOrb.grown + 4 : AnswerOrb.rest + 4
            ZStack(alignment: .leading) {
                line(max(0, middle - gap))
                Capsule().fill(ink.track).frame(width: max(0, geo.size.width - middle - gap), height: 6).offset(x: middle + gap)
                AnswerOrb(colour: ink.orb(value), answered: value != nil, held: held)
                    .offset(x: middle - AnswerOrb.side / 2)
            }
            .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.72), value: held)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 8).updating($going) { move, going, _ in
                if going == nil { going = SliderDrag(move, handles: [middle]) }
            }.onChanged { move in
                if drag?.start != move.startLocation { drag = SliderDrag(move, handles: [middle]) }
                if drag?.across == true { set(move.location.x, width) }
            })
            .simultaneousGesture(SpatialTapGesture().onEnded { set($0.location.x, width) })
            // The orb grows as soon as it is touched; past eight points the drag, or the page, takes over.
            .simultaneousGesture(LongPressGesture(minimumDuration: 60, maximumDistance: 8).updating($pressed) { down, pressed, _ in pressed = down })
        }
        .frame(height: Self.reach)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(value == nil ? String(localized: "feel.a11y.none", defaultValue: "Not answered") : spoken)
        .accessibilityAdjustableAction { direction in
            let now = value ?? 5
            onSet(min(10, max(1, direction == .increment ? now + 1 : now - 1)))
        }
    }

    /// The answered part, in the score's colour; on the energy card a light travels along it.
    @ViewBuilder private func line(_ width: CGFloat) -> some View {
        if let value {
            let deep = Color(SignalPalette.shine(ink.kind, score: Double(ink.kind.shown(value)), lift: 0.12)).opacity(0.55)
            let bright = Color(ink.orb(value))
            Capsule()
                .fill(LinearGradient(colors: shines ? [Color.white.opacity(0.2)] : [deep, bright], startPoint: .leading, endPoint: .trailing))
                .frame(width: width, height: 6)
                .overlay {
                    if shines { SignalInstrument(kind: .energy, score: Double(value), wide: true, colour: bright).frame(height: 20) }
                }
        } else {
            Capsule().fill(ink.track).frame(width: width, height: 6)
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
    /// How tall the area is that takes the finger.
    private static let reach: CGFloat = 60
    @State private var held: NightRange.Handle?
    @State private var going: SliderDrag? = nil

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
                        if going?.start != drag.startLocation { going = SliderDrag(drag, handles: [left + Self.knob / 2, right + Self.knob / 2]); held = nil }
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
        .frame(height: Self.reach)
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
