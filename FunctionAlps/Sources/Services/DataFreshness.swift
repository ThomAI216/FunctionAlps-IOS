import Foundation
import Observation

/// A counter the write paths bump and the screens that cache a read compare against: "something Home shows
/// changed since I last loaded". It carries no data — only a number — so it is safe to share across
/// isolation domains. Home reloads on re-appear when it is older than its staleness window OR this moved.
///
/// It is observable since 2026-12-24: a page that is already on screen reads again at once (`.onChange(of: freshness.homeVersion)`). A cover
/// over it, as Orbi is, never makes it appear again, so waiting for `onAppear` left the day standing still.
@Observable
final class DataFreshness: @unchecked Sendable {
    @ObservationIgnored private let lock = NSLock()
    @ObservationIgnored private var count = 0

    /// Bumped after any write that Home's snapshot reflects (a check-in, a meal added, read, edited or removed), from any thread.
    func homeChanged() {
        lock.withLock { count += 1 }
        // The number has moved before anyone is told, and the pages are told on the main actor, where they read it.
        Task { @MainActor in self.withMutation(keyPath: \.homeVersion) {} }
    }

    var homeVersion: Int {
        access(keyPath: \.homeVersion)
        return lock.withLock { count }
    }
}
