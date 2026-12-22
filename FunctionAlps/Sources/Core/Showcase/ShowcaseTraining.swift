#if DEBUG
import Foundation

/// A sample prescribed training session for the debug/showcase build (`functionalps://training/<any id>`): three
/// blocks, a timed one with rests, a reps one and a short timed finisher. Sample words, no network, no real member.
enum ShowcaseTraining {
    static let sessionId = "5a1e0000-0000-4000-8000-000000000001"

    static let videoId = "5a1e0000-0000-4000-8000-000000000002"

    /// Sample library workouts (no network): a video-only one, a built one and one with both.
    static let library: [WorkoutLibraryItem] = [
        WorkoutLibraryItem(id: videoId, title: "Full body, gentle start", goal: "Follow along", estMinutes: 20,
                           youtubeUrl: "https://www.youtube.com/watch?v=UItWltVZZmE", takeawaysCount: 3, blockCount: 0,
                           primaryMuscles: ["quads", "glutes"], level: "beginner", audience: "all", focus: ["full_body"]),
        WorkoutLibraryItem(id: sessionId, title: "Strength, first week", goal: "Build a base", estMinutes: 12,
                           takeawaysCount: 0, blockCount: 3, primaryMuscles: ["quads", "chest"],
                           level: "beginner", audience: "all", focus: ["lower_body", "core"]),
        WorkoutLibraryItem(id: "5a1e0000-0000-4000-8000-000000000003", title: "Mobility flow", estMinutes: 15,
                           youtubeUrl: "https://www.youtube.com/watch?v=0VrLgzwTmTg", takeawaysCount: 2, blockCount: 4,
                           level: "intermediate", audience: "women", focus: ["mobility", "stretching"]),        WorkoutLibraryItem(id: "5a1e0000-0000-4000-8000-000000000004", title: "Core for beginners · 10 min", estMinutes: 11,
                           youtubeUrl: "https://www.youtube.com/watch?v=UItWltVZZmE", level: "beginner", focus: ["core"]),
        WorkoutLibraryItem(id: "5a1e0000-0000-4000-8000-000000000005", title: "Full body dumbbells · 20 min", estMinutes: 24,
                           youtubeUrl: "https://www.youtube.com/watch?v=UItWltVZZmE", level: "intermediate", focus: ["full_body"]),
        WorkoutLibraryItem(id: "5a1e0000-0000-4000-8000-000000000006", title: "Glutes and hamstrings · 20 min", estMinutes: 24,
                           youtubeUrl: "https://www.youtube.com/watch?v=UItWltVZZmE", level: "intermediate", focus: ["lower_body"]),
        WorkoutLibraryItem(id: "5a1e0000-0000-4000-8000-000000000007", title: "Upper body for beginners · 30 min", estMinutes: 29,
                           youtubeUrl: "https://www.youtube.com/watch?v=UItWltVZZmE", level: "beginner", focus: ["upper_body"]),
        WorkoutLibraryItem(id: "5a1e0000-0000-4000-8000-000000000008", title: "Wind-down before bed · 12 min", estMinutes: 12,
                           youtubeUrl: "https://www.youtube.com/watch?v=UItWltVZZmE", level: "beginner", focus: ["stretching"]),
    ]

    /// Three sample calendar entries this week (no network): today at 18:00, tomorrow with no set time, and one in three days.
    static var schedule: [ScheduledWorkout] {
        [
            ScheduledWorkout(id: "7c1e0000-0000-4000-8000-000000000001", sessionId: sessionId, scheduledOn: ShowcaseData.day(0), startTime: "18:00",
                             title: "Strength, first week", estMinutes: 12, blockCount: 3),
            ScheduledWorkout(id: "7c1e0000-0000-4000-8000-000000000002", sessionId: videoId, scheduledOn: ShowcaseData.day(1), startTime: nil,
                             title: "Full body, gentle start", estMinutes: 20, hasVideo: true),
            ScheduledWorkout(id: "7c1e0000-0000-4000-8000-000000000003", sessionId: "5a1e0000-0000-4000-8000-000000000003", scheduledOn: ShowcaseData.day(3),
                             startTime: "07:30", title: "Mobility flow", estMinutes: 15, hasVideo: true, blockCount: 4),
        ]
    }

