import SwiftUI

/// A time the member is moving on the dial: a white knob on the ring.
struct DialHandle: Equatable, Sendable {
    let minute: Int
    let name: String
    /// The hours of the thing it moves: they grow, and only a drag that starts on them moves it. Nil = the bar at `minute`.
    var focus: DialFocus? = nil

    var chosen: DialFocus { focus ?? DialFocus(start: minute, length: DialClock.step) }
}

/// The 24 hours as 96 fine bars, midnight on top and noon at the bottom, with small icons outside the ring at their hours. Nothing is
/// written inside: a caller lays its own drawing over the middle (`innerDiameter`). On the large look a tap chooses what is there
/// (`onSelect`), and only a drag that starts on the chosen thing moves it (`handle`, `onMove`). It needs a deep ground behind it.
/// Under 200 points it is a still picture for a card.
///
/// Beside a list (about 190 points): `DayDial(day:size:look: .compact, point:actions:)`. It moves and shows the triangle and the
/// action dots; the card around it takes the tap.
struct DayDial: View {
    /// What a small still dial says in its middle. The large and compact looks never write anything.
    enum Center { case sleep, none }
    enum Look { case large, compact, still }

    let day: DialDay
    let size: CGFloat
    let look: Look
    /// The kinds that keep their light; empty = all of them.
    let lit: Set<DialKind>
    let center: Center
    let handle: DialHandle?
    /// What a row of the page points to.
    let point: DialStop?
    /// The day's actions, as dots outside the ring.
    let actions: [DialAction]
    /// When the supplements are taken, as signs outside the ring. Nil = the page does not show them.
    let supplements: DialSupplements?
    /// The one supplement whose hours are lit inside the ring.
    let supplement: String?
    /// The bars step back, for a page about something else.
    let quiet: Bool
    /// The time now when the day is today: the triangle stands there and the free time behind it goes pale.
    let now: Int?
    /// On Home: it waits in grey and takes its colours when the app opens for the first time that day.
    let wakes: Bool
    /// The chosen thing, when the caller keeps it.
    let selection: Binding<DialStop?>?
    let onMove: (@MainActor (Int) -> Void)?
    let onPick: (@MainActor (Int) -> Void)?
    let onSelect: (@MainActor (DialStop?) -> Void)?

    /// Where the bars were when the day last changed; nil before the first drawing.
    @State private var origin: [DialMark]? = nil
    @State private var changedAt = Date()
    @State private var growing = true
    @State private var settled = false
    @State private var onScreen = true
    @State private var own: DialStop? = nil
    @State private var spoken: Int? = nil
    @State private var grabbed: DialGrab? = nil
    @GestureState private var finger: Int? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(OpeningStage.self) private var opening: OpeningStage?

    /// `onSelect`: what a tap chose, nil when it chose nothing. `onPick`: instead of that, the caller takes the tapped time and keeps
    /// the choice itself (with `handle`). `onMove`: the handle's new time, in steps of 15 minutes. `tours` does nothing any more.
    init(day: DialDay, size: CGFloat, look: Look? = nil, selected: DialKind? = nil, lit: Set<DialKind> = [], center: Center = .sleep, handle: DialHandle? = nil,
         point: DialStop? = nil, tours: Bool = false, actions: [DialAction] = [], supplements: DialSupplements? = nil, supplement: String? = nil, quiet: Bool = false,
         now: Int? = nil, wakes: Bool = false, selection: Binding<DialStop?>? = nil, onMove: (@MainActor (Int) -> Void)? = nil, onPick: (@MainActor (Int) -> Void)? = nil,
         onSelect: (@MainActor (DialStop?) -> Void)? = nil) {
        self.day = day
        self.size = size
        self.look = look ?? (size >= 200 ? .large : .still)
        self.lit = selected.map { [$0] } ?? lit
        self.center = center
        self.handle = handle
        self.point = point
        self.actions = actions
        self.supplements = supplements
        self.supplement = supplement
        self.quiet = quiet
        self.now = now
        self.wakes = wakes
        self.selection = selection
        self.onMove = onMove
        self.onPick = onPick
        self.onSelect = onSelect
    }

