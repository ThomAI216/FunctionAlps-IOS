import Foundation
import Observation
import UIKit

/// Drives one run of a session: owns the interval engine, ticks it from the clock, and turns its changes into haptics.
/// The engine is pure; this is the only place with a timer. The remaining time is always computed from timestamps
/// (`engine.remaining(at:)`), so a locked or backgrounded phone is right again the moment the app comes forward
/// (`catchUp()`), whatever the ticker did meanwhile.
@MainActor
@Observable
final class SessionPlayerModel {
    let session: TrainingSession
    private(set) var engine: IntervalEngine
    /// Whole seconds left in the current timed step; nil on a reps step or when not running a step.
    private(set) var remaining: Int?

    private let clock: @Sendable () -> Date
    @ObservationIgnored private var ticker: Task<Void, Never>?
    /// The (step, second) a countdown tick was last felt for, so each of the last three seconds ticks once.
    @ObservationIgnored private var lastCountdownTick: (index: Int, second: Int)?

    init(session: TrainingSession, clock: @escaping @Sendable () -> Date = { Date() }) {
        self.session = session
        self.clock = clock
        self.engine = IntervalEngine(blocks: TrainingLogic.intervalBlocks(session))
    }

    // MARK: Reading

    var step: IntervalStep? { engine.current }
    var block: TrainingBlock? { step.flatMap { session.blocks.indices.contains($0.blockIndex) ? session.blocks[$0.blockIndex] : nil } }
    var nextWorkBlock: TrainingBlock? {
        engine.nextWork.flatMap { session.blocks.indices.contains($0.blockIndex) ? session.blocks[$0.blockIndex] : nil }
    }
    var isRunning: Bool { engine.status == .running }
    var isPaused: Bool { engine.status == .paused }
    var hasStarted: Bool { engine.status != .notStarted }

    /// The run, as `member_log_training_run` takes it (rpe, enjoyment and the note are added by the finish sheet).
    func runWrite(rpe: Int?, enjoyment: Int?, comment: String) -> TrainingRunWrite? {
        guard let startedAt = engine.startedAt else { return nil }
        return TrainingRunWrite(
            sessionId: session.id, startedAt: startedAt, completedAt: engine.reachedEnd ? engine.finishedAt : nil,
            blocksDone: engine.blocksDone, rpe: rpe, enjoyment: enjoyment, comment: comment)
    }

    /// How long the run took, in seconds (to the end, or to now while it is still going).
    func durationSeconds() -> Int {
        guard let start = engine.startedAt else { return 0 }
        return max(0, Int((engine.finishedAt ?? clock()).timeIntervalSince(start)))
    }

    // MARK: Driving

    func start() {
        mutate { $0.start(at: $1) }
        startTicker()
    }

    func pause() { mutate { $0.pause(at: $1) } }
    func resume() { mutate { $0.resume(at: $1) } }
    func togglePause() { isRunning ? pause() : resume() }
    func skip() { mutate { $0.skip(at: $1) } }
    /// "Done" on the current set.
    func complete() { mutate { $0.complete(at: $1) } }
    func end() {
        mutate { $0.end(at: $1) }
        stopTicker()
    }

    /// The app came forward (or the ticker woke): bring the engine up to the clock.
    func catchUp() { mutate { _, _ in } }

    func stop() { stopTicker() }

    // MARK: Private

    /// One change to the engine, then the clock catch-up, the haptics for what changed, and the refreshed countdown.
    private func mutate(_ change: (inout IntervalEngine, Date) -> Void) {
        let now = clock()
        let before = (index: engine.index, status: engine.status)
        change(&engine, now)
        engine.tick(at: now)
        remaining = engine.status == .running || engine.status == .paused ? engine.remainingWholeSeconds(at: now) : nil
        feel(from: before, now: now)
        if engine.status == .finished { stopTicker() }
    }

    private func feel(from before: (index: Int, status: IntervalEngine.Status), now: Date) {
        if engine.status == .finished, before.status != .finished {
            Haptics.notify(.success)
            return
        }
        if engine.index != before.index, let step = engine.current {
            Haptics.impact(step.kind == .work ? .heavy : .light)
            lastCountdownTick = nil
            return
        }
        // The last three seconds of a timed step tick once each.
        if engine.status == .running, let step = engine.current, step.isTimed, let left = remaining, (1...3).contains(left),
           lastCountdownTick?.index != engine.index || lastCountdownTick?.second != left {
            lastCountdownTick = (engine.index, left)
            Haptics.impact(.soft)
        }
    }

    private func startTicker() {
        ticker?.cancel()
        ticker = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(200))
                self?.catchUp()
            }
        }
    }

    private func stopTicker() {
        ticker?.cancel()
        ticker = nil
    }
}

/// The few haptics the player uses (UIKit generators; the main actor owns them).
@MainActor
enum Haptics {
    static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }

    static func notify(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        UINotificationFeedbackGenerator().notificationOccurred(type)
    }
}
