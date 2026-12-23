import Foundation
import Testing
@testable import FunctionAlps

struct ExplainTimelineTests {
    private let line = ExplainTimeline(beats: [4, 5, 6])

    @Test func placesAMomentInItsBeat() {
        #expect(line.place(at: 0) == (0, 0))
        #expect(line.place(at: 3.5) == (0, 3.5))
        #expect(line.place(at: 4) == (1, 0))
        #expect(line.place(at: 10) == (2, 1))
        #expect(line.place(at: -2) == (0, 0))
    }

    @Test func theEndStaysOnTheLastPicture() {
        #expect(line.total == 15)
        #expect(line.place(at: 99) == (2, 6))
        #expect(line.isOver(15))
        #expect(!line.isOver(14.9))
        #expect(line.fade(beat: 2, time: 6) == 1)
        #expect(line.fade(beat: 0, time: 0) == 1)
        #expect(line.fade(beat: 1, time: 0) == 0)
        #expect(line.fade(beat: 1, time: 5) == 0)
    }

    @Test func theThinLinesFillOneAfterTheOther() {
        #expect(line.progress(of: 0, at: 6) == 1)
        #expect(line.progress(of: 1, at: 6.5) == 0.5)
        #expect(line.progress(of: 2, at: 6) == 0)
        #expect(line.progress(of: 9, at: 6) == 0)
    }

    @Test func backGoesToTheStartOfTheBeatThenToTheOneBefore() {
        #expect(line.back(from: 7) == 4)
        #expect(line.back(from: 4.5) == 0)
        #expect(line.back(from: 0.2) == 0)
        #expect(line.forward(from: 1) == 4)
        #expect(line.forward(from: 12) == 15)
    }

    @Test func theClockKeepsItsPlaceWhileItIsStopped() {
        let start = Date(timeIntervalSince1970: 1_000)
        var clock = ExplainClock()
        #expect(clock.elapsed(at: start) == 0)
        clock.run(at: start)
        #expect(clock.elapsed(at: start + 3) == 3)
        clock.pause(at: start + 3)
        #expect(!clock.running)
        #expect(clock.elapsed(at: start + 60) == 3)
        clock.run(at: start + 60)
        #expect(clock.elapsed(at: start + 62) == 5)
        clock.jump(to: 1, at: start + 62)
        #expect(clock.running)
        #expect(clock.elapsed(at: start + 63) == 2)
        clock.pause(at: start + 63)
        clock.jump(to: 9, at: start + 70)
        #expect(clock.elapsed(at: start + 80) == 9)
    }

    @Test func theSidesTurnThePageAndTheMiddleStops() {
        #expect(ExplainTouch.tap(x: 20, width: 390) == .back)
        #expect(ExplainTouch.tap(x: 195, width: 390) == .toggle)
        #expect(ExplainTouch.tap(x: 370, width: 390) == .forward)
        #expect(ExplainTouch.tap(x: 10, width: 0) == .toggle)
        #expect(ExplainTouch.swipe(dx: -80, dy: 10) == .forward)
        #expect(ExplainTouch.swipe(dx: 80, dy: 10) == .back)
        #expect(ExplainTouch.swipe(dx: 60, dy: 90) == nil)
        #expect(ExplainTouch.swipe(dx: 12, dy: 0) == nil)
    }
}

struct ExplainFilmTests {
    @Test(arguments: ExplainFilm.allCases)
    func isShortAndHasOneSentenceForEachBeat(_ film: ExplainFilm) {
        #expect((3...5).contains(film.beats.count))
        #expect(film.lines.count == film.beats.count)
        #expect((15...25).contains(film.timeline.total), "\(film) lasts \(film.timeline.total) s")
        #expect(Set(film.lines).count == film.lines.count)
        #expect(!film.title.isEmpty && !film.watch.isEmpty)
    }

    /// No amounts and no dashes in the words; "0 to 100" is the scale of a score.
    @Test(arguments: ExplainFilm.allCases)
    func theWordsCarryNoAmounts(_ film: ExplainFilm) {
        for line in film.lines where !line.contains("0 to 100") && !line.lowercased().contains("omega-3") {
            #expect(line.rangeOfCharacter(from: .decimalDigits) == nil, "\(line)")
            #expect(!line.contains("—") && !line.contains("–"))
        }
    }

