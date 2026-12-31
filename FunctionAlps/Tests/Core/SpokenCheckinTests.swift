import Foundation
import Testing
@testable import FunctionAlps

@Suite("The check-in told to Orbi: which card the words are about, and what may be read")
struct SpokenCheckinTests {
    @Test("Cards come in the order they were spoken of, in both languages", arguments: [
        ("J'ai mal dormi, mais j'ai de l'énergie et je suis de bonne humeur", [SignalKind.sleep, .energy, .mood]),
        ("Je suis crevée. La nuit a été courte.", [.energy, .sleep]),
        ("I slept badly but I have energy, and my mood is good", [.sleep, .energy, .mood]),
        ("Un peu stressé, le ventre ballonné", [.stress, .digestion]),
        ("Je suis très motivée mais j'ai du mal à me concentrer", [.motivation, .focus]),
    ])
    func order(_ words: String, _ cards: [SignalKind]) {
        #expect(SpokenCards.cards(in: words) == cards)
    }

    @Test("A denial brings the same card: how it was is never decided here")
    func denial() {
        #expect(SpokenCards.cards(in: "Je n'ai pas mal dormi") == [.sleep])
        #expect(SpokenCards.cards(in: "I didn't sleep badly") == [.sleep])
    }

    @Test("Words that only look like a signal bring nothing", arguments: ["", "Bonjour Orbi", "Je suis en transition au travail", "La cour est vide", "I had bread and informed my boss"])
    func nothing(_ words: String) {
        #expect(SpokenCards.cards(in: words).isEmpty)
    }

    @Test("An emergency, distress or an eating disorder: nothing is read, a person is needed", arguments: [
        ("J'ai bien dormi. J'ai une douleur dans la poitrine.", CoachGuard.Reason.emergency),
        ("I slept badly and I want to die", .selfHarm),
        ("Je me fais vomir", .eatingDisorder),
    ])
    func stops(_ words: String, _ reason: CoachGuard.Reason) {
        let screened = SpokenGuard.screen(words)
        #expect(screened.words.isEmpty && screened.stops && screened.reason == reason)
    }

    @Test("A pregnancy, a medicine or a lab result: that sentence is left out, the others are read")
    func leftOut() {
        let screened = SpokenGuard.screen("J'ai mal dormi. Je suis enceinte. J'ai de l'énergie.")
        #expect(screened.words == "J'ai mal dormi. J'ai de l'énergie.")
        #expect(screened.reason == .pregnancy && !screened.stops)
        #expect(SpokenGuard.screen("I took ibuprofen and slept well").words.isEmpty)
        // The child is named first, the medicine still counts.
        #expect(SpokenGuard.screen("Mon fils m'a pris mon ibuprofène").reason == .medication)
    }

    @Test("An ordinary morning goes through untouched")
    func through() {
        let words = "Mon fils m'a réveillée à trois heures, je suis fatiguée."
        #expect(SpokenGuard.screen(words) == .init(words: words, reason: nil))
    }

    @Test("Guesses replace each other, settled words stay")
    func text() {
        var text = SpokenText()
        text.take(.tentative("j'ai"))
        text.take(.tentative("j'ai mal dormi"))
        #expect(text.all == "j'ai mal dormi")
        text.take(.settled(" J'ai mal dormi. "))
        text.take(.tentative("mais"))
        #expect(text.all == "J'ai mal dormi. mais")
        text.take(.turn)
        text.take(.tentative("ça va"))
        #expect(text.all == "J'ai mal dormi. mais ça va")
    }

    @Test("Only a text that falls back to almost nothing is a new phrase")
    func startsOver() {
        #expect(SpokenText.startsOver("j'ai mal dormi cette nuit", "mais"))
        #expect(!SpokenText.startsOver("j'ai mal dormi cette nuit", "j'ai mal dormi cette nuit là"))
        #expect(!SpokenText.startsOver("j'ai mal dormi", "j'ai mal"))
        #expect(!SpokenText.startsOver("oui", "j'ai"))
    }

    @Test("The end of a long talk is cut at a word")
    func tail() {
        var text = SpokenText()
        text.take(.settled("un deux trois quatre cinq"))
        #expect(text.tail(100) == "un deux trois quatre cinq")
        #expect(text.tail(13) == "…quatre cinq")
    }