    static func session(id: String) -> TrainingSession {
        if id.lowercased() == videoId {
            return TrainingSession(
                id: id, title: "Full body, gentle start", goal: "A calm session for the whole body, at your own pace.", estMinutes: 20, blocks: [],
                youtubeUrl: "https://www.youtube.com/watch?v=UItWltVZZmE",
                descriptionMd: "Follow-along video: \"20 MIN FULL BODY WORKOUT\" by Pamela Reif (YouTube).\n\nMove at your own pace and **stop** if something hurts.",
                takeaways: ["Keep your breathing steady", "Choose a pace you could hold for a conversation", "Rest whenever you need to"],
                inLibrary: true, level: "beginner", audience: "all", focus: ["full_body"], equipment: ["mat"])
        }
        let squat = TrainingExercise(
            id: "ex-squat", name: "Bodyweight squat", nameFr: "Squat au poids du corps", pattern: "squat", equipment: [],
            primaryMuscles: ["quads", "glutes"], secondaryMuscles: ["hamstrings", "calves", "abs"],
            howMd: "1. Stand with your feet shoulder-width apart.\n2. Sit your hips back and down.\n3. Stand back up through your whole foot.",
            howMdFr: "1. Tenez-vous debout, pieds écartés de la largeur des épaules.\n2. Poussez les hanches vers l’arrière et le bas.\n3. Remontez en poussant dans tout le pied.",
            safetyMd: "- Stop if you feel pain in your knees.", safetyMdFr: "- Arrêtez si vous ressentez une douleur aux genoux.",
            cues: ["Chest up", "Knees follow your toes"], cuesFr: ["Poitrine haute", "Les genoux suivent les orteils"])
        let pushUp = TrainingExercise(
            id: "ex-push", name: "Incline push-up", nameFr: "Pompe inclinée", pattern: "push", equipment: ["bench"],
            primaryMuscles: ["chest", "triceps"], secondaryMuscles: ["front_delts", "abs"],
            howMd: "1. Hands on a stable surface, body in one line.\n2. Lower your chest towards it.\n3. Press away.",
            howMdFr: "1. Mains sur une surface stable, le corps en ligne.\n2. Descendez la poitrine vers elle.\n3. Repoussez.",
            safetyMd: "- Keep your lower back from sagging.", safetyMdFr: "- Évitez que le bas du dos se creuse.",
            cues: ["Body in one line"], cuesFr: ["Corps en ligne"])
        let plank = TrainingExercise(
            id: "ex-plank", name: "Plank", nameFr: "Gainage", pattern: "core", equipment: [],
            primaryMuscles: ["abs", "obliques"], secondaryMuscles: ["lower_back", "front_delts"],
            howMd: "1. Forearms on the floor, elbows under shoulders.\n2. Hold your body in one line.",
            howMdFr: "1. Avant-bras au sol, coudes sous les épaules.\n2. Gardez le corps en ligne.",
            safetyMd: "", safetyMdFr: "", cues: ["Breathe"], cuesFr: ["Respirez"])
        return TrainingSession(id: id, title: "Strength, first week", goal: "Build a base", estMinutes: 12, blocks: [
            TrainingBlock(id: "b1", position: 1, level: "beginner", mode: "time", workSec: 30, sets: 3, restSec: 90, exercise: squat,
                          variation: TrainingVariation(level: "beginner", name: "Chair squat", nameFr: "Squat sur chaise",
                                                       howMd: "1. Sit down onto a chair and stand back up.", howMdFr: "1. Asseyez-vous sur une chaise et relevez-vous.")),
            TrainingBlock(id: "b2", position: 2, level: "intermediate", mode: "reps", reps: 10, sets: 2, restSec: 60, exercise: pushUp),
            TrainingBlock(id: "b3", position: 3, level: "beginner", mode: "time", workSec: 40, sets: 1, restSec: 0, exercise: plank),
        ], level: "beginner", focus: ["lower_body", "core"])
    }
}
#endif
