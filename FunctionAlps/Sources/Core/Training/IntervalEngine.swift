import Foundation

// The session player's clock, as a pure state machine. Blocks × sets become a flat list of steps (work, rest, work,
// rest…); the engine walks it. It has no timer and no clock of its own: every call is told the time (`at:`), and the
// remaining seconds are computed from timestamps, so a phone that was locked or backgrounded for a minute catches up
// exactly, without a ticking loop having to survive. The view model calls `tick(at:)` a few times a second while the
// screen is up and again when the app comes forward.
//
// A timed block counts down by itself. A reps block waits for "Done". Rest is always timed. The last set of the last
// block has no rest after it.

/// What a block asks of the member, stripped to what the clock needs.
struct IntervalBlock: Sendable, Equatable {
    enum Work: Sendable, Equatable {
        /// Work for this many seconds, then move on by itself.
        case time(seconds: Int)
        /// Do this many reps, then tap Done.
        case reps(Int)
    }

    let work: Work
    let sets: Int
    let restSeconds: Int

    init(work: Work, sets: Int, restSeconds: Int) {
        self.work = work
        self.sets = max(1, sets)
        self.restSeconds = max(0, restSeconds)
    }
}

/// One stretch of the session: a set of work, or a rest.
struct IntervalStep: Sendable, Equatable {
    enum Kind: Sendable, Equatable { case work, rest }

    let kind: Kind
    /// The block this step belongs to (a rest belongs to the block it follows).
    let blockIndex: Int
    /// The set, 0-based. A rest carries the set it follows.
    let setIndex: Int
    let setCount: Int
    /// Seconds the step lasts; nil = a reps step, which waits for Done.
    let seconds: Int?
    /// Reps asked, for a reps step.
    let reps: Int?

    var isTimed: Bool { seconds != nil }
}

struct IntervalEngine: Sendable, Equatable {
    enum Status: Sendable, Equatable { case notStarted, running, paused, finished }

    let blocks: [IntervalBlock]
    let steps: [IntervalStep]

    private(set) var status: Status = .notStarted
    /// The step on screen; `steps.count` once finished.
    private(set) var index = 0
    private(set) var startedAt: Date?
    private(set) var finishedAt: Date?
    /// Seconds of the current step already spent before the current running stretch (pauses bank them).
    private var banked: TimeInterval = 0
    /// When the current running stretch began; nil while not running.
    private var stretchStart: Date?
    /// Work steps the member did (Done, or the timer ran out): skipping a work step does not count.
    private var completedWork: Set<Int> = []

    init(blocks: [IntervalBlock]) {
        self.blocks = blocks
        self.steps = Self.buildSteps(for: blocks)
        if steps.isEmpty { status = .finished }
    }

    // MARK: Building the steps

    /// Blocks × sets as work and rest steps. A timed work step lasts at least a second; a rest of 0 is not a step.
    static func buildSteps(for blocks: [IntervalBlock]) -> [IntervalStep] {
        var out: [IntervalStep] = []
        for (b, block) in blocks.enumerated() {
            for s in 0..<block.sets {
                switch block.work {
                case .time(let seconds):
                    out.append(IntervalStep(kind: .work, blockIndex: b, setIndex: s, setCount: block.sets, seconds: max(1, seconds), reps: nil))
                case .reps(let reps):
                    out.append(IntervalStep(kind: .work, blockIndex: b, setIndex: s, setCount: block.sets, seconds: nil, reps: max(1, reps)))
                }
                let isLast = b == blocks.count - 1 && s == block.sets - 1
                if block.restSeconds > 0, !isLast {
                    out.append(IntervalStep(kind: .rest, blockIndex: b, setIndex: s, setCount: block.sets, seconds: block.restSeconds, reps: nil))
                }
            }
        }
        return out
    }

    // MARK: Reading

    var current: IntervalStep? { steps.indices.contains(index) ? steps[index] : nil }

    /// The step after the current one (what "Next up" shows); nil on the last.
    var next: IntervalStep? { steps.indices.contains(index + 1) ? steps[index + 1] : nil }

    /// The next WORK step after the current position (what "Next up" names even while resting).
    var nextWork: IntervalStep? {
        guard index + 1 < steps.count else { return nil }
        return steps[(index + 1)...].first { $0.kind == .work }
    }

    var isFinished: Bool { status == .finished }

    /// Seconds spent in the current step at `now`.
    func elapsed(at now: Date) -> TimeInterval {
        banked + (stretchStart.map { max(0, now.timeIntervalSince($0)) } ?? 0)
    }

    /// Seconds left in the current step; nil for a reps step (or when finished).
    func remaining(at now: Date) -> TimeInterval? {
        guard let step = current, let seconds = step.seconds else { return nil }
        return max(0, Double(seconds) - elapsed(at: now))
    }