    @Test("The phone's own region is tried first")
    func locales() {
        #expect(SpeechListeners.locales("fr", preferred: ["en-CH", "fr-CA"]).map(\.identifier) == ["fr-CA", "fr-CH", "fr-FR"])
        #expect(SpeechListeners.locales("en", preferred: ["fr-CH"]).map(\.identifier) == ["en-GB", "en-US"])
    }
}

/// A listener the test speaks through.
private final class FakeListener: SpeechListener, @unchecked Sendable {
    private let lock = NSLock()
    private var words: AsyncThrowingStream<Heard, any Error>.Continuation?
    let fails: Bool
    /// What each language makes of the sound, and which one it listened in.
    let other: [HeardLanguage: HeardPhrase]
    private var tongue: [HeardLanguage] = []
    var spoke: [HeardLanguage] { lock.withLock { tongue } }
    init(fails: Bool = false, other: [HeardLanguage: HeardPhrase] = [:]) { self.fails = fails; self.other = other }
    func phrase() async -> SpokenSound? { other.isEmpty ? nil : SpokenSound([], confidence: 0.3) }
    func write(_ sound: SpokenSound, in language: HeardLanguage) async -> HeardPhrase? { other[language] }
    func speak(_ language: HeardLanguage) async { lock.withLock { tongue.append(language) } }

    func listen() async throws -> AsyncThrowingStream<Heard, any Error> {
        if fails { throw MicSource.Failure.noMicrophone }
        let (stream, words) = AsyncThrowingStream.makeStream(of: Heard.self, throwing: (any Error).self)
        lock.withLock { self.words = words }
        return stream
    }
    func say(_ heard: Heard) { _ = lock.withLock { words }?.yield(heard) }
    func breakDown() { lock.withLock { words }?.finish(throwing: MicSource.Failure.didNotStart) }
    var closed: Bool { lock.withLock { stops > 0 } }
    private var stops = 0
    func stop() async { lock.withLock { stops += 1; return words }?.finish() }
}

@Suite("LiveSpeech: when Orbi listens, pauses and stops")
@MainActor
struct LiveSpeechTests {
    @MainActor private final class Diary { var started = 0, words: [String] = [], pauses: [String] = [], final: String? }

    private func make(_ listener: FakeListener?, allowed: Bool = true, breath: Duration = .milliseconds(40), silence: Duration = .seconds(60)) -> (LiveSpeech, Diary) {
        let speech = LiveSpeech(recorder: SpeechDictation(purpose: .answer) { _, _ in "" }, breath: breath, silence: silence, askMicrophone: { allowed }, findListener: { _ in listener })
        let diary = Diary()
        speech.onStart = { diary.started += 1 }
        speech.onWords = { diary.words.append($0) }
        speech.onPause = { diary.pauses.append($0) }
        speech.onFinal = { diary.final = $0 }
        return (speech, diary)
    }

    private func wait(_ until: () -> Bool) async {
        for _ in 0..<500 where !until() { try? await Task.sleep(for: .milliseconds(10)) }
    }

    @Test("Words arrive while talking, a pause hands them over, a tap ends the talk")
    func talk() async {
        let listener = FakeListener()
        let (speech, diary) = make(listener)
        #expect(!speech.listening)
        speech.toggle()
        await wait { speech.listening }
        #expect(speech.live && diary.started == 1)
        listener.say(.tentative("j'ai mal dormi"))
        await wait { !diary.pauses.isEmpty }
        #expect(diary.words == ["j'ai mal dormi"] && diary.pauses == ["j'ai mal dormi"] && diary.final == nil)
        speech.toggle()
        await wait { diary.final != nil }
        #expect(diary.final == "j'ai mal dormi" && !speech.listening && !speech.transcribing)
    }

    @Test("A long silence closes the microphone")
    func silence() async {
        let (speech, diary) = make(FakeListener(), silence: .milliseconds(80))
        speech.toggle()
        await wait { diary.final != nil }
        #expect(diary.final == "" && !speech.listening && speech.error != nil)
    }

