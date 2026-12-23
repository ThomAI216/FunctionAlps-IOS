import CoreGraphics
import Testing
@testable import FunctionAlps

@Suite("What influenced all of this: asked once, kept under each feeling")
struct DayInfluenceTests {
    private func morning(_ motivation: Int?, _ mood: Int?, _ energy: Int?) -> CheckinSheet {
        var sheet = CheckinSheet(kind: .morning)
        if let motivation { sheet.setStep(.motivation, motivation) }
        if let mood { sheet.setStep(.mood, mood) }
        if let energy { sheet.setStep(.energy, energy) }
        return sheet
    }

    @Test("Nothing is asked under the three cards, nor before one is good or low, nor in the evening")
    func when() {
        let sheet = morning(9, 9, 1)
        #expect([SignalKind.motivation, .mood, .energy].allSatisfy { sheet.items($0).isEmpty })
        #expect(morning(nil, nil, nil).influences.isEmpty)
        #expect(sheet.influences.map(\.path) == ["feeling.any_helped", "feeling.any_why"])
        var evening = CheckinSheet(kind: .daily)
        evening.setStep(.mood, 9)
        #expect(evening.influences.isEmpty)
    }

    @Test("Each reason is offered once")
    func once() {
        for question in morning(1, 1, 1).influences + morning(9, 9, 9).influences {
            let keys = question.options.map(\.key)
            #expect(Set(keys).count == keys.count)
            #expect(!DayFeelingSchema.twins.contains { keys.contains($0.key) && keys.contains($0.value) })
        }
    }

    @Test("An answer is kept under every open feeling that offers it, and only there")
    func kept() {
        var sheet = morning(1, 1, 9)
        guard let why = sheet.influences.first(where: { $0.path == "feeling.any_why" }) else { Issue.record("No question"); return }
        let all = why.options.map(\.key)
        sheet.setPicked(why.path, all)
        #expect(sheet.picked(why.path) == all)
        #expect(sheet.feelingPills["mood_why"] == DayFeelingSchema.options(.mood, .why).map(\.key))
        #expect(sheet.feelingPills["motivation_why"] == DayFeelingSchema.options(.motivation, .why).map(\.key))
        #expect(sheet.feelingPills["energy_why"] == nil && sheet.feelingPills["energy_helped"] == nil)
        sheet.setPicked(why.path, [])
        #expect(sheet.picked(why.path).isEmpty)
    }

    @Test("A feeling answered later takes over what was already said")
    func joins() {
        var sheet = morning(9, nil, nil)
        guard let helped = sheet.influences.first, let first = helped.options.first?.key else { Issue.record("No question"); return }
        sheet.setPicked(helped.path, [first])
        sheet.setStep(.mood, 9)
        #expect(sheet.feelingPills["mood_helped"] == [first])
        #expect(sheet.picked(helped.path) == [first])
    }
}

@Suite("A finger on a slider")
struct SliderTouchTests {
    @Test("Nothing is decided in the first points; a finger on the orb may lean, elsewhere the page keeps its scroll")
    func across() {
        #expect(SliderTouchRule.isAcross(dx: 3, dy: 3, onHandle: true) == nil)
        #expect(SliderTouchRule.isAcross(dx: 5, dy: 9, onHandle: true) == true)
        #expect(SliderTouchRule.isAcross(dx: 5, dy: 9, onHandle: false) == false)
        #expect(SliderTouchRule.isAcross(dx: 1, dy: 9, onHandle: true) == false)
        #expect(SliderTouchRule.isAcross(dx: -12, dy: 2, onHandle: false) == true)
    }

    @Test("The nearest orb takes the finger")
    func nearest() {
        #expect(SliderTouchRule.nearest(30, handles: [20, 200]) == 0)
        #expect(SliderTouchRule.nearest(150, handles: [20, 200]) == 1)
    }
}
