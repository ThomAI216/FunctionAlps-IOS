import SwiftUI

/// A time the member is moving on the dial: a white knob on the ring.
struct DialHandle: Equatable, Sendable {
    let minute: Int
    let name: String
}

/// The 24 hours as 96 fine bars, noon on top and midnight at the bottom. A drag on the ring says what is there; with a
/// `handle` the drag moves that time. It needs a deep ground behind it. Under 200 points it is a still picture for a card.
struct DayDial: View {
    enum Center { case sleep, none }

    let day: DialDay
    let size: CGFloat
    let selected: DialKind?
    let center: Center
    let handle: DialHandle?
    let onMove: (@MainActor (Int) -> Void)?
    let onPick: (@MainActor (Int) -> Void)?

    /// Where the bars were when the day last changed; nil before the first drawing.
    @State private var origin: [DialMark]? = nil
    @State private var changedAt = Date()
    @State private var growing = true
    @State private var settled = false
    @State private var onScreen = true
    @State private var picked: Int? = nil
    @State private var spoken: Int? = nil
    @State private var grabbed: Bool? = nil
    @GestureState private var finger: Int? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    /// `onPick`: a tap on the ring. `onMove`: the handle's new time, in steps of 15 minutes.
    init(day: DialDay, size: CGFloat, selected: DialKind? = nil, center: Center = .sleep, handle: DialHandle? = nil,
         onMove: (@MainActor (Int) -> Void)? = nil, onPick: (@MainActor (Int) -> Void)? = nil) {
        self.day = day
        self.size = size
        self.selected = selected
        self.center = center
        self.handle = handle
        self.onMove = onMove
        self.onPick = onPick
    }

    private struct Change: Equatable { let day: DialDay; let selected: DialKind? }

    private var large: Bool { size >= 200 }
    /// The room for "12:00" and "Midnight" above and under the ring.
    private var edge: CGFloat { large ? 20 : 1 }
    private var radius: CGFloat { size / 2 - edge }
    private var still: Bool { reduceMotion || !onScreen || scenePhase != .active || (!large && settled) }
    private var change: Change { Change(day: day, selected: selected) }

    var body: some View {
        ZStack {
            shade
            ring
            if large { edgeLabels }
            if let handle { knob(handle) }
            if center == .sleep { middle }
        }
        .frame(width: size, height: size)
        .contentShape(DialRing(edge: edge), eoFill: true)
        .modifier(DialTouch(on: large, gesture: touch))
        .modifier(OnScreenModifier(visible: $onScreen))
        .onAppear {
            guard origin == nil else { return }
            origin = DialMark.blank
            changedAt = Date()
        }
        .onChange(of: change) { old, _ in
            let now = Date()
            origin = marks(day: old.day, selected: old.selected, at: now)
            growing = false
            changedAt = now
        }
        // A small dial rests once it has arrived: seven of them must not run seven clocks.
        .task(id: change) {
            settled = false
            try? await Task.sleep(for: .seconds(2.2))
            if !Task.isCancelled { settled = true }
        }
        .task(id: picked) {
            guard picked != nil else { return }
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { picked = nil }
        }
        .onChange(of: finger == nil) { _, lifted in if lifted { grabbed = nil } }
        .sensoryFeedback(.selection, trigger: finger.map { DialMath.bar(of: $0) })
        .modifier(DialVoice(label: DialWords.summary(day), value: spokenValue, adjust: large ? step : nil))
    }

    // MARK: Drawing

    /// A little darkness under the bars, so the soft ones stay readable where the ground glows.
    private var shade: some View {
        RadialGradient(colors: [Color.black.opacity(0.26), Color.black.opacity(0.2), Color.black.opacity(0)], center: .center, startRadius: 0, endRadius: size * 0.54)
            .frame(width: size * 1.08, height: size * 1.08)
            .allowsHitTesting(false)
    }

