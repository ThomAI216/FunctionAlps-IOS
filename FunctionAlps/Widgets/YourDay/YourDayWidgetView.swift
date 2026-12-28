import SwiftUI
import WidgetKit

/// "Your day" at one moment, in the size it was given. What the Home Screen shows is in `DayWidgetViews`, shared with the app's showcase.
struct YourDayWidgetView: View {
    let entry: YourDayEntry
    /// The day as an arc from waking to bed, in place of the circle.
    var arc = false
    @Environment(\.widgetFamily) private var family

    private static let hub = URL(string: "functionalps://nutrition/life")
    private static let camera = URL(string: "functionalps://food?capture=1")

    var body: some View {
        if let day = entry.day {
            let now = YourDayNow(day, at: entry.minute)
            face(day, now)
                .containerBackground(for: .widget) { ground(day.date) }
                .widgetURL(family == .systemSmall && mealNow(now) ? Self.camera : Self.hub)
        } else {
            Text(String(localized: "widget.day.open", defaultValue: "Open the app once to see your day here"))
                .font(.custom("DMSans-Regular", size: 15, relativeTo: .body))
                .foregroundStyle(.white).multilineTextAlignment(.center).padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { ground("open") }
                .containerBackground(for: .widget) { ground("open") }
        }
    }

    @ViewBuilder
    private func face(_ day: YourDaySnapshot, _ now: YourDayNow) -> some View {
        let whole = DayWidgetFace(day: day, minute: entry.minute, title: title(now), sub: sub(now), greeting: greeting, talk: entry.talk)
        switch family {
        case .systemLarge:
            if arc { DayArcLarge(face: whole) } else { DayCircleLarge(face: whole) }
        case .systemMedium:
            if arc { DayArcMedium(face: whole) } else { DayCircleMedium(face: whole) }
        case .accessoryCircular: circular(day, now)
        case .accessoryRectangular: rectangular(now)
        case .accessoryInline: Text(verbatim: headLine(now))
        default:
            YourDayCircle(day: day, minute: entry.minute).padding(9)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { ground(day.date) }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(leftLine(now))
        }
    }

    @ViewBuilder
    private func ground(_ day: String) -> some View {
        switch family {
        case .accessoryCircular, .accessoryRectangular, .accessoryInline: Color.clear
        default: DayGroundView(scenery: .pick(day: day, minute: entry.minute))
        }
    }

    private func mealNow(_ now: YourDayNow) -> Bool {
        if case .row(let row, let isNow, _) = now.head { return row.isMeal && isNow }
        return false
    }

    private var greeting: String {
        switch entry.minute / 60 {
        case 5..<12: String(localized: "home.greeting.morning", defaultValue: "Good morning")
        case 12..<18: String(localized: "home.greeting.afternoon", defaultValue: "Good afternoon")
        default: String(localized: "home.greeting.evening", defaultValue: "Good evening")
        }
    }

    // MARK: The Lock Screen

    private func circular(_ day: YourDaySnapshot, _ now: YourDayNow) -> some View {
        ZStack {
            AccessoryWidgetBackground()
            YourDayDial(day: day, minute: entry.minute, plain: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(leftLine(now))
    }

    private func rectangular(_ now: YourDayNow) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: headLine(now)).font(.headline).lineLimit(1)
            ForEach(now.rows.prefix(2)) { row in Text(verbatim: thenLine(row)).font(.subheadline).lineLimit(1) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Words

    private func title(_ now: YourDayNow) -> String {
        switch now.head {
        case .row(let row, _, _): row.name
        case .bed: String(localized: "widget.day.bedWord", defaultValue: "Bed")
        case .plan(let plan): plan.title
        case .night: String(localized: "widget.day.night", defaultValue: "Good night")
        case .rest: String(localized: "widget.day.rest", defaultValue: "The rest of the day is yours")
        }
    }

    private func sub(_ now: YourDayNow) -> String? {
        switch now.head {
        case .row(let row, let isNow, let wait):
            if isNow, wait == 0 { return String(localized: "widget.day.now", defaultValue: "Now") }
            if wait <= YourDayNow.near { return String(localized: "widget.day.in", defaultValue: "In \(Self.wait(wait))") }
            return row.minute.map { String(localized: "widget.day.at", defaultValue: "At \(Self.clock($0))") }
        case .bed(let wait): return String(localized: "widget.day.in", defaultValue: "In \(Self.wait(wait))")
        case .rest: return nil
        case .plan(let plan):
            guard let week = plan.week else { return String(localized: "widget.day.plan", defaultValue: "My plan") }
            return String(localized: "widget.day.planWeek", defaultValue: "My plan · week \(week)")
        case .night: return entry.day.map { String(localized: "widget.day.tomorrow", defaultValue: "Your day starts at \(Self.clock($0.wake))") }
        }
    }

    /// For the lock screen: never the name of the plan, anyone can read it there.
    private func headLine(_ now: YourDayNow) -> String {
        if case .plan = now.head { return now.rows.first.map { thenLine($0) } ?? String(localized: "food.life.day", defaultValue: "Your day") }
        if case .bed(let wait) = now.head { return String(localized: "widget.day.bed", defaultValue: "Bed in \(Self.wait(wait))") }
        guard case .row(let row, _, _) = now.head, let minute = row.minute else { return title(now) }
        return row.name + " · " + Self.clock(minute)
    }

    private func thenLine(_ row: YourDayNow.Row) -> String {
        guard let minute = row.minute else { return String(localized: "widget.day.then", defaultValue: "Then: \(row.name)") }
        return String(localized: "widget.day.thenAt", defaultValue: "Then: \(row.name), \(Self.clock(minute))")
    }

    /// Spoken by VoiceOver only.
    private func leftLine(_ now: YourDayNow) -> String {
        let hours = Self.hours(now.left)
        return now.part == .night
            ? String(localized: "widget.day.sleepLeft", defaultValue: "\(hours) h until you wake up")
            : String(localized: "widget.day.dayLeft", defaultValue: "\(hours) h left today")
    }

    /// "7", "2½": to the half hour.
    static func hours(_ minutes: Int) -> String {
        let halves = Int((Double(minutes) / 30).rounded())
        let whole = halves / 2
        guard halves % 2 == 1 else { return String(whole) }
        return whole == 0 ? "½" : "\(whole)½"
    }

    /// "35 min", "1 h 20".
    static func wait(_ minutes: Int) -> String {
        guard minutes >= 60 else { return "\(minutes) min" }
        return minutes % 60 == 0 ? "\(minutes / 60) h" : String(format: "%d h %02d", minutes / 60, minutes % 60)
    }

    static func clock(_ minute: Int) -> String { String(format: "%d:%02d", minute / 60 % 24, minute % 60) }
}
