import Foundation
import Testing
@testable import FunctionAlps

@Suite("IntervalEngine — blocks × sets as work and rest, driven by timestamps")
struct IntervalEngineTests {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }

    /// 2 sets of 30 s with 10 s rest, then 1 reps set (10 reps) with 20 s rest after it (which is the last set: no rest step).
    private func engine() -> IntervalEngine {
        IntervalEngine(blocks: [
            IntervalBlock(work: .time(seconds: 30), sets: 2, restSeconds: 10),
            IntervalBlock(work: .reps(10), sets: 1, restSeconds: 20),
        ])
    }

    @Test func buildsWorkAndRestStepsWithNoRestAfterTheLastSet() {
        let steps = engine().steps
        #expect(steps.map(\.kind) == [.work, .rest, .work, .rest, .work])
        #expect(steps.map(\.seconds) == [30, 10, 30, 10, nil])
        #expect(steps.last?.reps == 10)
        #expect(steps.map(\.blockIndex) == [0, 0, 0, 0, 1])
        #expect(steps[2].setIndex == 1 && steps[2].setCount == 2)
    }

    @Test func restAfterTheLastSetOfABlockStaysWhenAnotherBlockFollows() {
        let e = IntervalEngine(blocks: [IntervalBlock(work: .time(seconds: 20), sets: 1, restSeconds: 15),
                                        IntervalBlock(work: .time(seconds: 20), sets: 1, restSeconds: 15)])
        #expect(e.steps.map(\.kind) == [.work, .rest, .work])
    }

    @Test func zeroRestMakesNoRestStep() {
        let e = IntervalEngine(blocks: [IntervalBlock(work: .time(seconds: 20), sets: 3, restSeconds: 0)])
        #expect(e.steps.count == 3 && e.steps.allSatisfy { $0.kind == .work })
    }

    @Test func countsDownFromTheStartAndRoundsUp() {
        var e = engine()
        e.start(at: t0)
        #expect(e.remainingWholeSeconds(at: at(0)) == 30)
        #expect(e.remainingWholeSeconds(at: at(0.4)) == 30)
        #expect(e.remainingWholeSeconds(at: at(12)) == 18)
        #expect(e.remaining(at: at(12)) == 18)
    }

    @Test func movesOnByItselfWhenATimedStepRunsOut() {
        var e = engine()
        e.start(at: t0)
        #expect(e.tick(at: at(29.9)) == false)
        #expect(e.tick(at: at(30)) == true)
        #expect(e.current?.kind == .rest)
        // The rest began exactly at 30 s (no drift from when the tick happened).
        #expect(e.remainingWholeSeconds(at: at(35)) == 5)
    }

    @Test func aLockedPhoneCatchesUpThroughSeveralSteps() {
        var e = engine()
        e.start(at: t0)
        // 30 + 10 + 30 = 70 s: at 75 s we are 5 s into the second rest.
        e.tick(at: at(75))
        #expect(e.index == 3)
        #expect(e.current?.kind == .rest)
        #expect(e.remainingWholeSeconds(at: at(75)) == 5)
    }

    @Test func pauseStopsTheClockAndResumeContinues() {
        var e = engine()
        e.start(at: t0)
        e.pause(at: at(10))
        #expect(e.status == .paused)
        #expect(e.remainingWholeSeconds(at: at(500)) == 20)
        #expect(e.tick(at: at(500)) == false)
        e.resume(at: at(500))
        #expect(e.remainingWholeSeconds(at: at(505)) == 15)
        e.tick(at: at(520))
        #expect(e.current?.kind == .rest)
    }

    @Test func pauseAfterTheStepAlreadyExpiredAdvancesFirst() {
        var e = engine()
        e.start(at: t0)
        e.pause(at: at(35))
        #expect(e.current?.kind == .rest)
        #expect(e.remainingWholeSeconds(at: at(35)) == 5)
    }

    @Test func skipMovesOnAndDoesNotCountTheSet() {
        var e = engine()
        e.start(at: t0)
        e.skip(at: at(5))
        #expect(e.current?.kind == .rest)
        #expect(e.remainingWholeSeconds(at: at(5)) == 10)
        e.skip(at: at(6))
        #expect(e.index == 2)
        e.complete(at: at(7))   // set 2 done
        e.skip(at: at(8))       // rest
        e.complete(at: at(9))   // the reps set
        #expect(e.isFinished)
        #expect(e.blocksDone == 1)   // block 0 had a skipped set, block 1 was done
    }

    @Test func skippingWhilePausedStaysPausedOnTheNextStep() {
        var e = engine()
        e.start(at: t0)
        e.pause(at: at(3))
        e.skip(at: at(4))
        #expect(e.status == .paused && e.index == 1)
        #expect(e.remainingWholeSeconds(at: at(100)) == 10)
    }

    @Test func aRepsStepWaitsForDone() {
        var e = IntervalEngine(blocks: [IntervalBlock(work: .reps(12), sets: 1, restSeconds: 0)])
        e.start(at: t0)
        #expect(e.remaining(at: at(0)) == nil)
        e.tick(at: at(3600))
        #expect(e.status == .running && e.index == 0)
        e.complete(at: at(3601))
        #expect(e.isFinished && e.reachedEnd && e.blocksDone == 1)
        #expect(e.finishedAt == at(3601))
    }

    @Test func completingATimedSetEarlyCountsIt() {
        var e = IntervalEngine(blocks: [IntervalBlock(work: .time(seconds: 30), sets: 1, restSeconds: 0)])
        e.start(at: t0)
        e.complete(at: at(10))
        #expect(e.isFinished && e.blocksDone == 1)
    }

    @Test func runningOutTheLastStepFinishesAtItsExactEnd() {
        var e = IntervalEngine(blocks: [IntervalBlock(work: .time(seconds: 30), sets: 1, restSeconds: 0)])
        e.start(at: t0)
        e.tick(at: at(100))
        #expect(e.isFinished && e.reachedEnd)
        #expect(e.finishedAt == at(30))
        #expect(e.blocksDone == 1)
    }

    @Test func endingEarlyKeepsWhatWasDone() {
        var e = engine()
        e.start(at: t0)
        e.tick(at: at(75))   // set 1 and set 2 ran out: block 0 done, resting
        e.end(at: at(76))
        #expect(e.isFinished && !e.reachedEnd)
        #expect(e.blocksDone == 1)
    }

    @Test func aNotStartedEngineIgnoresEverythingButStart() {
        var e = engine()
        e.tick(at: at(100)); e.skip(at: at(100)); e.pause(at: at(100)); e.complete(at: at(100)); e.end(at: at(100))
        #expect(e.status == .notStarted && e.index == 0)
    }

    @Test func anEmptySessionIsFinishedAtOnce() {
        let e = IntervalEngine(blocks: [])
        #expect(e.isFinished && e.progress == 1)
    }

    @Test func estimatesLengthWithThreeSecondsAPerRepAndNoTrailingRest() {
        // 2 × 30 s + one 10 s rest + 10 s rest after set 2 (block 1 follows) = 80 s timed; 10 reps × 3 s = 30 s.
        #expect(engine().estimatedSeconds == 60 + 10 + 10 + 30)
    }

    @Test func countdownIsTimestampBased() {
        let c = Countdown(from: t0, seconds: 90)
        #expect(c.remaining(at: at(0)) == 90)
        #expect(c.remaining(at: at(60.2)) == 30)
        #expect(c.remaining(at: at(500)) == 0 && c.isDone(at: at(90)))
        #expect(Countdown.clock(90) == "1:30" && Countdown.clock(5) == "0:05")
    }
}