    /// The width of the free middle of a large dial: what a caller's drawing or Orbi can fill.
    static func innerDiameter(size: CGFloat, actions: Bool = false, supplements: Bool = false) -> CGFloat {
        let edge: CGFloat = largeEdge(actions: actions, supplements: supplements)
        return max(0, size / 2 - edge) * 1.4
    }

    /// How far outside the rim the icons stand: past the actions' dots.
    private static func iconReach(actions: Bool) -> CGFloat { actions ? 23 : 17 }

    private static func largeEdge(actions: Bool, supplements: Bool) -> CGFloat {
        let reach = iconReach(actions: actions)
        // The supplements stand further out than the icons.
        return supplements ? reach + 24 : reach + 8
    }

    private struct Change: Equatable {
        let day: DialDay
        let lit: Set<DialKind>
        let focus: DialFocus?
        /// To the quarter of an hour: the picture changes no more often.
        let now: Int?
    }

    /// Not nil while the bars wait or the wave crosses them.
    private var wake: DialWake? { wakes ? opening?.wake : nil }

    private var large: Bool { look == .large }
    private var marked: Bool { large && !quiet }
    /// The room around the ring: the triangle, the dots, the icons, the supplements' signs.
    private var edge: CGFloat {
        let more = supplements != nil
        switch look {
        case .large:
            if marked { return Self.largeEdge(actions: !actions.isEmpty, supplements: more) }
            return actions.isEmpty ? (more ? 23 : 20) : (more ? 33 : 26)
        case .compact: return actions.isEmpty ? (more ? 14 : 11) : (more ? 24 : 19)
        case .still: return 1
        }
    }
    /// The supplements' own track, outside the actions' dots.
    private var track: CGFloat {
        if marked { return Self.iconReach(actions: !actions.isEmpty) + 15 }
        if large { return actions.isEmpty ? 10 : 20 }
        return actions.isEmpty ? 8 : 17
    }
    private var radius: CGFloat { size / 2 - edge }
    private var still: Bool { reduceMotion || !onScreen || scenePhase != .active || (look == .still && settled) }
    private var chosen: DialStop? { selection?.wrappedValue ?? own }
    private var focus: DialFocus? {
        if let handle { return handle.chosen }
        return large ? chosen?.focus : nil
    }
    private var change: Change {
        Change(day: day, lit: lit, focus: focus, now: now.map { $0 / DialClock.step * DialClock.step })
    }

    var body: some View {
        ZStack {
            shade
            ring.opacity(quiet ? 0.42 : 1)
            if let supplements, look != .still {
                DialSupplementLayer(supplements: supplements, radius: radius, reach: track, small: !large, chosen: supplement, faint: !lit.isEmpty || focus != nil, still: still)
            }
            Group {
                if marked { icons }
                if look != .still { DialHand(aim: aim, radius: radius, small: !large, lift: lift) }
            }
            .opacity(wake == nil ? 1 : 0)
            .animation(.easeOut(duration: 0.6), value: wake == nil)
            if let handle { knob(handle) }
            if center == .sleep { middle }
        }
        .frame(width: size, height: size)
        .contentShape(DialRing(edge: edge), eoFill: true)
        .modifier(DialTouch(on: large, gesture: touch))
        .modifier(OnScreenModifier(visible: $onScreen))
        .modifier(DialWakeWatch(on: wakes))
        .onAppear {
            guard origin == nil else { return }
            origin = DialMark.blank
            changedAt = Date()
        }
        .onChange(of: change) { old, _ in
            let moment = Date()
            // Read before `settled` falls: it says whether the old day had arrived.
            origin = marks(goal(old), at: moment)
            growing = false
            settled = false
            changedAt = moment
        }
        // The chosen thing follows a day that changed under it.
        .onChange(of: day) { _, next in
            if let own { self.own = next.selection(at: Int(own.aim)) }
        }
        // Every dial has arrived by then; a small one also rests, for seven of them must not run seven clocks.
        .task(id: change) {
            settled = false
            try? await Task.sleep(for: .seconds(2.2))
            if !Task.isCancelled { settled = true }
        }
        .onChange(of: finger == nil) { _, lifted in if lifted { grabbed = nil } }
        .sensoryFeedback(.selection, trigger: finger.map { DialMath.bar(of: $0) })
        .modifier(DialVoice(label: label, value: spokenValue, adjust: large ? step : nil))
    }

