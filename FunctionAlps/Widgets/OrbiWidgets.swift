import AppIntents
import SwiftUI
import WidgetKit

@main
struct FunctionAlpsWidgets: WidgetBundle {
    var body: some Widget {
        YourDayWidget()
        OrbiWidget()
        OrbiPillsWidget()
        if #available(iOSApplicationExtension 18.0, *) { OrbiControl() }
    }
}

struct OrbiEntry: TimelineEntry {
    let date: Date
    let face: OrbiFace

    /// In a Smart Stack, Orbi comes up when the moment asks for him.
    var relevance: TimelineEntryRelevance? {
        switch face.scene {
        case .workout: TimelineEntryRelevance(score: 90)
        case .pills: TimelineEntryRelevance(score: 80)
        case .wake: TimelineEntryRelevance(score: 60)
        case .evening: TimelineEntryRelevance(score: 50)
        case .day, .done: TimelineEntryRelevance(score: 10)
        }
    }
}

struct OrbiProvider: TimelineProvider {
    func placeholder(in context: Context) -> OrbiEntry { OrbiEntry(date: .now, face: OrbiFace.make(nil, at: .now)) }

    func getSnapshot(in context: Context, completion: @escaping (OrbiEntry) -> Void) {
        completion(OrbiEntry(date: .now, face: OrbiFace.make(OrbiShelf.shared.load(), at: .now)))
    }

    /// Two days of moments at once: the phone turns from one to the next by itself, and the app rewrites them when something changes.
    func getTimeline(in context: Context, completion: @escaping (Timeline<OrbiEntry>) -> Void) {
        let entries = OrbiFace.timeline(OrbiShelf.shared.load(), from: .now).map { OrbiEntry(date: $0.date, face: $0.face) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

/// Orbi on the Home Screen and the Lock Screen.
struct OrbiWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "orbi", provider: OrbiProvider()) { OrbiWidgetView(face: $0.face) }
            .configurationDisplayName(Text(verbatim: "Orbi"))
            .description(Text("orbi.widget.about"))
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryInline, .accessoryRectangular, .accessoryCircular])
            .contentMarginsDisabled()
    }
}

struct OrbiWidgetView: View {
    let face: OrbiFace
    @Environment(\.widgetFamily) private var family

    var body: some View {
        content.containerBackground(for: .widget) { OrbiSky(scene: face.scene, light: OrbiSky.light(family == .systemMedium, face)) }
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .systemMedium: OrbiMediumView(face: face)
        case .systemLarge, .systemExtraLarge: OrbiLargeView(face: face)
        case .accessoryInline: OrbiInlineView(face: face)
        case .accessoryRectangular: OrbiRectangularView(face: face)
        case .accessoryCircular: OrbiCircularView(face: face)
        default: OrbiSmallView(face: face)
        }
    }
}

/// The day's supplements as a number, for the Lock Screen.
struct OrbiPillsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "orbi.pills", provider: OrbiProvider()) { entry in
            OrbiPillsView(face: entry.face).containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName(Text("careplan.supplements"))
        .description(Text("orbi.pills.about"))
        .supportedFamilies([.accessoryCircular])
        .contentMarginsDisabled()
    }
}

/// Control Center, the Lock Screen's corner buttons, the Action button.
@available(iOSApplicationExtension 18.0, *)
struct OrbiControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "orbi.talk") {
            ControlWidgetButton(action: OrbiTalkIntent()) { Label("life.talk.talk", systemImage: "waveform") }
        }
        .displayName("life.talk.talk")
    }
}
