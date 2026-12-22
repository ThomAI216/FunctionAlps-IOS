import Foundation
import Testing
@testable import FunctionAlps

@Suite("Training — decoding, words, media, the muscle map, the link from a habit")
struct TrainingLogicTests {
    static let sessionJSON = """
    {"id":"5a1e0000-0000-4000-8000-000000000001","title":"Strength A","goal":null,"est_minutes":null,"care_plan_item_id":"i-1",
     "blocks":[
      {"id":"b2","position":2,"level":"intermediate","mode":"reps","work_sec":null,"reps":10,"sets":2,"rest_sec":60,"note":"Slow down",
       "exercise":{"id":"e2","name":"Push-up","name_fr":"Pompe","pattern":"push","equipment":["bench"],"primary_muscles":["chest"],"secondary_muscles":["triceps","nope"],
                   "how_md":"1. Hands down\\n2. Press","how_md_fr":"","safety_md":"- Keep a straight back","safety_md_fr":"","cues":["Straight line"],"cues_fr":[],
                   "video_url":null,"youtube_url":"https://youtu.be/dQw4w9WgXcQ","thumb_url":null},
       "variation":null},
      {"id":"b1","position":1,"level":"beginner","mode":"time","work_sec":30,"reps":null,"sets":3,"rest_sec":90,"note":null,
       "exercise":{"id":"e1","name":"Squat","name_fr":"Squat","pattern":"squat","equipment":[],"primary_muscles":["quads"],"secondary_muscles":[],
                   "how_md":"1. Sit back","how_md_fr":"1. Assis-toi","safety_md":"","safety_md_fr":"","cues":[],"cues_fr":[],
                   "video_url":"https://cdn.example.com/squat.mp4","youtube_url":null,"thumb_url":"https://cdn.example.com/squat.jpg"},
       "variation":{"level":"beginner","name":"Chair squat","name_fr":"","how_md":"1. Sit on a chair","how_md_fr":"","safety_md":"- Use a sturdy chair","safety_md_fr":"",
                    "video_url":null,"youtube_url":null,"thumb_url":null}}
     ]}
    """

    private func session() throws -> TrainingSession { try JSON.decode(TrainingSession.self, from: Data(Self.sessionJSON.utf8)) }

    @Test func decodesTheWireShapeAndOrdersByPosition() throws {
        let s = try session()
        #expect(s.blocks.map(\.id) == ["b1", "b2"])
        #expect(s.blocks[0].isTimed && s.blocks[0].workSec == 30 && s.blocks[0].sets == 3 && s.blocks[0].restSec == 90)
        #expect(s.blocks[1].reps == 10 && !s.blocks[1].isTimed && s.blocks[1].variation == nil)
        #expect(s.blocks[1].exercise.secondaryMuscles == ["triceps", "nope"])
        #expect(s.blocks[0].variation?.name == "Chair squat")
        #expect(s.block(id: "b2")?.note == "Slow down")
    }

    @Test func aMissingTextFieldDoesNotFailTheSession() throws {
        let json = #"{"id":"s","title":"T","blocks":[{"id":"b","mode":"reps","reps":5,"exercise":{"id":"e"}}]}"#
        let s = try JSON.decode(TrainingSession.self, from: Data(json.utf8))
        #expect(s.blocks.count == 1 && s.blocks[0].sets == 1 && s.blocks[0].exercise.cues.isEmpty)
    }

    @Test func wordsPickTheLanguageThenTheOtherAndTheVariationFirst() throws {
        let s = try session()
        let squat = s.blocks[0], push = s.blocks[1]
        #expect(TrainingLogic.name(squat, locale: "en") == "Chair squat")
        #expect(TrainingLogic.name(squat, locale: "fr") == "Chair squat")        // variation has no French: falls back to its English
        #expect(TrainingLogic.name(push, locale: "fr") == "Pompe")
        #expect(TrainingLogic.howSteps(squat, locale: "en") == ["Sit on a chair"])
        #expect(TrainingLogic.baseSteps(squat.exercise, locale: "fr") == ["Assis-toi"])
        #expect(TrainingLogic.howSteps(push, locale: "fr") == ["Hands down", "Press"])   // no French how: English
        #expect(TrainingLogic.safetyNotes(squat, locale: "en") == ["Use a sturdy chair"])
        #expect(TrainingLogic.safetyNotes(push, locale: "en") == ["Keep a straight back"])
        #expect(TrainingLogic.cues(push.exercise, locale: "fr") == ["Straight line"])
    }

