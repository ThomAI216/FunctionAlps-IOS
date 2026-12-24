import Testing
@testable import FunctionAlps

@Suite("Last night's hours, in the member's own words")
struct SpokenNightTests {
    private func hours(_ words: String, now: Int? = 750) -> [Int?]? { SpokenNight.hours(in: words, now: now).map { [$0.bed, $0.wake] } }

    @Test("Both ends in one sentence", arguments: [
        "I slept from 5 to 9:30", "Today I slept just from 5 to 9:30.", "I only slept from five to nine thirty", "I slept from 5am to 9.30 am",
        "Aujourd'hui j'ai dormi de 5h à 9h30", "J'ai dormi seulement de 5 heures à 9 heures 30", "j'ai dormi de cinq heures à neuf heures et demie",
        "I went to bed at 5 and got up at 9:30", "Je me suis couché à 5 h et levé à 9 h 30", "I had a coffee. I slept from 5 to 9:30. Then a shower.",
        "Went to bed around 5, woke up at 9:30", "Between 5 and half past 9 I slept", "Ich habe von 5 bis 9:30 geschlafen", "Ho dormito dalle 5 alle 9:30",
    ])
    func both(_ words: String) { #expect(hours(words) == [300, 570]) }

    @Test("An evening hour is an evening hour")
    func evening() {
        #expect(hours("I slept from 11 to 7") == [1380, 420])
        #expect(hours("J'ai dormi de 23h30 à 7h") == [1410, 420])
        #expect(hours("I slept from midnight to 8") == [0, 480])
        #expect(hours("Couchée hier soir à 22 h 15, levée à 6 h") == [1335, 360])
    }

    @Test("One end alone")
    func one() {
        #expect(hours("I went to bed at 5") == [300, nil])
        #expect(hours("I got up at 9:30") == [nil, 570])
        #expect(hours("I went to bed at 11, woke up at 3") == [1380, nil])
    }

    @Test("Everything else says nothing of last night", arguments: [
        "I slept badly", "I slept 5 hours", "I slept between 5 and 9 hours", "I usually sleep from 11 to 7", "I usually slept from 11 to 7", "I woke up at 3",
        "I slept badly, awake from 2 to 5", "I worked from 9 to 5", "I took a nap from 2 to 5", "I want to be in bed from 11 to 7", "Ce soir je serai au lit de 23h à 7h",
        "Yesterday I slept from 11 to 7", "J'ai mangé à 9h30", "",
    ])
    func nothing(_ words: String) { #expect(hours(words) == nil) }

    @Test("Nobody has got up later than now; the last telling wins")
    func now() {
        #expect(hours("I slept from 5 to 9:30", now: 480) == nil)
        #expect(hours("I got up at 9:30", now: 480) == nil)
        #expect(hours("I went to bed at 11", now: 23 * 60 + 10) == nil)
        #expect(hours("I slept from 4 to 8. No, I slept from 5 to 9:30.") == [300, 570])
    }
}