    // MARK: Drawing

    /// A little darkness under the bars, so the soft ones stay readable where the ground glows.
    private var shade: some View {
        RadialGradient(colors: [Color.black.opacity(0.26), Color.black.opacity(0.2), Color.black.opacity(0)], center: .center, startRadius: 0, endRadius: size * 0.54)
            .frame(width: size * 1.08, height: size * 1.08)
            .allowsHitTesting(false)
    }

    private func goal(_ change: Change) -> [DialMark] {
        DialMark.all(change.day, lit: change.lit, focus: change.focus, now: change.now)
    }

    private var ring: some View {
        let goal = self.goal(change)
        return TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: still)) { timeline in
            let waved: Double? = wake == nil ? nil : opening?.circleTime(at: timeline.date)
            let bars: [DialMark] = wake == nil ? marks(goal, at: timeline.date) : DialMark.waking(goal, time: waved)
            let around: Double = wake == nil ? 1 : DialMark.around(waved)
            // A small dial's wave never moves, so it does not jump when the picture comes to rest.
            let time: Double = still || look == .still ? Self.stillTime : SignalClock.time(timeline.date)
            Canvas { context, canvas in
                draw(bars, around: around, in: &context, canvas: canvas, time: time)
            }
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static let glide = 0.55
    private static let sweep = 1.0
    /// A moment where the breath is half open.
    private static let stillTime = 1.75

    private func marks(_ goal: [DialMark], at date: Date) -> [DialMark] {
        // Once settled the day stands, whatever the timeline says: one that never ticks (seen on a pushed page) left the ring empty.
        if still || settled { return goal }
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

    private func draw(_ marks: [DialMark], around: Double, in context: inout GraphicsContext, canvas: CGSize, time: Double) {
        let middle = CGPoint(x: canvas.width / 2, y: canvas.height / 2)
        let scale = Double(radius) / 145
        for (i, mark) in marks.enumerated() where mark.length > 0.001 {
            let minute = (Double(i) + 0.5) * Double(DialClock.step)
            let shape = mark.shape(at: i, time: time)
            // A chosen bar grows outward.
            let outer = Double(radius) * (1 - shape.from + 0.05 * mark.lift)
            let inner = Double(radius) * (1 - shape.from - shape.length)
            var path = Path()
            path.move(to: DialMath.point(minute, center: middle, radius: CGFloat(outer)))
            path.addLine(to: DialMath.point(minute, center: middle, radius: CGFloat(inner)))
            let width = CGFloat(max(1.1, mark.width * scale))
            context.stroke(path, with: .color(mark.color(shape.alpha)), style: StrokeStyle(lineWidth: width, lineCap: .round))
        }
        guard around > 0 else { return }
        context.opacity = around
        if marked, supplement == nil { drawHours(in: &context, middle: middle) }
        if look != .still { DialDots.draw(actions, alpha: lit.isEmpty && focus == nil ? 1 : 0.4, center: middle, radius: radius, time: time, in: &context) }
    }

    /// A small dot inside the ring at every hour, a larger one at midnight, 6, noon and 18: somewhere to find one's way, never named
    /// (owner, 2026-12-23).
    private func drawHours(in context: inout GraphicsContext, middle: CGPoint) {
        for hour in 0..<24 {
            let quarter = hour % 6 == 0
            let place = DialMath.point(Double(hour * 60), center: middle, radius: radius * 0.66)
            let half: CGFloat = quarter ? 1.9 : 1.05
            let spot = CGRect(x: place.x - half, y: place.y - half, width: 2 * half, height: 2 * half)
            context.fill(Path(ellipseIn: spot), with: .color(Color.white.opacity(quarter ? 0.85 : 0.5)))
        }
    }

    private var icons: some View {
        let reach: CGFloat = radius + Self.iconReach(actions: !actions.isEmpty)
        let middle = CGPoint(x: size / 2, y: size / 2)
        return ZStack {
            ForEach(DialIcons.all(day, radius: Double(reach))) { icon in
                Image(systemName: icon.symbol)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.white.opacity(light(icon)))
                    .position(DialMath.point(icon.place, center: middle, radius: reach))
            }
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func light(_ icon: DialIcon) -> Double {
        if let focus {
            let holds = DialClock.holds(icon.minute, start: focus.start - DialClock.step, length: focus.length + DialClock.step * 2)
            return holds ? 1 : DialMark.dimmed
        }
        if !lit.isEmpty { return lit.contains(icon.kind) ? 0.92 : DialMark.dimmed }
        return icon.ahead ? DialMark.ahead : 0.92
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

    // MARK: The hand

    /// Where the hand stands: what a row points to, else now, else the chosen thing. While a time is moved the knob does that work.
    private var aim: Double? {
        guard handle == nil else { return nil }
        if let point { return point.aim }
        if let now { return Double(now) }
        return chosen?.aim
    }

    /// Where the supplements' signs stand.
    private var signs: [Double] {
        guard let supplements, look != .still else { return [] }
        return supplements.places(track: Double(radius + track), width: DialSupplementLayer.room(supplements, small: !large))
    }

    /// The triangle steps out where a dot or a sign stands under it.
    private var lift: CGFloat {
        guard let aim else { return 0 }
        let room = DialDots.room(radius: radius)
        let near = DialDots.minutes(actions, radius: radius).contains { abs(DialMath.way(from: aim, to: $0)) < room }
        let reach: Double = 13 / (Double(radius + track) * 2 * .pi) * Double(DialClock.day)
        let sign = signs.contains { abs(DialMath.way(from: aim, to: $0)) < reach }
        // Without dots a quiet dial's signs stand on the triangle's own track; with icons they are far outside it.
        if quiet, sign { return near ? track + 1 : (actions.isEmpty ? 11 : 0) }
        return near ? 11 : 0
    }

    // MARK: The middle

    /// Only a small still dial says anything: the hours of sleep.
    @ViewBuilder
    private var middle: some View {
        if look == .still, let asleep = day.asleepMinutes {
            let hours = DialWords.hours(asleep)
            let number: CGFloat = size * 0.22
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(hours.value).font(.system(size: number, weight: .light)).tracking(-1).monospacedDigit()
                if let unit = hours.unit { Text(unit).font(.system(size: max(9, number * 0.32))) }
            }
            .foregroundStyle(Color.white)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(width: radius * 1.06)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    // MARK: Touch

    private var touch: some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($finger) { value, finger, _ in finger = minute(at: value.location) }
            .onChanged { value in
                guard let handle, let onMove, grabbed != nil || DialDrag.isDrag(value.translation) else { return }
                let started = minute(at: value.startLocation)
                let grab = grabbed ?? DialGrab(holds: DialDrag.starts(started, on: handle.chosen), time: handle.minute, finger: started)
                if grabbed == nil { grabbed = grab }
                guard grab.holds else { return }
                let next = DialDrag.moved(grab.time, fingerFrom: grab.finger, fingerTo: minute(at: value.location))
                if next != handle.minute { onMove(next) }
            }
            .onEnded { value in
                guard grabbed == nil, !DialDrag.isDrag(value.translation) else { return }
                tap(minute(at: value.location))
            }
    }

    /// A tap chooses what is there, or lets go of it. It never moves anything.
    private func tap(_ place: Int) {
        if let onPick {
            onPick(place)
            return
        }
        let hit = day.selection(at: place)
        let next: DialStop? = hit == chosen ? nil : hit
        if let selection { selection.wrappedValue = next } else { own = next }
        onSelect?(next)
    }

    private func minute(at point: CGPoint) -> Int { DialMath.minute(at: point, center: CGPoint(x: size / 2, y: size / 2)) }

    // MARK: VoiceOver

    private var label: String {
        var parts: [String] = [DialWords.summary(day), DialWords.actions(actions, wake: day.wake)]
        if let supplements { parts.append(DialWords.supplements(supplements)) }
        return parts.filter { !$0.isEmpty }.joined(separator: " ")
    }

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
struct DialRing: Shape {
    let edge: CGFloat
    /// How far in from the rim it goes, as a share of the radius.
    var depth: CGFloat = 0.42

    func path(in rect: CGRect) -> Path {
        let outer = rect.insetBy(dx: max(0, edge - 16), dy: max(0, edge - 16))
        let reach = (rect.width / 2 - edge) * depth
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
