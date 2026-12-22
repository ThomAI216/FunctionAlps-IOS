import Foundation
import Testing
@testable import FunctionAlps

@Suite("Side-on angles")
struct SideAnglesTests {
    @Test(arguments: [0.0, 30, 60, 90, 120]) func readsTheAnglesTheBodyWasBuiltFrom(bend: Double) throws {
        let a = try #require(SideAngles(SideFixtures.pose(kneeBend: bend, trunkLean: 25, at: 0), flank: .left, minimumConfidence: 0.3))
        #expect(abs(a.kneeBend - bend) < 0.01)
        #expect(abs(a.trunkLean - 25) < 0.01)
        // Trunk leaning forward over a thigh leaning back: the hip folds by both.
        #expect(abs(a.hipBend - (25 + bend * 0.6)) < 0.01)
    }

    @Test func aHiddenJointGivesNoAngle() {
        let faint = SideFixtures.pose(kneeBend: 40, trunkLean: 10, at: 0, confidence: 0.2)
        #expect(SideAngles(faint, flank: .left, minimumConfidence: 0.3) == nil)
    }

    @Test func followsTheSideNearerTheCamera() {
        #expect(BodyFlank.nearest(in: [SideFixtures.pose(kneeBend: 0, trunkLean: 0, at: 0)]) == .left)
    }
}

@Suite("Side-on positioning")
struct SidePositioningTests {
    private let evaluator = PoseQualityEvaluator()
    private func hint(_ pose: NormalizedPose) -> PositioningHint { evaluator.evaluate(pose, region: .sideBody) }

    @Test func standingOrSeatedSideOnIsGood() {
        #expect(hint(SideFixtures.pose(kneeBend: 5, trunkLean: 3, at: 0)) == .good)
        #expect(hint(SideFixtures.pose(kneeBend: 95, trunkLean: 5, at: 0)) == .good)
    }

    @Test func facingThePhoneAsksToTurn() {
        #expect(hint(SideFixtures.pose(kneeBend: 5, trunkLean: 3, at: 0, shoulders: 0.16)) == .turnSideways)
    }

    @Test func tooSmallAsksToComeCloser() {
        #expect(hint(SideFixtures.pose(kneeBend: 5, trunkLean: 3, at: 0, scale: 0.4)) == .moveCloser)
    }

    @Test func missingFeetAskForTheFullBody() {
        let whole = SideFixtures.pose(kneeBend: 5, trunkLean: 3, at: 0)
        let cut = NormalizedPose(timestamp: 0, points: whole.points.filter { $0.key != .leftAnkle && $0.key != .rightAnkle }, imageAspect: whole.imageAspect)
        #expect(hint(cut) == .showFullBody)
    }
}

@Suite("Squat and sit-to-stand")
struct KneeBendSessionTests {
    private typealias F = SideFixtures

    @Test(arguments: [KneeBendDetector.Movement.squat, .sitToStand]) func countsEveryRepAndMeasuresIt(movement: KneeBendDetector.Movement) throws {
        let session = F.run(movement, reps: 5)
        #expect(session.state == .completed(reps: 5))
        let track = try #require(session.track())
        #expect(track.reps.map(\.id) == [1, 2, 3, 4, 5])
        #expect(track.flank == .left)
        #expect(track.exerciseId == movement.rawValue)
        #expect(track.poses.first?.timestamp == 0)
    }

