import Foundation

// TO JOIN (docs/orbi.md of the brain, `acts_version` 4): the names the cards below were written against. The brain's own versions take the place of this file and
// of `OrbiModel+Contract.swift`.

/// `workout_log`: a workout told, with its exercises. What they did not say is absent.
struct OrbiWorkoutLog: Sendable, Equatable {
    struct Set: Sendable, Equatable {
        var reps: Int?
        var weightKg: Double?
        var seconds: Int?
    }

    struct Last: Sendable, Equatable {
        var on: String
        var sets: Int?
        var reps: Int?
        var weightKg: Double?
        var seconds: Int?
        var distanceM: Double?
    }

    struct Exercise: Sendable, Equatable {
        var name: String
        var sets: Int?
        var reps: Int?
        var weightKg: Double?
        var seconds: Int?
        var distanceM: Double?
        var side: String?
        /// When the sets differ.
        var detail: [Set]?
        var last: Last?
    }

    var title: String
    var kind: String
    var date: String
    var at: String?
    var minutes: Int?
    var effort: String?
    var exercises: [Exercise]
    var missing: [String] = []
}

/// `memory`: what he knows, by scope.
enum OrbiKnown {
    enum Scope: String, Sendable, CaseIterable { case day, week, month, general }

    struct Note: Sendable, Equatable, Identifiable {
        let id: String
        let kind: String
        var text: String
        let on: String
    }

    struct Part: Sendable, Equatable {
        let scope: Scope
        let from: String
        var facts: [String]
        var notes: [Note]
    }
}
