import SwiftUI
import WidgetKit

struct YourDayWidgetView: View {
    let entry: YourDayEntry
    @Environment(\.widgetFamily) private var family

    private static let hub = URL(string: "functionalps://nutrition/life")
    private static let camera = URL(string: "functionalps://food?capture=1")

    var body: some View {
        if let day = entry.day {
            let now = YourDayNow(day, at: entry.minute)
            face(day, now)
                .containerBackground(for: .widget) { ground(now.part) }
                .widgetURL(family == .systemSmall && mealNow(now) ? Self.camera : Self.hub)
        } else {
            Text(String(localized: "widget.day.open", defaultValue: "Open the app once to see your day here"))
                .font(.custom("DMSans-Regular", size: 15, relativeTo: .body))
                .foregroundStyle(.white).multilineTextAlignment(.center).padding(16)
                .containerBackground(for: .widget) { ground(.day) }
        }
    }

    @ViewBuilder
    private func face(_ day: YourDaySnapshot, _ now: YourDayNow) -> some View {
        switch family {
        case .systemLarge: large(day, now)
        case .systemMedium: medium(day, now)
        case .accessoryCircular: circular(day, now)
        case .accessoryRectangular: rectangular(now)
        case .accessoryInline: Text(verbatim: [headLine(now), leftLine(now)].joined(separator: " · "))
        default: small(day, now)
        }
    }

    // MARK: Sizes

