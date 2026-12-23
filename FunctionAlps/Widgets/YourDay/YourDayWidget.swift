import SwiftUI
import WidgetKit

/// "Your day" on the phone's first screen: what is left of it, what this moment is for, and the actions still to come.
struct YourDayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "YourDay", provider: YourDayProvider()) { entry in
            YourDayWidgetView(entry: entry)
        }
        .configurationDisplayName(String(localized: "food.life.day", defaultValue: "Your day"))
        .description(String(localized: "widget.day.about", defaultValue: "What is left of your day, and what comes next."))
        .supportedFamilies([.systemLarge, .systemMedium, .systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

struct YourDayEntry: TimelineEntry {
    let date: Date
    let minute: Int
    /// Nil until the app has been opened once with an account.
    let day: YourDaySnapshot?
}

struct YourDayProvider: TimelineProvider {
    func placeholder(in context: Context) -> YourDayEntry { YourDayEntry(date: Date(), minute: 940, day: .example) }

    func getSnapshot(in context: Context, completion: @escaping (YourDayEntry) -> Void) {
        let now = Date()
        completion(YourDayEntry(date: now, minute: Self.minute(now), day: context.isPreview ? .example : Self.stored()?.on(Self.key(now))))
    }

    /// Two hours, five minutes at a time; the app asks for a fresh one after every change.
    func getTimeline(in context: Context, completion: @escaping (Timeline<YourDayEntry>) -> Void) {
        let now = Date()
        let start = Calendar.current.startOfDay(for: now)
        let stored = Self.stored()
        let entries: [YourDayEntry] = YourDayNow.minutes(from: Self.minute(now), count: 25).enumerated().compactMap { index, minute in
            guard let date = index == 0 ? now : Calendar.current.date(byAdding: .minute, value: minute, to: start) else { return nil }
            return YourDayEntry(date: date, minute: Self.minute(date), day: stored?.on(Self.key(date)))
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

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
