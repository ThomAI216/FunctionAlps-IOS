import Foundation
import Testing
@testable import FunctionAlps

/// What lights up on the body, and the video card's text.
struct WorkoutLightTests {
    private func session(focus: [String] = [], primary: [String] = [], secondary: [String] = [], equipment: [String] = []) -> TrainingSession {
        TrainingSession(id: "s", title: "S", goal: nil, estMinutes: 20, blocks: [], focus: focus,
                        primaryMuscles: primary, secondaryMuscles: secondary, equipment: equipment)
    }

    @Test func layersShowOnlyTheMusclesOfThatSideHelpersFirst() {
        let front = BodyLayers.layers(.front, primary: ["quads", "glutes"], secondary: ["abs", "quads"])
        #expect(front == [BodyLayer(key: "abs", soft: true), BodyLayer(key: "quads", soft: false)])
        #expect(front.map { $0.imageName(.front) } == ["body_front_abs_soft", "body_front_quads"])
        #expect(BodyLayers.layers(.back, primary: ["glutes", "quads"], secondary: []).map(\.key) == ["glutes"])
    }

    @Test func deepMusclesAreDrawnBeforeTheOnesOverThem() {
        #expect(BodyLayers.layers(.back, primary: ["traps", "lats", "upper_back"], secondary: []).map(\.key) == ["upper_back", "lats", "traps"])
    }

    @Test func namedMusclesWinOverTheFocusTag() {
        let light = TrainingLogic.light(of: session(focus: ["full_body"], primary: ["glutes"], secondary: ["abs"]))
        #expect(light == WorkoutLight(primary: ["glutes"], secondary: ["abs"], fromFocus: false))
        #expect(!light.isWholeBody)
    }

    @Test func aFocusTagLightsItsAreas() {
        let full = TrainingLogic.light(of: session(focus: ["full_body"]))
        #expect(full.fromFocus && full.isWholeBody)
        #expect(full.areas == [.legs, .core, .back, .chest])
        #expect(TrainingLogic.light(focus: ["core"]).areas == [.core])
        #expect(TrainingLogic.light(focus: []).isEmpty)
        #expect(TrainingLogic.light(focus: ["unknown"]).isEmpty)
    }

    @Test func mobilityLightsTheWholeBodySoftly() {
        let light = TrainingLogic.light(focus: ["mobility"])
        #expect(light.primary.isEmpty && light.isWholeBody && light.areas.isEmpty)
    }

    @Test func aMuscleIsNeverBothMainAndHelping() {
        let light = TrainingLogic.light(focus: ["core", "lower_body", "upper_body"])
        #expect(Set(light.primary).isDisjoint(with: light.secondary))
    }

    @Test func theCreditLineBecomesTheChannel() {
        let credit = TrainingLogic.videoCredit(["Follow-along video: \"20 MIN \"EASY\" by day\" by Pamela Reif (YouTube).", "More."])
        #expect(credit.channel == "Pamela Reif")
        #expect(credit.rest == ["More."])
        let plain = TrainingLogic.videoCredit(["A calm routine."])
        #expect(plain.channel == nil && plain.rest == ["A calm routine."])
        #expect(TrainingLogic.videoCredit([]).channel == nil)
    }

    @Test func previewsTryTheSharpStillFirst() {
        #expect(TrainingLogic.previews(videoID: "abc").map(\.lastPathComponent) == ["maxresdefault.jpg", "hqdefault.jpg"])
    }

    @Test func noEquipmentIsDroppedWhenSomethingIsNeeded() {
        #expect(TrainingLogic.equipment(of: session(equipment: ["none", "mat"])) == ["mat"])
        #expect(TrainingLogic.equipment(of: session(equipment: ["none"])) == ["none"])
    }
}
