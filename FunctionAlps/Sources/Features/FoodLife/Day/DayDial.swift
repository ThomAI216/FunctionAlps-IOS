import SwiftUI

/// A time the member is moving on the dial: a white knob on the ring.
struct DialHandle: Equatable, Sendable {
    let minute: Int
    let name: String
}

/// The 24 hours as 96 fine bars, noon on top and midnight at the bottom. A drag on the ring says what is there; with a
/// `handle` the drag moves that time. It needs a deep ground behind it. Under 200 points it is a still picture for a card.
///
/// Beside a list (about 190 points): `DayDial(day:size:look: .compact, point:actions:)`. It moves and shows every sign, the
/// triangle and the action dots, with no words inside; the card around it takes the tap.
struct DayDial: View {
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
    /// The hand walks through the day by itself.
    let tours: Bool
    /// The day's actions, as dots outside the ring.
    let actions: [DialAction]
    /// When the supplements are taken, as signs outside the ring. Nil = the page does not show them.
    let supplements: DialSupplements?
    /// The one supplement whose hours are lit inside the ring.
    let supplement: String?
    /// The bars step back, for a page about something else.
    let quiet: Bool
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
    /// Counts the hand's steps; 0 is the rest between two rounds.
    @State private var tour = 0
    @GestureState private var finger: Int? = nil
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    /// `onPick`: a tap on the ring. `onMove`: the handle's new time, in steps of 15 minutes.
    init(day: DialDay, size: CGFloat, look: Look? = nil, selected: DialKind? = nil, lit: Set<DialKind> = [], center: Center = .sleep, handle: DialHandle? = nil,
         point: DialStop? = nil, tours: Bool = false, actions: [DialAction] = [], supplements: DialSupplements? = nil, supplement: String? = nil, quiet: Bool = false,
         onMove: (@MainActor (Int) -> Void)? = nil, onPick: (@MainActor (Int) -> Void)? = nil) {
        self.day = day
        self.size = size
        self.look = look ?? (size >= 200 ? .large : .still)
        self.lit = selected.map { [$0] } ?? lit
        self.center = center
        self.handle = handle
        self.point = point
        self.tours = tours
        self.actions = actions
        self.supplements = supplements
        self.supplement = supplement
        self.quiet = quiet
        self.onMove = onMove
        self.onPick = onPick
    }

    private struct Change: Equatable { let day: DialDay; let lit: Set<DialKind> }

    private var large: Bool { look == .large }
    /// The room around the ring: "12:00" and "Midnight", the triangle, the dots.
    private var edge: CGFloat {
        let more = supplements != nil
        switch look {
        case .large: return actions.isEmpty ? (more ? 23 : 20) : (more ? 33 : 26)
        case .compact: return actions.isEmpty ? (more ? 14 : 11) : (more ? 24 : 19)
        case .still: return 1
        }
    }
    /// The supplements' own track, outside the actions' dots.
    private var track: CGFloat {
        if large { return actions.isEmpty ? 10 : 20 }
        return actions.isEmpty ? 8 : 17
    }
    private var radius: CGFloat { size / 2 - edge }
    private var still: Bool { reduceMotion || !onScreen || scenePhase != .active || (look == .still && settled) }
    private var change: Change { Change(day: day, lit: lit) }