    /// Every beat draws something, at its start, in its middle and long after its end, with sound numbers.
    @Test(arguments: ExplainFilm.allCases)
    func everyBeatDraws(_ film: ExplainFilm) {
        for (beat, long) in film.beats.enumerated() {
            for time in [0, 0.05, long * 0.3, long * 0.6, film.timeline.still(of: beat), long, long + 40] {
                let marks = ExplainFrame.marks(film, beat: beat, time: time)
                if time > 1 { #expect(marks.count > 4, "\(film) \(beat) \(time)") }
                #expect(marks.count < 1_400, "\(film) \(beat) \(time): \(marks.count)")
                let sound = marks.allSatisfy { mark in
                    switch mark.shape {
                    case .line(let points, _): points.allSatisfy { $0.x.isFinite && $0.y.isFinite }
                    case .circle(let centre, let radius): centre.x.isFinite && centre.y.isFinite && radius > 0
                    case .word(let text, let centre, let size, _): !text.isEmpty && centre.x.isFinite && size > 0
                    }
                }
                #expect(sound, "\(film) \(beat) \(time)")
            }
        }
    }

    /// The parts of the ring are the weights of `meal-scores.ts`.
    @Test func theRingsWeighWhatTheScoresWeigh() {
        #expect(ExplainScoreRing.plants.weights == [0.45, 0.35, 0.2])
        #expect(ExplainScoreRing.fat.weights == [0.55, 0.35, 0.1])
        #expect(ExplainScoreRing.carbs.weights == [0.4, 0.35, 0.25])
        for ring in [ExplainScoreRing.plants, .fat, .carbs] { #expect(abs(ring.weights.reduce(0, +) - 1) < 1e-9) }
    }

    @Test func everyPageFindsItsFilm() {
        #expect(ExplainFilm(macroKey: "protein") == .protein)
        #expect(ExplainFilm(macroKey: "fat") == .fats)
        #expect(ExplainFilm(macroKey: "kcal") == nil)
        #expect(ExplainFilm(group: .fattyAcids) == .fats)
        #expect(ExplainFilm(group: .minerals) == .micros)
        for kind in MealScoreKind.allCases { #expect(ExplainFilm(score: kind).score == kind) }
    }
}

@MainActor
struct ExplainSeenTests {
    private func store() -> UserDefaults {
        let name = "explain-tests-\(UUID().uuidString)"
        return UserDefaults(suiteName: name) ?? .standard
    }

    @Test func aFilmIsOfferedLargeUntilItIsDone() {
        let seen = ExplainSeen(store: store())
        #expect(seen.split([.protein]).card == .protein)
        #expect(seen.split([.protein]).entries.isEmpty)
        seen.finish(.protein)
        #expect(seen.split([.protein]).card == nil)
        #expect(seen.split([.protein]).entries == [.protein])
        #expect(seen.split([.fats]).card == .fats)
    }

    @Test func howAPageWorksLeavesItOnceSeen() {
        let seen = ExplainSeen(store: store())
        #expect(seen.split([.foodDay]).card == .foodDay)
        seen.finish(.foodDay)
        #expect(seen.split([.foodDay]).card == nil && seen.split([.foodDay]).entries.isEmpty)
        #expect(ExplainFilm.allCases.filter(\.leavesItsPage) == [.foodDay])
    }

    @Test func itIsRememberedOnThePhone() {
        let kept = store()
        ExplainSeen(store: kept).finish(.fibre)
        let later = ExplainSeen(store: kept)
        #expect(later.isDone(.fibre))
        #expect(!later.isDone(.carbs))
    }

    @Test func neverMoreThanOneLargeCardOnAPage() {
        let seen = ExplainSeen(store: store())
        let films: [ExplainFilm] = [.plantsScore, .fatScore, .carbScore]
        #expect(seen.split(films).card == .plantsScore)
        #expect(seen.split(films).entries == [.fatScore, .carbScore])
        seen.finish(.plantsScore)
        #expect(seen.split(films).card == .fatScore)
        #expect(seen.split(films).entries == [.plantsScore, .carbScore])
        films.forEach(seen.finish)
        #expect(seen.split(films).card == nil)
        #expect(seen.split(films).entries == films)
    }
}
