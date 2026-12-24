import Foundation
import Observation
import Testing
@testable import FunctionAlps

/// A page that is already on screen hears of a write, whoever made it.
@MainActor
@Suite("The day moves at once")
struct DayUpdatesTests {
    private final class Heard: @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0
        var times: Int { lock.withLock { count } }
        func again() { lock.withLock { count += 1 } }
    }

    /// Up to a second for what is told on the main actor.
    private func until(_ done: () -> Bool) async {
        for _ in 0..<100 where !done() { try? await Task.sleep(for: .milliseconds(10)) }
    }

    @Test("Whoever read the number is told that it moved, also from another thread")
    func observed() async {
        let freshness = DataFreshness()
        let heard = Heard()
        withObservationTracking { _ = freshness.homeVersion } onChange: { heard.again() }
        await Task.detached { freshness.homeChanged() }.value
        #expect(freshness.homeVersion == 1)
        await until { heard.times > 0 }
        #expect(heard.times == 1)
    }

    @Test("A meal says so when it is created and again when it has been read")
    func captured() async throws {
        let backend = RecordingBackend()
        let freshness = DataFreshness()
        let service = MealService(backend: backend, retryDelayNanoseconds: 0, freshness: freshness)
        let created = Heard()
        _ = try await service.capture(MealCaptureInput(description: "Two eggs", source: .text), patientId: "p", userId: "u") { _ in
            // The row stands there, without its numbers.
            if freshness.homeVersion == 1 { created.again() }
        }
        #expect(created.times == 1 && freshness.homeVersion == 2)
    }

    @Test("A meal somebody watched to its end is news; one that was done before is not")
    func watched() async {
        func watch(_ first: MealLog.AnalysisStatus) async -> Int {
            let backend = RecordingBackend()
            backend.storedMeal = MealLog(id: "m1", loggedAt: Date(), name: "Bowl", analysisStatus: first)
            let freshness = DataFreshness()
            let watcher = MealWatcher(meals: MealService(backend: backend, freshness: freshness), grace: .milliseconds(10), poll: .milliseconds(10))
            watcher.start(id: "m1") { _ in }
            try? await Task.sleep(for: .milliseconds(60))
            backend.storedMeal = MealLog(id: "m1", loggedAt: Date(), name: "Bowl", analysisStatus: .complete)
            await until { watcher.isStopped }
            return freshness.homeVersion
        }
        #expect(await watch(.identifying) == 1)
        #expect(await watch(.complete) == 0)
    }
}