    var body: some View {
        ZStack {
            shade
            ring.opacity(quiet ? 0.42 : 1)
            if let supplements, look != .still {
                DialSupplementLayer(supplements: supplements, radius: radius, reach: track, small: !large, chosen: supplement, faint: !lit.isEmpty, still: still)
            }
            if large { edgeLabels }
            if look != .still { DialHand(aim: aim, radius: radius, quick: finger != nil, small: !large, lift: lift) }
            if let handle { knob(handle) }
            if center == .sleep, look != .compact { middle }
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
            // Read before `settled` falls: it says whether the old day had arrived.
            origin = marks(goal(old.day, old.lit), at: now)
            growing = false
            settled = false
            changedAt = now
        }
        // Every dial has arrived by then; a small one also rests, for seven of them must not run seven clocks.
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
        .task(id: touring) {
            while touring {
                try? await Task.sleep(for: .seconds(2.6))
                if Task.isCancelled { return }
                tour += 1
            }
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

    /// The signs keep their size better than the bars, so on a small dial they need more room between them.
    private func goal(_ day: DialDay, _ lit: Set<DialKind>) -> [DialMark] {
        DialMark.all(day, lit: lit, room: DialMark.signRoom * signScale / min(1, Double(radius) / 145))
    }

    private var signScale: Double { min(1, max(0.75, Double(radius) / 145)) }

    private var ring: some View {
        let goal = self.goal(day, lit)
        return TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: still)) { timeline in
            let bars: [DialMark] = marks(goal, at: timeline.date)
            // A small dial's wave never moves, so it does not jump when the picture comes to rest.
            let time: Double = still || look == .still ? Self.stillTime : SignalClock.time(timeline.date)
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

    private func draw(_ marks: [DialMark], in context: inout GraphicsContext, canvas: CGSize, time: Double) {
        let middle = CGPoint(x: canvas.width / 2, y: canvas.height / 2)
        let scale = Double(radius) / 145
        for (i, mark) in marks.enumerated() where mark.length > 0.001 {
            let minute = (Double(i) + 0.5) * Double(DialClock.step)
            let shape = mark.shape(at: i, time: time)
            let outer = Double(radius) * (1 - shape.from)
            let inner = Double(radius) * (1 - shape.from - shape.length)
            var path = Path()
            path.move(to: DialMath.point(minute, center: middle, radius: CGFloat(outer)))
            path.addLine(to: DialMath.point(minute, center: middle, radius: CGFloat(inner)))
            let width = CGFloat(max(1.1, mark.width * scale))
            context.stroke(path, with: .color(mark.color(shape.alpha)), style: StrokeStyle(lineWidth: width, lineCap: .round))
            if look != .still, mark.dot > 0.02 { DialSigns.draw(mark, index: i, center: middle, radius: radius, scale: signScale, time: time, in: &context) }
        }
        if look != .still { DialDots.draw(actions, alpha: lit.isEmpty ? 1 : 0.4, center: middle, radius: radius, time: time, in: &context) }
    }

    private var edgeLabels: some View {
        VStack {
            Text(verbatim: "12:00").opacity(covered(720, by: 45) ? 0 : 1)
            Spacer(minLength: 0)
            Text(String(localized: "life.dial.midnight", defaultValue: "Midnight")).opacity(covered(0, by: 60) ? 0 : 1)
        }
        .font(.system(size: 12))
        .foregroundStyle(Color.white.opacity(0.9))
        .frame(height: size)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The triangle or a supplement stands where a word is: the word steps out.
    private func covered(_ minute: Int, by reach: Int) -> Bool {
        if signs.contains(where: { abs(DialMath.way(from: Double(minute), to: $0)) <= Double(reach) }) { return true }
        guard let aim else { return false }
        return DialClock.distance(minute, Int(aim) % 1440) <= reach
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

    /// The hand walks only while nobody is touching, moving, reading or lighting anything, and somebody can see it.
    private var touring: Bool {
        let free = finger == nil && picked == nil && handle == nil && point == nil && lit.isEmpty
        return tours && large && free && center == .sleep && !still && !voiceOver
    }

    private var stop: DialStop? {
        if let point { return point }
        guard touring else { return nil }
        let stops = day.stops
        let place = tour % (stops.count + 1)
        return place == 0 ? nil : stops[place - 1]
    }

    /// Where the hand stands. While a time is moved the knob does that work.
    private var aim: Double? {
        guard handle == nil else { return nil }
        if let minute = finger ?? picked {
            guard center == .sleep else { return nil }
            if let moment = day.moment(at: minute) { return Double(moment.start) + Double(moment.length) / 2 }
            return Double(minute)
        }
        return stop?.aim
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
        // Without dots the signs stand on the triangle's own track.
        if sign { return near ? track + 1 : (actions.isEmpty ? 11 : 0) }
        return near ? 11 : 0
    }

    private var reading: Reading? {
        if let handle, finger == nil || grabbed == true { return Reading(time: DialClock.text(handle.minute), name: handle.name) }
        guard large else { return nil }
        guard let minute = finger ?? picked else { return stop.map { Reading(time: DialClock.text($0.minute), name: $0.name) } }
        // A meal or a training says when it starts, not where the finger is.
        let start = day.moment(at: minute)?.start ?? minute / DialClock.step * DialClock.step
        return Reading(time: DialClock.text(start), name: DialWords.name(at: minute, in: day))
    }

    @ViewBuilder
    private var middle: some View {
        if let reading {
            words(reading.time, unit: nil, under: reading.name)
        } else if large, lit.count == 1, let kind = lit.first, kind != .sleep, kind != .digesting, day.kinds.contains(kind) {
            // What is lit says how much of it there is.
            let amount = DialWords.parts(kind, day)
            words(amount.value, unit: amount.unit, under: DialWords.name(kind, day))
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