    private var ring: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: still)) { timeline in
            let bars: [DialMark] = marks(day: day, selected: selected, at: timeline.date)
            let time: Double = still ? 0 : SignalClock.time(timeline.date)
            Canvas { context, canvas in
                draw(bars, in: &context, canvas: canvas, time: time)
            }
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static let glide = 0.55
    private static let sweep = 1.0

    private func marks(day: DialDay, selected: DialKind?, at date: Date) -> [DialMark] {
        let goal = DialMark.all(day, selected: selected)
        if still { return goal }
        guard let origin else { return DialMark.blank }
        let time = date.timeIntervalSince(changedAt)
        let whole = Self.glide + (growing ? Self.sweep : 0)
        if time >= whole { return goal }
        return goal.indices.map { i in
            // The first time, the day grows clockwise from midnight.
            let wait = growing ? Double(i) / Double(DialMath.count) * Self.sweep : 0
            let share = min(1, max(0, (time - wait) / Self.glide))
            let eased = 1 - (1 - share) * (1 - share) * (1 - share)
            return DialMark.mix(origin[i], goal[i], eased)
        }
    }

    private func draw(_ marks: [DialMark], in context: inout GraphicsContext, canvas: CGSize, time: Double) {
        let middle = CGPoint(x: canvas.width / 2, y: canvas.height / 2)
        let scale = Double(radius) / 145
        for (i, mark) in marks.enumerated() where mark.length > 0.001 {
            let minute = (Double(i) + 0.5) * Double(DialClock.step)
            let breath = 1 + mark.breath * sin(time * 1.5 + Double(i) * 0.6)
            let inner = Double(radius) * (1 - mark.length * breath)
            var path = Path()
            path.move(to: DialMath.point(minute, center: middle, radius: radius))
            path.addLine(to: DialMath.point(minute, center: middle, radius: CGFloat(inner)))
            let width = CGFloat(max(1.1, mark.width * scale))
            context.stroke(path, with: .color(mark.color(mark.alpha)), style: StrokeStyle(lineWidth: width, lineCap: .round))
            if large, mark.dot > 0.02 { dot(mark, minute: minute, middle: middle, time: time, index: i, in: &context) }
        }
    }

    /// The dot of a meal, inside the ring.
    private func dot(_ mark: DialMark, minute: Double, middle: CGPoint, time: Double, index: Int, in context: inout GraphicsContext) {
        let place = DialMath.point(minute, center: middle, radius: radius * 0.68)
        let size = CGFloat((4.4 + 0.5 * sin(time * 1.3 + Double(index))) * mark.dot)
        let strong = mark.alpha * mark.dot
        context.fill(Path(ellipseIn: CGRect(x: place.x - size, y: place.y - size, width: size * 2, height: size * 2)), with: .color(mark.color(strong)))
        let halo = size + 4
        context.stroke(Path(ellipseIn: CGRect(x: place.x - halo, y: place.y - halo, width: halo * 2, height: halo * 2)), with: .color(mark.color(strong * 0.45)), lineWidth: 1.1)
    }

    private var edgeLabels: some View {
        VStack {
            Text(verbatim: "12:00")
            Spacer(minLength: 0)
            Text(String(localized: "life.dial.midnight", defaultValue: "Midnight"))
        }
        .font(.system(size: 12))
        .foregroundStyle(Color.white.opacity(0.9))
        .frame(height: size)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func knob(_ handle: DialHandle) -> some View {
        let place = DialMath.point(Double(handle.minute), center: CGPoint(x: size / 2, y: size / 2), radius: radius * 0.9)
        return Circle().fill(Color.white)
            .overlay { Circle().strokeBorder(Color.black.opacity(0.12), lineWidth: 1) }
            .frame(width: 28, height: 28)
            .shadow(color: Color.black.opacity(0.35), radius: 5, y: 2)
            .position(place)
            .animation(reduceMotion ? nil : .spring(duration: 0.25), value: handle.minute)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    // MARK: The middle

    private struct Reading { let time: String; let name: String }

    private var reading: Reading? {
        if let handle, finger == nil || grabbed == true { return Reading(time: DialClock.text(handle.minute), name: handle.name) }
        guard large, let minute = finger ?? picked else { return nil }
        // A meal or a training says when it starts, not where the finger is.
        let start = day.moment(at: minute)?.start ?? minute / DialClock.step * DialClock.step
        return Reading(time: DialClock.text(start), name: DialWords.name(at: minute, in: day))
    }

    @ViewBuilder
    private var middle: some View {
        if let reading {
            words(reading.time, unit: nil, under: reading.name)
        } else if let asleep = day.asleepMinutes {
            let hours = DialWords.hours(asleep)
            words(hours.value, unit: hours.unit, under: String(localized: "life.dial.ofSleep", defaultValue: "of sleep"))
        }
    }

    private func words(_ value: String, unit: String?, under: String) -> some View {
        let number: CGFloat = large ? size * 0.155 : size * 0.22
        return VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).font(.system(size: number, weight: .light)).tracking(-1).monospacedDigit()
                if let unit { Text(unit).font(.system(size: max(9, number * 0.32))) }
            }
            if large {
                Text(under).font(.system(size: 15)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
            }
        }
        .foregroundStyle(Color.white)
        .lineLimit(large ? 2 : 1)
        .minimumScaleFactor(0.6)
        .frame(width: radius * 1.06)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Touch

    private var touch: some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($finger) { value, finger, _ in finger = minute(at: value.location) }
            .onChanged { value in
                guard let handle, let onMove else { return }
                let started = minute(at: value.startLocation)
                let holds = grabbed ?? (DialClock.distance(started, handle.minute) <= 50)
                if grabbed == nil { grabbed = holds }
                guard holds else { return }
                let next = DialClock.snap(minute(at: value.location))
                if next != handle.minute { onMove(next) }
            }
            .onEnded { value in
                let moved = hypot(value.translation.width, value.translation.height)
                guard moved < 10, grabbed != true else { return }
                let place = minute(at: value.location)
                if let onPick { onPick(place) } else { picked = place }
            }
    }

    private func minute(at point: CGPoint) -> Int { DialMath.minute(at: point, center: CGPoint(x: size / 2, y: size / 2)) }

    // MARK: VoiceOver

    private var spokenValue: String {
        if let handle { return DialWords.spoken(time: handle.minute, name: handle.name) }
        guard let spoken else { return "" }
        return DialWords.spoken(time: spoken, name: DialWords.name(at: spoken, in: day))
    }

    /// Up and down move the handle by a quarter of an hour, or walk through the day hour by hour.
    private func step(_ direction: Int) {
        if let handle, let onMove {
            onMove(DialClock.wrap(handle.minute + direction * DialClock.step))
        } else {
            let from = spoken ?? (direction > 0 ? 11 * 60 : 13 * 60)
            spoken = DialClock.wrap(from + direction * 60)
        }
    }
}

/// Only the ring takes touches: the middle and the corners still scroll the page.
private struct DialRing: Shape {
    let edge: CGFloat

    func path(in rect: CGRect) -> Path {
        let outer = rect.insetBy(dx: max(0, edge - 16), dy: max(0, edge - 16))
        let reach = (rect.width / 2 - edge) * 0.42
        var path = Path(ellipseIn: outer)
        path.addEllipse(in: rect.insetBy(dx: edge + reach, dy: edge + reach))
        return path
    }
}

private struct DialTouch<G: Gesture>: ViewModifier {
    let on: Bool
    let gesture: G

    func body(content: Content) -> some View {
        if on {
            content.highPriorityGesture(gesture)
        } else {
            // In a card the card takes the tap.
            content.allowsHitTesting(false)
        }
    }
}

private struct DialVoice: ViewModifier {
    let label: String
    let value: String
    let adjust: (@MainActor (Int) -> Void)?

    func body(content: Content) -> some View {
        let element = content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
        if let adjust {
            element
                .accessibilityValue(value)
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: adjust(1)
                    case .decrement: adjust(-1)
                    @unknown default: break
                    }
                }
        } else {
            element.accessibilityAddTraits(.isImage)
        }
    }
}
