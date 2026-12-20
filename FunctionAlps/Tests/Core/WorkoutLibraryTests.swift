import Foundation
import Testing
@testable import FunctionAlps

@Suite("Video workouts · workout library")
struct WorkoutLibraryTests {
    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSON.decode(type, from: Data(json.utf8))
    }

    @Test func sessionDecodesTheNewFields() throws {
        let s = try decode(TrainingSession.self, #"""
        {"id":"a","title":"T","blocks":[],"youtube_url":"https://youtu.be/kj6F7H68PW4","description_md":"Hi\n\nThere",
         "takeaways":["one"," ","two"],"in_library":true,"level":"beginner","audience":"men","focus":["full_body","core"]}
        """#)
        #expect(s.youtubeUrl == "https://youtu.be/kj6F7H68PW4")
        #expect(s.takeaways == ["one", "two"])
        #expect(s.inLibrary)
        #expect(s.level == "beginner" && s.audience == "men" && s.focus == ["full_body", "core"])
        #expect(TrainingLogic.paragraphs(s.descriptionMd) == ["Hi", "There"])
    }

    @Test func sessionDefaultsWhenKeysAreMissing() throws {
        let s = try decode(TrainingSession.self, #"{"id":"a","title":"T"}"#)
        #expect(s.youtubeUrl == nil && s.descriptionMd == "" && s.takeaways.isEmpty && !s.inLibrary)
        #expect(s.level == nil && s.audience == "all" && s.focus.isEmpty)
    }

    @Test func libraryItemDecodesAndHasAKind() throws {
        let items = try decode([WorkoutLibraryItem].self, #"""
        [{"id":"1","title":"V","est_minutes":20,"youtube_url":"https://youtu.be/kj6F7H68PW4","takeaways_count":2,"block_count":0,
          "primary_muscles":["quads"],"level":"beginner","audience":"all","focus":["full_body"]},
         {"id":"2","title":"B","block_count":3},
         {"id":"3","title":"Both","youtube_url":"https://youtu.be/7GkMHPe_OXw","block_count":2}]
        """#)
        #expect(items.map(\.kind) == [.video, .built, .both])
        #expect(items[0].estMinutes == 20 && items[0].primaryMuscles == ["quads"] && items[0].focus == ["full_body"])
        #expect(items[1].audience == "all" && items[1].level == nil)
    }

    @Test func overviewPlanForEachShape() {
        let ex = TrainingExercise(id: "e", name: "X")
        let block = TrainingBlock(id: "b", position: 1, mode: "reps", reps: 5, exercise: ex)
        let video = TrainingSession(id: "v", title: "V", blocks: [], youtubeUrl: "https://youtu.be/kj6F7H68PW4")
        let built = TrainingSession(id: "b", title: "B", blocks: [block])
        let both = TrainingSession(id: "x", title: "X", blocks: [block], youtubeUrl: "https://youtu.be/kj6F7H68PW4")
        #expect(TrainingLogic.overviewPlan(video) == .init(showsVideo: true, showsExercises: false, primary: .markDone))
        #expect(TrainingLogic.overviewPlan(built) == .init(showsVideo: false, showsExercises: true, primary: .startSession))
        #expect(TrainingLogic.overviewPlan(both) == .init(showsVideo: true, showsExercises: true, primary: .startSession))
    }

    @Test func videoRunLogsZeroBlocks() {
        let now = Date(timeIntervalSince1970: 2_000)
        let run = TrainingLogic.videoRun(sessionId: "s", openedAt: now.addingTimeInterval(-600), now: now, rpe: 6, enjoyment: 4, comment: "")
        #expect(run.blocksDone == 0 && run.completedAt == now && run.startedAt < now)
    }

    @Test func filtersByLevelFocusAndAudience() {
        let a = WorkoutLibraryItem(id: "a", title: "A", level: "beginner", audience: "all", focus: ["full_body"])
        let b = WorkoutLibraryItem(id: "b", title: "B", level: "advanced", audience: "women", focus: ["core", "cardio"])
        let c = WorkoutLibraryItem(id: "c", title: "C", level: "beginner", audience: "men", focus: ["core"])
        let items = [a, b, c]
        #expect(TrainingLogic.filter(items, by: .init()).count == 3)
        #expect(TrainingLogic.filter(items, by: .init(level: .beginner)).map(\.id) == ["a", "c"])
        #expect(TrainingLogic.filter(items, by: .init(focus: "core")).map(\.id) == ["b", "c"])
        #expect(TrainingLogic.filter(items, by: .init(audience: "women")).map(\.id) == ["a", "b"])
        #expect(TrainingLogic.filter(items, by: .init(level: .beginner, audience: "men")).map(\.id) == ["a", "c"])
        #expect(TrainingLogic.availableFocus(items) == ["full_body", "core", "cardio"])
    }
}
