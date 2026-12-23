import AppIntents
import Foundation

/// The app's side of a touch on a widget. Nil in the widget's own process: only the app talks to the server or opens a page.
@MainActor
enum OrbiRelay {
    /// Writes the waiting ticks to the member's day.
    static var send: (@MainActor () async -> Void)?
    /// Opens Orbi, listening.
    static var talk: (@MainActor () -> Void)?
}

/// A line ticked on a widget. `LiveActivityIntent` is Apple's way to have it run in the app rather than in the widget: that is where the
/// session is. Without a connection the tick waits on the shelf and goes out the next time the app is opened.
struct OrbiTickIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = LocalizedStringResource("orbi.intent.tick", defaultValue: "Tick a line of my day")
    static let isDiscoverable = false

    @Parameter(title: "Line") var row: String
    @Parameter(title: "Done") var done: Bool
    @Parameter(title: "Day") var day: String

    init() {}

    init(row: String, done: Bool, day: String) {
        self.row = row
        self.done = done
        self.day = day
    }

    func perform() async throws -> some IntentResult {
        if var state = OrbiShelf.shared.load() {
            state.tick(row, done: done, day: day)
            OrbiShelf.shared.save(state)
            await Self.send()
        }
        OrbiShelf.refreshWidgets()
        return .result()
    }

    @MainActor
    private static func send() async { await OrbiRelay.send?() }
}

/// "Talk to Orbi" in Control Center, on the Lock Screen or on the Action button: opens the app, which listens in plain sight.
struct OrbiTalkIntent: AppIntent {
    static let title: LocalizedStringResource = LocalizedStringResource("life.talk.talk", defaultValue: "Talk to Orbi")
    static let openAppWhenRun = true
    static let isDiscoverable = false

    @MainActor
    func perform() async throws -> some IntentResult {
        OrbiRelay.talk?()
        return .result()
    }
}