    @Test("Without the permission nothing listens")
    func refused() async {
        let (speech, diary) = make(FakeListener(), allowed: false)
        speech.toggle()
        await wait { speech.error != nil }
        #expect(!speech.listening && !speech.preparing && diary.started == 0)
    }

    @Test("Erased, nothing of the talk goes anywhere, and the next one listens")
    func erased() async {
        let listener = FakeListener()
        let (speech, diary) = make(listener, breath: .seconds(60))
        speech.toggle()
        await wait { speech.listening }
        listener.say(.tentative("non, pas ça"))
        await wait { !diary.words.isEmpty }
        speech.drop()
        #expect(!speech.listening && speech.text.all.isEmpty)
        await wait { !speech.transcribing }
        #expect(diary.final == nil && speech.error == nil && listener.closed)
        speech.toggle()
        await wait { speech.listening }
        listener.say(.tentative("un café"))
        await wait { diary.words.count > 1 }
        speech.toggle()
        await wait { diary.final != nil }
        #expect(diary.final == "un café")
    }

    @Test("Leaving ends the talk and keeps its words")
    func left() async {
        let listener = FakeListener()
        let (speech, diary) = make(listener, breath: .seconds(60))
        speech.toggle()
        await wait { speech.listening }
        listener.say(.tentative("je suis fatigué"))
        await wait { !diary.words.isEmpty }
        speech.leave()
        #expect(!speech.listening)
        await wait { diary.final != nil }
        #expect(diary.final == "je suis fatigué")
    }

    @Test("When the phone's recognition breaks down, the microphone is closed and the words are kept")
    func breaksDown() async {
        let listener = FakeListener()
        let (speech, diary) = make(listener, breath: .seconds(60))
        speech.toggle()
        await wait { speech.listening }
        listener.say(.tentative("j'ai mal dormi"))
        await wait { !diary.words.isEmpty }
        listener.breakDown()
        await wait { diary.final != nil }
        #expect(listener.closed && !speech.listening && diary.final == "j'ai mal dormi")
    }
}

/// The same ear in a conversation: the microphone stays open from turn to turn.
@Suite("LiveSpeech: a conversation")
@MainActor
struct LiveConversationTests {
    @MainActor private final class Diary { var turns: [String] = [], silences = 0, ends: [LiveSpeech.End] = [], final: String? }

    private func make(_ listener: FakeListener, silence: Duration = .seconds(60), meter: VoiceMeter = VoiceMeter(), pace: Double = 0.05) -> (LiveSpeech, Diary) {
        // A rest of 3 s is 150 ms here; a test that must speak again before the rest is over takes a slower pace.
        let speech = LiveSpeech(recorder: SpeechDictation(purpose: .answer) { _, _ in "" }, silence: silence, turns: true, pace: pace, meter: meter, askMicrophone: { true }, findListener: { _ in listener })
        let diary = Diary()
        speech.onTurn = { words, _ in diary.turns.append(words) }
        speech.onSilence = { diary.silences += 1 }
        speech.onEnd = { diary.ends.append($0) }
        speech.onFinal = { diary.final = $0 }
        return (speech, diary)
    }

    private func wait(_ until: () -> Bool) async {
        for _ in 0..<500 where !until() { try? await Task.sleep(for: .milliseconds(10)) }
    }

    @Test("A rest hands the turn over, once, and he goes on listening")
    func turns() async {
        let listener = FakeListener()
        let (speech, diary) = make(listener)
        speech.toggle()
        await wait { speech.listening }
        listener.say(.tentative("the first one"))
        await wait { diary.turns.count == 1 }
        #expect(speech.live && speech.text.all.isEmpty && !listener.closed)
        listener.say(.settled("The first one."))
        listener.say(.tentative("close it"))
        await wait { diary.turns.count == 2 }
        #expect(diary.turns == ["the first one", "close it"] && speech.live && diary.final == nil)
    }

    @Test("An \"um\" is no turn, and a long silence is said without closing anything by itself")
    func silence() async {
        let listener = FakeListener()
        let (speech, diary) = make(listener, silence: .milliseconds(150))
        speech.toggle()
        await wait { speech.listening }
        listener.say(.tentative("um"))
        await wait { diary.silences > 0 }
        #expect(diary.turns.isEmpty && diary.silences == 1 && speech.live)
    }