    @Test func mediaPrefersTheLevelThenTheExerciseAndOnlyWebAddresses() throws {
        let s = try session()
        #expect(TrainingLogic.media(for: s.blocks[1]) == .youtube(id: "dQw4w9WgXcQ"))
        #expect(TrainingLogic.media(for: s.blocks[0]) == .video(URL(string: "https://cdn.example.com/squat.mp4")!))
        #expect(TrainingLogic.thumbnail(for: s.blocks[0]) == URL(string: "https://cdn.example.com/squat.jpg"))
        #expect(TrainingLogic.webURL("javascript:alert(1)") == nil)
        #expect(TrainingLogic.webURL("  ") == nil)
        #expect(TrainingLogic.webURL("/relative.mp4") == nil)
        let bare = TrainingBlock(id: "x", position: 1, mode: "reps", reps: 5, exercise: TrainingExercise(id: "e", name: "n"))
        #expect(TrainingLogic.media(for: bare) == .none)
    }

    @Test func summariesAndMinutes() throws {
        let s = try session()
        #expect(TrainingLogic.work(s.blocks[0]) == "30 s")
        #expect(TrainingLogic.work(s.blocks[1]) == "10 reps")
        #expect(TrainingLogic.seconds(90) == "1:30")
        #expect(TrainingLogic.summary(s.blocks[0]) == "3 × 30 s · rest 1:30")
        // Block 1: 3×30 s + 3 rests of 90 s (another block follows) = 360 s. Block 2: 2 reps sets × 30 s + 1 rest of 60 s = 120 s. 480 s.
        #expect(TrainingLogic.minutes(s) == 8)
        let withEstimate = TrainingSession(id: "s", title: "t", estMinutes: 25, blocks: [])
        #expect(TrainingLogic.minutes(withEstimate) == 25)
    }

    @Test func runIsClampedToWhatTheServerAccepts() {
        let w = TrainingRunWrite(sessionId: "s", startedAt: Date(), completedAt: nil, blocksDone: 9, rpe: 14, enjoyment: 0, comment: "  hi  ")
        let c = TrainingLogic.clamped(w, totalBlocks: 4)
        #expect(c.blocksDone == 4 && c.rpe == 10 && c.enjoyment == 1 && c.comment == "hi")
    }

    @Test func routeAcceptsOnlyUUIDs() {
        #expect(TrainingLogic.route(sessionId: "5A1E0000-0000-4000-8000-000000000001")?.absoluteString == "functionalps://training/5a1e0000-0000-4000-8000-000000000001")
        #expect(TrainingLogic.route(sessionId: "../x") == nil)
        let data: JSONValue = .object(["items": .array([.object(["kind": .string("training_session"), "session_id": .string("5a1e0000-0000-4000-8000-000000000001")])])])
        #expect(NotificationRouting.route(data: data)?.absoluteString == "functionalps://training/5a1e0000-0000-4000-8000-000000000001")
    }

    // MARK: Muscle map

    @Test func primaryWinsOverSecondaryOnASharedRegion() {
        // front_delts, side_delts and rear_delts all light "deltoids".
        let states = BodyMap.regionStates(primary: ["side_delts"], secondary: ["front_delts"])
        #expect(states[.front]?["deltoids"] == .primary)
        let flipped = BodyMap.regionStates(primary: ["front_delts"], secondary: ["side_delts"])
        #expect(flipped[.front]?["deltoids"] == .primary)
    }

    @Test func regionsLightPerSideAndUnknownKeysAreIgnored() {
        let states = BodyMap.regionStates(primary: ["quads", "glutes", "banana"], secondary: ["hamstrings", "calves"])
        #expect(states[.front]?["quadriceps"] == .primary && states[.back]?["gluteal"] == .primary)
        #expect(states[.back]?["hamstring"] == .secondary)
        #expect(states[.front]?["calves"] == .secondary && states[.back]?["calves"] == .secondary)
        #expect(states[.front]?["gluteal"] == nil)
        #expect(BodyMap.known(["triceps", "banana", "quads"]) == ["quads", "triceps"])
    }

