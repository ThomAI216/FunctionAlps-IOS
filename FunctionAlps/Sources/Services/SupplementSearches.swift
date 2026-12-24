import Foundation
import Observation
import UIKit

/// The web search for a supplement, kept beyond its page (owner, 2026-12-25: a product was found fourteen seconds after the app was left, and
/// nobody asked for it again). While the waiting page is on screen it asks by itself; once it is gone, the app is left or was closed, this goes
/// on: a few more seconds in the background, and again as soon as the app is back. What was found waits here until it is looked at.
@MainActor
@Observable
final class SupplementSearches {
    /// The search's id and the name that was typed; nothing else is written down, and it goes when the member signs out.
    struct Kept: Codable, Equatable, Sendable {
        let id: String
        let name: String
        let member: String
        let startedAt: Date
    }

    /// The server closes a search after ten minutes; nobody asks for much longer.
    nonisolated static let longest: TimeInterval = 11 * 60
    /// Older than this it is asked for once more and then let go.
    nonisolated static let oldest: TimeInterval = 24 * 3600

    private(set) var kept: Kept?
    private(set) var found: SupplementProduct?

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private let member: @MainActor () -> String?
    @ObservationIgnored private let ask: @MainActor (String) async throws -> SupplementLookup
    @ObservationIgnored private let tell: @MainActor () async -> Void
    /// The waiting page is on screen and asks by itself.
    @ObservationIgnored private(set) var pageAsks = false
    @ObservationIgnored private var work: Task<Void, Never>?

    private static let key = "fa.supplements.search"

    init(defaults: UserDefaults, now: @escaping @Sendable () -> Date, member: @escaping @MainActor () -> String?,
         ask: @escaping @MainActor (String) async throws -> SupplementLookup, tell: @escaping @MainActor () async -> Void) {
        self.defaults = defaults
        self.now = now
        self.member = member
        self.ask = ask
        self.tell = tell
    }

    /// A search has started on the waiting page.
    func begin(id: String, name: String) {
        stop()
        found = nil
        pageAsks = true
        kept = Kept(id: id, name: name, member: member() ?? "", startedAt: now())
        defaults.set(try? JSONEncoder().encode(kept), forKey: Self.key)
    }

    /// Looked at, stopped, added, or the member signed out.
    func forget() {
        stop()
        kept = nil
        found = nil
        defaults.removeObject(forKey: Self.key)
    }

    /// The waiting page came on screen, or left it.
    func page(_ asks: Bool) {
        pageAsks = asks
        if asks { stop() } else { goOn() }
    }

    /// The app is back, or was opened again: a search from before is asked for at once.
    func resume() {
        if kept == nil, let data = defaults.data(forKey: Self.key) { kept = try? JSONDecoder().decode(Kept.self, from: data) }
        // Not known yet who is signed in: nothing is thrown away for that.
        guard let kept, let member = member() else { return }
        guard kept.member == member, now().timeIntervalSince(kept.startedAt) < Self.oldest else { forget(); return }
        goOn()
    }

    private func stop() {
        work?.cancel()
        work = nil
    }

    private func goOn(pause: Duration = .seconds(3)) {
        guard work == nil, !pageAsks, found == nil, let kept else { return }
        work = Task { [weak self] in
            await self?.follow(kept, pause: pause)
            guard !Task.isCancelled else { return }
            self?.work = nil
        }
    }

    /// Asks until there is an answer. A question that never came back is no answer: it is asked again.
    func follow(_ search: Kept, pause: Duration) async {
        // iOS leaves an app some seconds once it is no longer on screen: most searches end in them.
        let time = BackgroundTime(name: "supplement search")
        defer { time.end() }
        while !Task.isCancelled, kept == search, found == nil {
            let answer = try? await ask(search.id)
            guard !Task.isCancelled, kept == search else { return }
            switch answer?.status {
            case .done:
                guard let product = answer?.product else { forget(); return }
                found = product
                await tell()
                return
            case .notFound, .failed:
                forget()
                return
            case .queued, .searching, .reading, nil:
                // After its time only an answer counts; without a connection it waits for the next time the app is opened.
                if now().timeIntervalSince(search.startedAt) > Self.longest {
                    if answer != nil { forget() }
                    return
                }
            }
            try? await Task.sleep(for: pause)
        }
    }
}

/// The seconds iOS gives an app that has just been left; handed back once.
@MainActor
final class BackgroundTime {
    private var id: UIBackgroundTaskIdentifier = .invalid

    init(name: String) {
        id = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in
            MainActor.assumeIsolated { self?.end() }
        }
    }

    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}