    @Test("The microphone is not there yet: once more, a moment later")
    func early() async {
        @MainActor final class Turn { var count = 0 }
        let turn = Turn(), good = FakeListener()
        let speech = LiveSpeech(recorder: SpeechDictation(purpose: .answer) { _, _ in "" }, turns: true, pace: 0.05, askMicrophone: { true }, findListener: { _ in
            await MainActor.run { turn.count += 1; return turn.count == 1 ? FakeListener(fails: true) : good }
        })
        var ends: [LiveSpeech.End] = []
        speech.onEnd = { ends.append($0) }
        speech.toggle()
        await wait { speech.live }
        #expect(speech.live && turn.count == 2 && ends.isEmpty && speech.error == nil)
    }

    @Test("Spoken in French with an English phone, the turn goes in French, and he listens in French from then on")
    func french() async {
        let listener = FakeListener(other: [.fr: HeardPhrase(language: .fr, words: "j'ai bien dormi cette nuit", confidence: 0.9)])
        let speech = LiveSpeech(recorder: SpeechDictation(purpose: .answer) { _, _ in "" }, turns: true, pace: 0.05, languages: LanguageChoice(app: .en, phone: [.fr]), askMicrophone: { true },
                                findListener: { _ in listener })
        var turns: [String] = []
        speech.onTurn = { words, _ in turns.append(words) }
        speech.toggle()
        await wait { speech.listening }
        listener.say(.tentative("jay be in dormy set nwee"))
        await wait { !turns.isEmpty }
        #expect(turns == ["j'ai bien dormi cette nuit"] && speech.spoken == .fr && listener.spoke == [.fr])
    }

    @Test("At each breath the whole of it so far goes on its way, as one paragraph; the turn ends once")
    func live() async {
        let listener = FakeListener()
        let (speech, diary) = make(listener, pace: 0.5)
        var told: [String] = []
        speech.onLive = { told.append($0) }
        speech.toggle()
        await wait { speech.listening }
        listener.say(.tentative("I slept well"))
        await wait { told.count == 1 }
        listener.say(.tentative("I slept well then two coffees"))
        await wait { told.count == 2 }
        #expect(told == ["I slept well", "I slept well then two coffees"] && diary.turns.isEmpty)
        await wait { !diary.turns.isEmpty }
        #expect(diary.turns == ["I slept well then two coffees"] && told.count == 2)
    }

    @Test("He takes what they went on with after a turn as a sign to wait longer")
    func tooEarly() async {
        let listener = FakeListener()
        let (speech, diary) = make(listener)
        speech.toggle()
        await wait { speech.listening }
        let before = speech.patience.rest
        for words in ["I slept well", "and had eggs", "and a walk"] {
            listener.say(.settled(words))
            await wait { diary.turns.last == words }
            try? await Task.sleep(for: .milliseconds(500))
            speech.cutTooEarly()
        }
        #expect(diary.turns.count == 3 && speech.patience.rest >= SpokenPatience.shortest && before == SpokenPatience.usual && speech.patience.pauses.count >= 2)
    }

    @Test("Paused in the middle of a sentence, the sentence goes; taken by a call, it says so")
    func ends() async {
        let first = FakeListener()
        let (speech, diary) = make(first)
        speech.toggle()
        await wait { speech.listening }
        first.say(.tentative("I had eggs and"))
        await wait { !speech.text.all.isEmpty }
        speech.leave()
        await wait { !diary.ends.isEmpty }
        #expect(diary.turns == ["I had eggs and"] && diary.ends == [.asked] && !speech.busy && speech.error == nil)

        let second = FakeListener()
        let (other, seen) = make(second)
        other.toggle()
        await wait { other.listening }
        await second.stop()
        await wait { !seen.ends.isEmpty }
        #expect(seen.ends == [.cut] && seen.turns.isEmpty && !other.listening)
    }