    @Test func everyMuscleKeyLightsARegionThatIsDrawn() {
        for key in BodyMap.muscleKeys {
            let region = BodyMap.regions[key]
            #expect(region != nil, "\(key) has no region")
            for slug in region?.front ?? [] { #expect(BodyMapData.frontPaths[slug] != nil, "front/\(slug)") }
            for slug in region?.back ?? [] { #expect(BodyMapData.backPaths[slug] != nil, "back/\(slug)") }
        }
    }

    // MARK: The habit link

    @Test func aHabitLinksToItsSessionFromTheColumnOrMeta() throws {
        let base = #"{"id":"h","care_plan_item_id":"i","title":"T","description":null,"frequency_rule":null,"status":"active","source":"prescribed","pillar":null,"slot":null,"appears_after_habit_id":null,"easy_title":null,"easy_description":null,"rev_title":null,"rev_description":null,"created_at":"2026-12-01T00:00:00Z""#
        let top = try JSON.decode(HabitRow.self, from: Data((base + #","training_session_id":"s-1"}"#).utf8))
        #expect(top.linkedTrainingSessionId == "s-1")
        let meta = try JSON.decode(HabitRow.self, from: Data((base + #","meta":{"training_session_id":"s-2","other":1}}"#).utf8))
        #expect(meta.linkedTrainingSessionId == "s-2")
        let junk = try JSON.decode(HabitRow.self, from: Data((base + #","meta":"oops","training_session_id":"  "}"#).utf8))
        #expect(junk.linkedTrainingSessionId == nil)
        let none = try JSON.decode(HabitRow.self, from: Data((base + "}").utf8))
        #expect(none.linkedTrainingSessionId == nil)
    }
}

@Suite("Training — a workout's muscles and equipment")
struct SessionAnatomyTests {
    private func decode(_ json: String) throws -> TrainingSession {
        try JSON.decode(TrainingSession.self, from: Data(json.utf8))
    }

    private func block(_ id: String, primary: [String], secondary: [String], equipment: [String]) -> TrainingBlock {
        TrainingBlock(id: id, position: 1, mode: "reps", reps: 5,
                      exercise: TrainingExercise(id: id, name: id, equipment: equipment, primaryMuscles: primary, secondaryMuscles: secondary))
    }

    @Test func decodesTheSessionsOwnFields() throws {
        let s = try decode(#"{"id":"s","primary_muscles":["glutes"],"secondary_muscles":["abs"],"equipment":["mat"]}"#)
        #expect(s.primaryMuscles == ["glutes"] && s.secondaryMuscles == ["abs"] && s.equipment == ["mat"])
    }

    @Test func missingOrNullFieldsAreEmpty() throws {
        for json in [#"{"id":"s"}"#, #"{"id":"s","primary_muscles":null,"secondary_muscles":null,"equipment":null}"#] {
            let s = try decode(json)
            #expect(s.primaryMuscles.isEmpty && s.secondaryMuscles.isEmpty && s.equipment.isEmpty)
            #expect(TrainingLogic.muscles(of: s).isEmpty && TrainingLogic.equipment(of: s).isEmpty)
        }
    }

    @Test func unionOverTheExercisesKeepsOrderAndPrimaryWins() {
        let s = TrainingSession(id: "s", title: "t", blocks: [
            block("a", primary: ["quads"], secondary: ["glutes", "abs"], equipment: ["chair"]),
            block("b", primary: ["glutes", "quads"], secondary: ["calves", "abs"], equipment: ["mat", "chair"]),
        ])
        #expect(TrainingLogic.muscles(of: s) == SessionMuscles(primary: ["quads", "glutes"], secondary: ["abs", "calves"]))
        #expect(TrainingLogic.equipment(of: s) == ["chair", "mat"])
    }

    @Test func theSessionsOwnFieldsWinOverTheExercises() {
        let s = TrainingSession(id: "s", title: "t", blocks: [block("a", primary: ["quads"], secondary: ["abs"], equipment: ["chair"])],
                                primaryMuscles: ["chest"], secondaryMuscles: ["chest", "triceps"], equipment: ["mat"])
        #expect(TrainingLogic.muscles(of: s) == SessionMuscles(primary: ["chest"], secondary: ["triceps"]))
        #expect(TrainingLogic.equipment(of: s) == ["mat"])
    }
}