    /// The three times of a rep, against the tempo it was made with, on joints that shake as much as the camera's do.
    @Test(arguments: [
        F.Tempo(out: 2, hold: 0.5, back: 1, rest: 1), F.Tempo(out: 3, hold: 1, back: 1, rest: 1),
        F.Tempo(out: 1, hold: 0, back: 1, rest: 1), F.Tempo(out: 4, hold: 2, back: 2, rest: 1),
    ], [false, true]) func timesEachPhase(tempo: SideFixtures.Tempo, steady: Bool) throws {
        for movement in [KneeBendDetector.Movement.squat, .sitToStand] {
            let track = try #require(F.run(movement, reps: 4, tempo: tempo, jitter: 0.003, steady: steady).track())
            #expect(track.reps.count == 4)
            let phases: [(name: String, KeyPath<RepMeasure, Double>, truth: Double)] = [
                ("out", \.outSeconds, tempo.out), ("hold", \.holdSeconds, tempo.hold), ("back", \.backSeconds, tempo.back),
            ]
            for (name, read, truth) in phases {
                let values = track.reps.map { $0[keyPath: read] }
                for value in values { #expect(abs(value - truth) < 0.35 + 0.08 * truth, "\(movement) \(name) \(value) for \(truth)") }
                // The set's average is what a coach reads: closer than any single rep.
                let mean = values.reduce(0, +) / Double(values.count)
                #expect(abs(mean - truth) < 0.2 + 0.05 * truth, "\(movement) mean \(name) \(mean) for \(truth)")
            }
        }
    }

    @Test(arguments: [70.0, 95, 120]) func measuresTheDepth(bend: Double) throws {
        let track = try #require(F.run(.squat, reps: 3, bend: bend, jitter: 0.003).track())
        for rep in track.reps {
            #expect(abs(rep.maxKneeBend - bend) < 5, "\(rep.maxKneeBend) for \(bend)")
            #expect(abs(rep.maxTrunkLean - 40) < 5)
        }
    }

    @Test func aDipIsNotASquat() {
        #expect(F.run(.squat, reps: 3, bend: 45).reps == 0)
    }

    @Test func shakingJointsAddNoReps() {
        #expect(F.run(.squat, reps: 3, bend: 7, lean: 0, jitter: 0.006).reps == 0)
    }

    @Test func stopsAMomentAfterTheLastRepSoItIsWhole() throws {
        let track = try #require(F.run(.squat, reps: 1, tempo: .init(out: 2, hold: 0.5, back: 2, rest: 1)).track())
        #expect(abs(try #require(track.reps.first).backSeconds - 2) < 0.4)
    }

    @Test func finishingInTheMiddleOfARepKeepsTheWholeOnes() throws {
        var session = F.run(.squat, reps: 3)
        #expect(session.isFinished)
        var open = MotionSession(detector: KneeBendDetector(.squat), config: .init(prescribedReps: 10))
        var time = 0.0
        func feed(_ bend: Double) { open.process(PoseFrame(timestamp: time, pose: F.pose(kneeBend: bend, trunkLean: 5, at: time))); time += 1 / F.fps }
        for _ in 0..<140 { feed(5) }
        for i in 0..<75 { feed(5 + 90 * F.share(Double(i) / F.fps, .init(out: 1, hold: 0, back: 1, rest: 0.5))) }
        for i in 0..<20 { feed(5 + 90 * F.share(Double(i) / F.fps, .init(out: 1, hold: 0, back: 1, rest: 0.5))) }
        open.finish(at: time)
        #expect(open.track()?.reps.count == 1)
        session.finish(at: 0)
        #expect(session.state == .completed(reps: 3))
    }

    @Test func noTrackBeforeTheEnd() {
        #expect(MotionSession(detector: KneeBendDetector(.squat), config: .init(prescribedReps: 3)).track() == nil)
    }

    @Test func theFileHoldsJointsAndMeasuresOnly() throws {
        let track = try #require(F.run(.squat, reps: 2).track())
        let object = try #require(try JSONSerialization.jsonObject(with: track.json()) as? [String: Any])
        #expect(Set(object.keys) == ["schema", "exercise", "detector", "engine", "image_aspect", "near_side", "joints", "frames", "reps"])
        let back = try JSONDecoder().decode(MotionTrack.File.self, from: track.json())
        #expect(back == track.file)
        #expect(back.joints.count == 19)
        #expect(back.frames.allSatisfy { $0.count == 1 + 19 * 3 })
        // A five-minute set must stay small enough to send.
        let bytesPerFrame = try track.json().count / track.poses.count
        #expect(bytesPerFrame < 700)
    }

    @Test func theReplayFindsThePoseOfAnyMoment() throws {
        let track = try #require(F.run(.squat, reps: 1).track())
        #expect(track.pose(at: -1) == track.poses.first)
        #expect(track.pose(at: 999) == track.poses.last)
        let middle = track.poses[20]
        #expect(track.pose(at: middle.timestamp + 0.001) == middle)
    }
}
