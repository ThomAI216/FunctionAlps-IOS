import CoreGraphics
import Foundation
import Testing
@testable import FunctionAlps

@Suite("Choosing and moving on the dial, and what stands around it")
struct DialTouchTests {
    private func meal(_ slot: LifeMeal.Slot, _ at: String) -> LifeMeal { LifeMeal(slot: slot, at: at, place: nil) }

    /// Up at 7, work 9 to 17:30, bed at 23.
    private func office(training: [LifeTraining] = [], moments: [LifeMoment]? = nil) -> DialDay {
        DialDay(LifeDay(weekday: 1, wake: "07:00", sleep: "23:00", meals: [meal(.breakfast, "08:00"), meal(.lunch, "12:30"), meal(.dinner, "19:30")],
                        work: LifeWork(kind: .office, start: "09:00", end: "17:30"), training: training, moments: moments))
    }

    @Test("A tap chooses a meal, the night or work; free time is nothing")
    func choosing() throws {
        let day = office()
        let lunch = try #require(day.selection(at: 12 * 60 + 45))
        #expect(lunch.kind == .meal && lunch.minute == 750 && lunch.length == 30)
        #expect(day.selection(at: 12 * 60 + 15)?.minute == 750)
        let night = try #require(day.selection(at: 2 * 60))
        #expect(night.kind == .sleep && night.minute == 1380 && night.length == 480)
        let work = try #require(day.selection(at: 10 * 60))
        #expect(work.kind == .work && work.minute == 540 && work.length == 510)
        #expect(day.selection(at: 22 * 60) == nil)
    }

    @Test("Only a drag that starts on the chosen thing takes it, over midnight too")
    func dragging() {
        #expect(!DialDrag.isDrag(CGSize(width: 3, height: 3)))
        #expect(DialDrag.isDrag(CGSize(width: 0, height: 12)))
        let lunch = DialFocus(start: 750, length: 30)
        #expect(DialDrag.starts(720, on: lunch))
        #expect(DialDrag.starts(810, on: lunch))
        #expect(!DialDrag.starts(719, on: lunch))
        #expect(!DialDrag.starts(14 * 60, on: lunch))
        #expect(DialDrag.starts(10, on: DialFocus(start: 1430, length: 30)))
        // It goes as far as the finger went, not to where the finger is.
        #expect(DialDrag.moved(750, fingerFrom: 760, fingerTo: 820) == 810)
        #expect(DialDrag.moved(30, fingerFrom: 10, fingerTo: 1420) == 0)
    }

    @Test("The chosen thing grows and the rest steps back")
    func focus() {
        let marks = DialMark.all(office(), focus: DialFocus(start: 750, length: 30))
        #expect(marks[50].lift == 1 && marks[50].alpha == 1)
        #expect(marks[28].lift == 0)
        #expect(abs(marks[28].alpha - 0.95 * DialMark.dimmed) < 0.001)
    }

    @Test("Free time behind now is pale, and digestion is drawn as what lies under it")
    func past() {
        let plain = DialMark.all(office())
        let noon = DialMark.all(office(), now: 12 * 60)
        #expect(plain[28].alpha == 0.95)
        #expect(noon[28].alpha == 0.4 && noon[28].length == DialMark.pastLength)
        #expect(noon[80].alpha == 0.95)
        #expect(plain[54].red == DialTint.rgb(.work).r && plain[54].blue == DialTint.rgb(.work).b)
    }

    @Test("How much of the day has gone: the night before waking is ahead, after bed all is gone")
    func passed() {
        #expect(DialMath.passed(now: 720, wake: 420, bed: 1380) == 300)
        #expect(DialMath.passed(now: 1410, wake: 420, bed: 1380) == 960)
        #expect(DialMath.passed(now: 300, wake: 420, bed: 1380) == 0)
        #expect(DialMath.passed(now: 90, wake: nil, bed: nil) == 90)
    }

    @Test("Icons stand at their hours and never on each other")
    func icons() {
        let walk = LifeTraining(kind: .walk, at: "13:00", minutes: 20, effort: .easy), strength = LifeTraining(kind: .strength, at: "18:00", minutes: 45, effort: .medium)
        let day = office(training: [walk, strength], moments: [LifeMoment(kind: .move, at: "10:30", minutes: 5), LifeMoment(kind: .breath, at: "07:00", minutes: 5),
                                                               LifeMoment(kind: .journal, at: "21:30", minutes: 10)])
        let icons = DialIcons.all(day, radius: 140)
        #expect(Set(icons.map(\.symbol)) == ["sun.max", "moon", "fork.knife", "figure.walk", "dumbbell", "bolt", "wind"])
        #expect(icons.count == 9)
        #expect(icons.first { $0.symbol == "sun.max" }?.minute == 420)
        #expect(icons.first { $0.symbol == "moon" }?.minute == 180)
        let room = DialIcons.width / (140 * 2 * .pi) * Double(DialClock.day)
        let places = icons.map(\.place).sorted()
        for (a, b) in zip(places, places.dropFirst()) { #expect(b - a >= room - 0.001) }
    }
}