    private func large(_ day: YourDaySnapshot, _ now: YourDayNow) -> some View {
        VStack(spacing: 0) {
            dial(day, now, number: 46)
            HStack(spacing: 10) {
                words(now, size: 23)
                if let camera = Self.camera, mealNow(now) { Link(destination: camera) { cameraButton(48) } }
            }
            .frame(minHeight: 54)
            .padding(.top, 8)
            // The drawing runs off the right edge, clear of the words.
            .background(alignment: .trailing) {
                if !mealNow(now) { drawing(now).frame(width: 150, height: 78).offset(x: 34, y: -4) }
            }
            if !now.rows.isEmpty {
                Rectangle().fill(Color.white.opacity(0.3)).frame(height: 0.75).padding(.top, 8).padding(.bottom, 4)
                ForEach(now.rows.prefix(2)) { row in line(row) }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 18).padding(.top, 12).padding(.bottom, 12)
    }

    private func medium(_ day: YourDaySnapshot, _ now: YourDayNow) -> some View {
        HStack(spacing: 12) {
            dial(day, now, number: 31)
            VStack(alignment: .leading, spacing: 0) {
                words(now, size: 21)
                Spacer(minLength: 4)
                if mealNow(now), let camera = Self.camera {
                    HStack(alignment: .bottom, spacing: 8) {
                        if let row = now.rows.first { Text(verbatim: thenLine(row)).font(sans(13)).opacity(0.88).lineLimit(2) }
                        Spacer(minLength: 0)
                        Link(destination: camera) { cameraButton(44) }
                    }
                } else {
                    drawing(now).frame(maxWidth: .infinity).frame(height: 66).offset(x: 18)
                }
            }
            .padding(.vertical, 6)
        }
        .foregroundStyle(.white)
        .padding(.leading, 10).padding(.trailing, 16).padding(.vertical, 10)
    }

    private func small(_ day: YourDaySnapshot, _ now: YourDayNow) -> some View {
        dial(day, now, number: 32).foregroundStyle(.white).padding(9)
    }

    private func circular(_ day: YourDaySnapshot, _ now: YourDayNow) -> some View {
        ZStack {
            AccessoryWidgetBackground()
            YourDayDial(day: day, minute: entry.minute, plain: true)
            Text(verbatim: Self.hours(now.left)).font(.system(size: 17, weight: .medium)).minimumScaleFactor(0.6)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(leftLine(now))
    }

    private func rectangular(_ now: YourDayNow) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: headLine(now)).font(.headline).lineLimit(1)
            if let row = now.rows.first { Text(verbatim: thenLine(row)).font(.subheadline).lineLimit(1) }
            Text(verbatim: leftLine(now)).font(.subheadline).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Pieces

    private func dial(_ day: YourDaySnapshot, _ now: YourDayNow, number: CGFloat) -> some View {
        YourDayDial(day: day, minute: entry.minute)
            .overlay {
                VStack(spacing: 0) {
                    Text(verbatim: Self.hours(now.left)).font(.system(size: number, weight: .light)).tracking(-1)
                    Text(unit(now)).font(sans(number > 40 ? 14 : 12)).opacity(0.9)
                }
                .lineLimit(1).minimumScaleFactor(0.6)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(leftLine(now))
    }

    /// The drawing of the thing of the moment. A widget cannot play it: each entry shows it a little further on.
    @ViewBuilder
    private func drawing(_ now: YourDayNow) -> some View {
        if let art = now.head.art {
            let time: Double = 2 + Double(entry.minute) / 5 * 0.45
            Canvas { context, size in
                guard size.width > 1, size.height > 1 else { return }
                var brush = FineBrush(context: context, tint: .white, size: size, t: time)
                FineScene.draw(Self.kind(art), with: &brush)
            }
            .mask(LinearGradient(colors: [.white.opacity(0.35), .white], startPoint: .leading, endPoint: .center))
            .accessibilityHidden(true)
        } else {
            Color.clear
        }
    }

    private static func kind(_ art: YourDaySnapshot.Art) -> FineArtKind {
        switch art {
        case .food: .molecule
        case .move: .move
        case .breath: .breath
        case .mind: .mind
        case .sun: .sun
        case .sleep: .sleep
        case .plan: .ridge
        }
    }

    private func mealNow(_ now: YourDayNow) -> Bool {
        if case .row(let row, let isNow, _) = now.head { return row.isMeal && isNow }
        return false
    }

    private func words(_ now: YourDayNow, size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: title(now)).font(.custom("DMSerifDisplay-Regular", size: size, relativeTo: .title3)).lineLimit(2).minimumScaleFactor(0.75)
            if let sub = sub(now) { Text(verbatim: sub).font(sans(14)).opacity(0.9).lineLimit(2) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func line(_ row: YourDayNow.Row) -> some View {
        HStack(spacing: 12) {
            Circle().strokeBorder(Color.white.opacity(0.75), lineWidth: 1.4).frame(width: 20, height: 20).accessibilityHidden(true)
            Text(verbatim: row.name).font(sans(16)).lineLimit(1)
            Spacer(minLength: 4)
            if let minute = row.minute { Text(verbatim: Self.clock(minute)).font(sans(14)).opacity(0.88) }
        }
        .frame(height: 34)
    }

    private func cameraButton(_ size: CGFloat) -> some View {
        Image(systemName: "camera").font(.system(size: size * 0.4)).foregroundStyle(Color.dayWidget(0x1A1A16))
            .frame(width: size, height: size).background(Color.white, in: Circle())
            .accessibilityLabel(String(localized: "widget.day.photo", defaultValue: "Take a picture of your meal"))
    }

    private func sans(_ size: CGFloat) -> Font { .custom("DMSans-Regular", size: size, relativeTo: .body) }

    // MARK: Words

    private func title(_ now: YourDayNow) -> String {
        switch now.head {
        case .row(let row, _, _): row.name
        case .bed(let wait): String(localized: "widget.day.bed", defaultValue: "Bed in \(Self.wait(wait))")
        case .plan(let plan): plan.title
        case .night: String(localized: "widget.day.night", defaultValue: "Good night")
        case .rest: String(localized: "widget.day.rest", defaultValue: "The rest of the day is yours")
        }
    }

    private func sub(_ now: YourDayNow) -> String? {
        switch now.head {
        case .row(let row, let isNow, let wait):
            if isNow, wait == 0, row.isMeal { return String(localized: "widget.day.picture", defaultValue: "Now · one picture is enough") }
            if isNow, wait == 0 { return row.minute == nil ? nil : String(localized: "widget.day.now", defaultValue: "Now") }
            if wait <= YourDayNow.near { return String(localized: "widget.day.in", defaultValue: "In \(Self.wait(wait))") }
            return row.minute.map { String(localized: "widget.day.at", defaultValue: "At \(Self.clock($0))") }
        case .bed, .rest: return nil
        case .plan(let plan):
            guard let week = plan.week else { return String(localized: "widget.day.plan", defaultValue: "My plan") }
            return String(localized: "widget.day.planWeek", defaultValue: "My plan · week \(week)")
        case .night: return entry.day.map { String(localized: "widget.day.tomorrow", defaultValue: "Your day starts at \(Self.clock($0.wake))") }
        }
    }

    /// For the lock screen: never the name of the plan, anyone can read it there.
    private func headLine(_ now: YourDayNow) -> String {
        if case .plan = now.head { return now.rows.first.map { thenLine($0) } ?? String(localized: "food.life.day", defaultValue: "Your day") }
        guard case .row(let row, _, _) = now.head, let minute = row.minute else { return title(now) }
        return row.name + " · " + Self.clock(minute)
    }

    private func thenLine(_ row: YourDayNow.Row) -> String {
        guard let minute = row.minute else { return String(localized: "widget.day.then", defaultValue: "Then: \(row.name)") }
        return String(localized: "widget.day.thenAt", defaultValue: "Then: \(row.name), \(Self.clock(minute))")
    }

    private func unit(_ now: YourDayNow) -> String {
        now.part == .night ? String(localized: "widget.day.unit.sleep", defaultValue: "h to sleep") : String(localized: "widget.day.unit.left", defaultValue: "h left")
    }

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

    // MARK: Ground

    private func ground(_ part: YourDayNow.Part) -> some View {
        let colors: [UInt32] = switch part {
        case .morning: [0x1C4B5C, 0x2F6E63, 0x9A7A42]
        case .day: [0x0E3337, 0x1F5A3C, 0x4C8351]
        case .afternoon: [0x5A2A12, 0xA24E16, 0xC9772E]
        case .evening, .night: [0x141A38, 0x2B2F66, 0x5C4690]
        }
        return LinearGradient(colors: colors.map { Color.dayWidget($0) }, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}