    @Test("Words from the next table begin no turn; with a voice near the phone they do")
    func room() async {
        let listener = FakeListener(), meter = VoiceMeter()
        for _ in 0..<100 { meter.hear(decibels: -40, seconds: 0.1) }
        let (speech, diary) = make(listener, meter: meter)
        speech.toggle()
        await wait { speech.listening }
        listener.say(.tentative("two beers please"))
        try? await Task.sleep(for: .milliseconds(200))
        listener.say(.tentative("two beers please and the bill"))
        try? await Task.sleep(for: .milliseconds(300))
        #expect(speech.text.all.isEmpty && diary.turns.isEmpty && speech.live)
        for _ in 0..<4 { meter.hear(decibels: -15, seconds: 0.1) }
        listener.say(.turn)
        listener.say(.tentative("I slept well"))
        for _ in 0..<10 { meter.hear(decibels: -40, seconds: 0.1) }
        await wait { !diary.turns.isEmpty }
        #expect(diary.turns == ["I slept well"])
    }

    @Test("What the room says after them does not keep the turn open")
    func roomAfter() async {
        let listener = FakeListener(), meter = VoiceMeter()
        for _ in 0..<40 { meter.hear(decibels: -40, seconds: 0.1) }
        for _ in 0..<4 { meter.hear(decibels: -15, seconds: 0.1) }
        let (speech, diary) = make(listener, meter: meter)
        speech.toggle()
        await wait { speech.listening }
        listener.say(.tentative("I slept well"))
        await wait { !speech.text.all.isEmpty }
        for _ in 0..<40 { meter.hear(decibels: -40, seconds: 0.1) }
        // Somebody else, without an end, every 50 ms: a rest is 150.
        let radio = Task {
            var words = "I slept well"
            while !Task.isCancelled {
                words += " la"
                listener.say(.tentative(words))
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
        await wait { !diary.turns.isEmpty }
        radio.cancel()
        #expect(diary.turns.first?.hasPrefix("I slept well") == true)
    }

    private func talk(_ listener: FakeListener) -> (OrbiTalk, Diary) {
        let (speech, diary) = make(listener)
        let talk = OrbiTalk(speech)
        talk.onTurn = { words, _ in diary.turns.append(words) }
        return (talk, diary)
    }

    @Test("The stop square sends what was said, in the middle of a sentence, and closes the microphone")
    func stops() async {
        let listener = FakeListener()
        let (talk, diary) = talk(listener)
        talk.start()
        await wait { talk.speech.listening }
        listener.say(.tentative("I had eggs and"))
        await wait { !talk.speech.text.all.isEmpty }
        talk.stop()
        #expect(!talk.speech.listening && talk.speech.transcribing && !talk.dropping)
        await wait { !diary.turns.isEmpty && !talk.speech.busy }
        try? await Task.sleep(for: .milliseconds(100))
        #expect(diary.turns == ["I had eggs and"] && listener.closed && !talk.listens && !talk.speech.busy && !talk.missed)
    }

    @Test("Stopped with nothing said: one quiet line and no empty turn; after a turn, not even that")
    func stopsEmpty() async {
        let listener = FakeListener()
        let (talk, diary) = talk(listener)
        talk.start()
        await wait { talk.speech.listening }
        talk.stop()
        await wait { talk.missed }
        #expect(talk.missed && diary.turns.isEmpty && !talk.speech.busy)
        talk.tap()
        #expect(!talk.missed)
        await wait { talk.speech.listening }
        listener.say(.tentative("I slept well"))
        await wait { !diary.turns.isEmpty }
        talk.stop()
        await wait { !talk.speech.busy }
        #expect(diary.turns == ["I slept well"] && !talk.missed && !talk.listens)
    }

    @Test("Thrown away, nothing is sent, and nothing is being written down meanwhile")
    func cancels() async {
        let listener = FakeListener()
        let (talk, diary) = talk(listener)
        talk.start()
        await wait { talk.speech.listening }
        listener.say(.tentative("no, not that"))
        await wait { !talk.speech.text.all.isEmpty }
        talk.drop()
        #expect(talk.dropping && talk.speech.text.all.isEmpty)
        await wait { !talk.speech.busy }
        #expect(diary.turns.isEmpty && !talk.dropping && !talk.missed && listener.closed)
    }
}
