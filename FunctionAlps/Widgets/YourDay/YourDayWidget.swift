import SwiftUI
import WidgetKit

/// "Your day" on the phone's first screen: what is left of it, what this moment is for, and the actions still to come.
struct YourDayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: YourDayKind.circle, provider: YourDayProvider()) { entry in
            YourDayWidgetView(entry: entry)
        }
        .configurationDisplayName(String(localized: "food.life.day", defaultValue: "Your day"))
        .description(String(localized: "widget.day.about", defaultValue: "What is left of your day, and what comes next."))
        .supportedFamilies([.systemLarge, .systemMedium, .systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

/// The same day as an arc, from waking to bed. A widget of its own, so that a member can have either, or both.
struct YourDayArcWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: YourDayKind.arc, provider: YourDayProvider()) { entry in
            YourDayWidgetView(entry: entry, arc: true)
        }
        .configurationDisplayName(String(localized: "widget.day.arc", defaultValue: "The arc of your day"))
        .description(String(localized: "widget.day.about", defaultValue: "What is left of your day, and what comes next."))
        .supportedFamilies([.systemLarge, .systemMedium])
        .contentMarginsDisabled()
    }
}

struct YourDayEntry: TimelineEntry {
    let date: Date
    let minute: Int
    /// Nil until the app has been opened once with an account.
    let day: YourDaySnapshot?
    /// Opens Orbi, listening.
    let talk: URL
}

struct YourDayProvider: TimelineProvider {
    func placeholder(in context: Context) -> YourDayEntry { YourDayEntry(date: Date(), minute: 940, day: .example, talk: Self.talk(Date())) }

    func getSnapshot(in context: Context, completion: @escaping (YourDayEntry) -> Void) {
        let now = Date()
        completion(YourDayEntry(date: now, minute: Self.minute(now), day: context.isPreview ? .example : Self.stored()?.on(Self.key(now)), talk: Self.talk(now)))
    }

    /// Three hours, a quarter of an hour at a time: each picture holds many dots, and a widget has little memory. The app asks for a fresh one
    /// after every change.
    func getTimeline(in context: Context, completion: @escaping (Timeline<YourDayEntry>) -> Void) {
        let now = Date()
        let start = Calendar.current.startOfDay(for: now)
        let stored = Self.stored(), talk = Self.talk(now)
        let entries: [YourDayEntry] = YourDayNow.minutes(from: Self.minute(now), count: 13, step: 15).enumerated().compactMap { index, minute in
            guard let date = index == 0 ? now : Calendar.current.date(byAdding: .minute, value: minute, to: start) else { return nil }
            return YourDayEntry(date: date, minute: Self.minute(date), day: stored?.on(Self.key(date)), talk: talk)
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private static func talk(_ date: Date) -> URL { OrbiFace.make(OrbiShelf.shared.load(), at: date).talk }

    /// The day as the app left it, with the ticks it has not written yet.
    private static func stored() -> YourDaySnapshot? {
        guard let day = YourDayStore.read() else { return nil }
        return day.ticked(OrbiShelf.shared.load()?.ticks ?? [])
    }

    static func minute(_ date: Date) -> Int {
        let clock = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (clock.hour ?? 0) * 60 + (clock.minute ?? 0)
    }

    static func key(_ date: Date) -> String {
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}

extension YourDaySnapshot {
    /// The gallery's picture.
    static var example: YourDaySnapshot {
        YourDaySnapshot(date: YourDayProvider.key(Date()), wake: 420, bed: 1365, stops: [
            Stop(kind: .meal, name: String(localized: "widget.day.breakfast", defaultValue: "Breakfast"), minute: 450, length: 30),
            Stop(kind: .meal, name: String(localized: "widget.day.lunch", defaultValue: "Lunch"), minute: 750, length: 30),
            Stop(kind: .meal, name: String(localized: "widget.day.snack", defaultValue: "Snack"), minute: 960, length: 15),
            Stop(kind: .move, name: String(localized: "widget.day.walk", defaultValue: "Walk"), minute: 1060, length: 30, art: .walk),
            Stop(kind: .meal, name: String(localized: "widget.day.dinner", defaultValue: "Dinner"), minute: 1170, length: 30),
        ], actions: [])
    }
}