    /// The whole-second figure a countdown shows: 30 down to 1, never 0 while the step is still running.
    func remainingWholeSeconds(at now: Date) -> Int? {
        remaining(at: now).map { Int($0.rounded(.up)) }
    }

    /// 0…1 across the whole session by step count (a reps step counts as one).
    var progress: Double {
        steps.isEmpty ? 1 : Double(min(index, steps.count)) / Double(steps.count)
    }

    /// Blocks whose every set was done.
    var blocksDone: Int {
        blocks.indices.filter { b in
            let work = steps.indices.filter { steps[$0].kind == .work && steps[$0].blockIndex == b }
            return !work.isEmpty && work.allSatisfy { completedWork.contains($0) }
        }.count
    }

    /// The session ran through to its end (a skipped set still ends it; `blocksDone` tells how much was done).
    var reachedEnd: Bool { status == .finished && index >= steps.count }

    /// Total seconds the timed steps add up to (reps steps are the member's own pace).
    var plannedTimedSeconds: Int { steps.compactMap(\.seconds).reduce(0, +) }

    /// Duration estimate in seconds: timed steps as written, a reps set at 3 s per rep (the practice's convention); the
    /// rest after the session's last set is never a step, so it is not counted.
    var estimatedSeconds: Int {
        steps.reduce(0) { $0 + ($1.seconds ?? (($1.reps ?? 0) * 3)) }
    }

    // MARK: Driving

    mutating func start(at now: Date) {
        guard status == .notStarted else { return }
        status = .running
        startedAt = now
        banked = 0
        stretchStart = now
    }

    mutating func pause(at now: Date) {
        guard status == .running else { return }
        advanceThroughExpired(at: now)
        guard status == .running else { return }
        banked = elapsed(at: now)
        stretchStart = nil
        status = .paused
    }

    mutating func resume(at now: Date) {
        guard status == .paused else { return }
        stretchStart = now
        status = .running
    }

    /// Moves on past every timed step whose time has run out by `now` (a locked phone catches up through several).
    /// Returns true when the step on screen changed or the session ended.
    @discardableResult
    mutating func tick(at now: Date) -> Bool {
        guard status == .running else { return false }
        return advanceThroughExpired(at: now)
    }

    /// "Done" on a reps set — or a timed set finished early. Counts as done; moves to the next step.
    mutating func complete(at now: Date) {
        guard status == .running || status == .paused, let step = current else { return }
        if step.kind == .work { completedWork.insert(index) }
        advance(at: now)
    }

    /// Skip the current step (a set, or a rest). A skipped set does not count as done.
    mutating func skip(at now: Date) {
        guard status == .running || status == .paused, current != nil else { return }
        advance(at: now)
    }

    /// End the session now (the member stops early): what was done stays done.
    mutating func end(at now: Date) {
        guard status != .finished, status != .notStarted else { return }
        banked = 0
        stretchStart = nil
        status = .finished
        finishedAt = now
    }

    // MARK: Private

    /// Steps forward over timed steps that have run out, each ending exactly when its time was up (no drift).
    @discardableResult
    private mutating func advanceThroughExpired(at now: Date) -> Bool {
        var changed = false
        while status == .running, let step = current, let seconds = step.seconds, let start = stretchStart {
            let left = Double(seconds) - banked
            let boundary = start.addingTimeInterval(left)
            guard now >= boundary else { break }
            if step.kind == .work { completedWork.insert(index) }
            advance(at: boundary)
            changed = true
        }
        return changed
    }

    /// Leaves the current step at `moment`; the next one starts at `moment` when running, or waits when paused.
    private mutating func advance(at moment: Date) {
        index += 1
        banked = 0
        if index >= steps.count {
            status = .finished
            stretchStart = nil
            finishedAt = moment
        } else {
            stretchStart = status == .running ? moment : nil
        }
    }
}

/// A timestamp-based countdown, for a timer that must stay right when the app is backgrounded: it stores when it ends,
/// never how many ticks it has seen. Shared by the breathing pacer and the session player's formatting.
struct Countdown: Sendable, Equatable {
    let endsAt: Date

    init(from start: Date, seconds: Int) {
        endsAt = start.addingTimeInterval(Double(max(0, seconds)))
    }

    /// Whole seconds left at `now`, rounded up, never below 0.
    func remaining(at now: Date) -> Int {
        max(0, Int(endsAt.timeIntervalSince(now).rounded(.up)))
    }

    func isDone(at now: Date) -> Bool { now >= endsAt }

    /// `m:ss` — 90 → "1:30", 5 → "0:05".
    static func clock(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
