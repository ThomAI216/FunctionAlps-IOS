import SwiftUI

/// Today's food as a living drawing (`FoodDayPainter`); under 130 points high it takes its small form, for a card. It fills its frame,
/// takes no touches and rests for Reduce Motion, in the background and off screen; what stands around it says it in words.
struct FoodDayDrawing: View {
    let picture: FoodDayPicture

    private static let glide: Double = 0.9

    @State private var before: FoodDayPicture?
    @State private var changedAt = Date.distantPast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        FoodLivingCanvas { context, size, time, date in
            FoodDayPainter(picture: shown(picture, at: date), size: size, time: time).draw(in: &context)
        }
        .onChange(of: picture) { old, _ in
            let now = Date()
            // From where it stands, also in the middle of a glide.
            before = shown(old, at: now)
            changedAt = now
        }
    }

    private func shown(_ goal: FoodDayPicture, at date: Date) -> FoodDayPicture {
        guard !reduceMotion, let before else { return goal }
        let share: Double = min(1, max(0, date.timeIntervalSince(changedAt) / Self.glide))
        return goal.from(before, share: 1 - pow(1 - share, 3))
    }
}

/// One frame of it, for a place that does not move (a widget).
struct FoodDayStill: View {
    let picture: FoodDayPicture

    var body: some View {
        Canvas { context, size in
            FoodDayPainter(picture: picture, size: size, time: FoodLivingCanvas.restingTime).draw(in: &context)
        }
        .accessibilityHidden(true)
    }
}

/// The clock both food drawings move on: 20 frames a second, one fixed moment for Reduce Motion, asleep off screen and in the background.
struct FoodLivingCanvas: View {
    let paint: (inout GraphicsContext, CGSize, Double, Date) -> Void

    nonisolated static let restingTime: Double = 2

    @State private var onScreen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    init(_ paint: @escaping (inout GraphicsContext, CGSize, Double, Date) -> Void) { self.paint = paint }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: reduceMotion || !onScreen || scenePhase != .active)) { timeline in
            let date = timeline.date
            let time: Double = reduceMotion ? Self.restingTime : date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000)
            Canvas { context, size in paint(&context, size, time, date) }
        }
        .modifier(OnScreenModifier(visible: $onScreen))
        .onDisappear { onScreen = false }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Builds today's picture from what was logged and the member's own day, and keeps it on the clock.
struct FoodDayReader<Content: View>: View {
    /// Today's meals.
    let meals: [MealLog]
    /// Marks and digestion estimates: whoever knows them hands them over.
    var extras = FoodDayPicture.Extras()
    @ViewBuilder let content: (FoodDayPicture) -> Content
    @Environment(AppDependencies.self) private var dependencies

    private var life: FoodLifeService { dependencies.foodLife }

    var body: some View {
        TimelineView(.everyMinute) { timeline in content(picture(at: timeline.date)) }
            // A failed read leaves what was logged on the line.
            .task(id: life.version) { _ = await life.ownDay(PlanLogic.dayKey(Date())) }
    }

    private func picture(at date: Date) -> FoodDayPicture {
        let today = PlanLogic.dayKey(date)
        let plan = FoodDayPicture.Plan(read: life.read, day: life.days[today], weekday: YourDay.weekday(today))
        return FoodDayPicture(logged: meals, plan: plan, extras: extras, minute: HomeClock.minuteOfDay(at: date))
    }
}

/// The meals' hours, written under the drawing's line. Lay it over a drawing of the same height.
struct FoodDayHours: View {
    let picture: FoodDayPicture
    let height: CGFloat
    @ScaledMetric(relativeTo: .caption) private var label: CGFloat = 38

