import Foundation

/// An exercise the camera can count, with its prescription. The catalog grows one detector at a time
/// (chest opener → squat to overhead → pogo jumps → calf raises, docs/MOTION_TRACKING.md §51).
struct MotionExercise: Hashable, Sendable {
    enum Kind: String, Hashable, Sendable {
        case chestOpener = "chest_opener"
        case squat
        case sitToStand = "sit_to_stand"
    }

    let kind: Kind
    let prescribedReps: Int

    static func chestOpener(reps: Int = 10) -> MotionExercise {
        MotionExercise(kind: .chestOpener, prescribedReps: reps)
    }

    static func squat(reps: Int = 5) -> MotionExercise { MotionExercise(kind: .squat, prescribedReps: reps) }
    static func sitToStand(reps: Int = 5) -> MotionExercise { MotionExercise(kind: .sitToStand, prescribedReps: reps) }

    static let all: [MotionExercise] = [.squat(), .sitToStand(), .chestOpener()]

    init(kind: Kind) {
        switch kind {
        case .chestOpener: self = .chestOpener()
        case .squat: self = .squat()
        case .sitToStand: self = .sitToStand()
        }
    }

    init(kind: Kind, prescribedReps: Int) {
        self.kind = kind
        self.prescribedReps = prescribedReps
    }

    /// The names of a rep's three parts, in the order they happen.
    var phases: (out: String, hold: String, back: String) {
        let down = String(localized: "motion.phase.down", defaultValue: "Down"), up = String(localized: "motion.phase.up", defaultValue: "Up")
        return switch kind {
        case .sitToStand: (up, String(localized: "motion.phase.standing", defaultValue: "Standing"), down)
        case .squat, .chestOpener: (down, String(localized: "motion.phase.bottom", defaultValue: "At the bottom"), up)
        }
    }

    var title: String {
        switch kind {
        case .squat: String(localized: "motion.exercise.squat", defaultValue: "Squat")
        case .sitToStand: String(localized: "motion.exercise.sitToStand", defaultValue: "Sit-to-stand")
        case .chestOpener: String(localized: "motion.exercise.chestOpener", defaultValue: "Chest opener")
        }
    }

    /// One line on how to move, shown before and during counting.
    var how: String {
        switch kind {
        case .squat: String(localized: "motion.exercise.squat.how", defaultValue: "Side to the phone. Start standing, go down, come back up.")
        case .sitToStand: String(localized: "motion.exercise.sitToStand.how", defaultValue: "Side to the phone. Start seated on a chair, stand up, sit back down.")
        case .chestOpener: String(localized: "motion.exercise.chestOpener.how", defaultValue: "Open your arms wide, then bring them back in front of you.")
        }
    }

    func makeDetector() -> any MovementDetector {
        switch kind {
        case .chestOpener: ChestOpenerDetector()
        case .squat: KneeBendDetector(.squat)
        case .sitToStand: KneeBendDetector(.sitToStand)
        }
    }

    func makeSession(trackingMode: String) -> MotionSession {
        MotionSession(detector: makeDetector(), config: .init(prescribedReps: prescribedReps, trackingMode: trackingMode))
    }
}