    var body: some View {
        GeometryReader { geo in
            ForEach(picture.labels(width: Double(geo.size.width), inset: FoodDayPainter.inset(Double(height)), label: Double(label))) { hour in
                Text(hour.text).font(FATypography.sans(12.5, relativeTo: .caption)).monospacedDigit()
                    .lineLimit(1).fixedSize()
                    .opacity(hour.state == .eaten ? 1 : 0.8)
                    .position(x: CGFloat(hour.x), y: CGFloat(FoodDayPainter.hoursTop(Double(height))) + label * 0.21)
            }
        }
        .frame(height: height)
        .foregroundStyle(Color.white)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// What the colours are, on one line where it fits.
struct FoodDayLegend: View {
    /// Without amounts the three lines say nothing, so their names stay away.
    var showsLines = true
    /// One meal, or the day's meals.
    var one = false

    private struct Entry: Identifiable {
        let id: String
        let ink: FoodDayInk.RGB
    }

    private var entries: [Entry] {
        let meal = one ? String(localized: "meal.type.other", defaultValue: "Meal") : String(localized: "life.dial.meals", defaultValue: "Meals")
        let hours = [
            Entry(id: meal, ink: FoodDayInk.meal),
            Entry(id: String(localized: "marker.digestion", defaultValue: "Digestion"), ink: FoodDayInk.digestion),
        ]
        guard showsLines else { return hours }
        return hours + [
            Entry(id: String(localized: "macros.protein", defaultValue: "Protein"), ink: FoodDayInk.protein),
            Entry(id: String(localized: "macros.carbs", defaultValue: "Carbs"), ink: FoodDayInk.carbs),
            Entry(id: String(localized: "macros.fats", defaultValue: "Fats"), ink: FoodDayInk.fat),
        ]
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 11) { ForEach(entries) { entry($0, key: 13, gap: 5) } }
            HStack(spacing: 7) { ForEach(entries) { entry($0, key: 9, gap: 4) } }
            FuelFlow(spacing: 8) { ForEach(entries) { entry($0, key: 13, gap: 5) } }
        }
        .foregroundStyle(Color.white)
        .accessibilityHidden(true)
    }

    private func entry(_ entry: Entry, key: CGFloat, gap: CGFloat) -> some View {
        HStack(spacing: gap) {
            Capsule().fill(FoodDayInk.color(entry.ink)).frame(width: key, height: 3)
            Text(entry.id).font(FATypography.sans(12.5, relativeTo: .caption)).lineLimit(1).fixedSize()
        }
    }
}

extension FoodDayLegend {
    init(_ picture: FoodDayPicture) { self.init(showsLines: picture.hasAmounts || picture.meals.isEmpty) }
}

/// The drawing in words.
enum FoodDayWords {
    static func spoken(_ picture: FoodDayPicture) -> String {
        var lines = [String(localized: "food.day.a11y.title", defaultValue: "Your food day.")]
        let eaten = list(picture, .eaten)
        let coming = list(picture, .coming)
        if !eaten.isEmpty { lines.append(String(localized: "food.day.a11y.eaten", defaultValue: "Eaten: \(eaten).")) }
        if !coming.isEmpty { lines.append(String(localized: "food.day.a11y.coming", defaultValue: "Still to come: \(coming).")) }
        if eaten.isEmpty, coming.isEmpty { lines.append(String(localized: "food.day.a11y.none", defaultValue: "Nothing logged yet.")) }
        let training = picture.training.filter { !$0.light }.map { clock($0.from) }.joined(separator: ", ")
        if !training.isEmpty { lines.append(String(localized: "food.day.a11y.training", defaultValue: "Training: \(training).")) }
        let marks = picture.marks.map { $0.label + " " + clock($0.hour) }.joined(separator: ", ")
        if !marks.isEmpty { lines.append(String(localized: "food.day.a11y.marks", defaultValue: "Also: \(marks).")) }
        return lines.joined(separator: " ")
    }

    private static func list(_ picture: FoodDayPicture, _ state: FoodDayPicture.State) -> String {
        picture.meals.filter { $0.state == state }.map { meal in
            let name: String = meal.slot.map(DayWords.meal) ?? String(localized: "meal.type.other", defaultValue: "Meal")
            return name + " " + clock(meal.hour)
        }.joined(separator: ", ")
    }

    private static func clock(_ hour: Double) -> String { DialClock.text(Int((hour * 60).rounded())) }
}
