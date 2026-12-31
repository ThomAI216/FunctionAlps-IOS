import AVFoundation
import Foundation
import Observation

/// Orbi's ear for the check-in: the words arrive while the member talks, written down by the phone itself.
/// On a phone that cannot, `SpeechDictation` records as before and the words arrive once, at the end.
/// It listens only after a tap, and stops by itself after a long silence, after five minutes, and when the app is left.
/// In a conversation (`turns`) the microphone stays open instead: each rest in the talk hands a turn over (`onTurn`), and the five minutes begin again.
/// Words count when somebody near the phone says them (`SpeechGate`): a café neither begins a turn nor keeps one open.
@MainActor
@Observable
final class LiveSpeech {
    private(set) var text = SpokenText()
    /// Between the tap and the microphone: a permission question, or the listener getting ready.
    private(set) var preparing = false
    /// The words show while the member talks.
    private(set) var live = false
    private var finishing = false
    private var problem: String?

    /// The words are new again after a tap.
    var onStart: () -> Void = {}
    /// At every new word, with everything said so far.
    var onWords: (String) -> Void = { _ in }
    /// The member took a breath.
    var onPause: (String) -> Void = { _ in }
    /// The talk is over. Empty when nothing was heard.
    var onFinal: (String) -> Void = { _ in }

    /// In a conversation: a turn, and when its first word was heard.
    var onTurn: (String, Date) -> Void = { _, _ in }
    /// In a conversation: everything said so far, at each breath and every few seconds of steady talk, long before the turn is over. In the language it was said in.
    var onLive: (String) -> Void = { _ in }
    static let steady: Double = 5
    /// The language the last turn was said in, when it is known.
    private(set) var spoken: HeardLanguage?
    /// In a conversation: a word that settles something by itself ("yes", "the second one") needs no long wait.
    var isCommand: (String) -> Bool = { _ in false }
    /// In a conversation: nothing was said for this many seconds, once for each rest.
    var onQuiet: () -> Void = {}
    static let quiet: Double = 20
    /// In a conversation: no word for `silence`.
    var onSilence: () -> Void = {}
    /// The microphone is closed: asked to, taken by a call or another app, or it could not open. `recorder`: this phone cannot write live words down.
    enum End: Sendable { case asked, cut, refused, recorder }
    var onEnd: (End) -> Void = { _ in }

    /// How long the talk rests before it counts as a pause, and before the microphone closes by itself.
    static let breath: Duration = .milliseconds(1100)
    static let silence: Duration = .seconds(30)
    static let secondTry: Double = 0.5

    private let recorder: SpeechDictation
    private let askMicrophone: @Sendable () async -> Bool
    private let findListener: @Sendable (HeardLanguage?) async -> (any SpeechListener)?
    private let breath: Duration
    private let silence: Duration
    private let turns: Bool
    /// How long after the end of a turn they went on.
    private var early: Double?
    /// For the tests: a rest of the talk, times this.
    private let pace: Double
    /// What the microphone measures: a voice near the phone, or only the room.
    private let meter: VoiceMeter
    /// Since when words come with nobody near.
    private var strangers: Date?
    /// They are not kept longer than this.
    static let room = 3.0
    private var talk = SpokenTurns()
    /// The first word of what is being said, and the latest.
    private var since: Date?
    private var latest: Date?
    /// What went to `onLive` last, and when.
    private var told = ""
    private var toldAt = Date.distantPast
    /// The longest pause inside this turn, and the one that ended the turn before too early.
    private var pause = 0.0
    private(set) var patience: SpokenPatience
    /// Which languages hear a phrase, in a conversation. Nil: only the one that listens.
    private var languages: LanguageChoice?
    /// Phrases still being heard again, one after the other.
    private var readings = 0
    private var reading: Task<Void, Never>?
    /// A phrase is over after this rest.
    static let breathing = 0.9
    /// How long a turn waits at most for its languages.
    static let languagesMost = 1.6
    private var listener: (any SpeechListener)?
    private var resting: Task<Void, Never>?
    private var limit: Task<Void, Never>?
    /// Bumped by `cancel()`, so a start still waiting does not open the microphone.
    private var token = 0
    /// What is still being heard goes nowhere (`drop`).
    private var dropped = false

    init(recorder: SpeechDictation, breath: Duration = LiveSpeech.breath, silence: Duration = LiveSpeech.silence, turns: Bool = false, pace: Double = 1, languages: LanguageChoice? = nil, patience: SpokenPatience = SpokenPatience(), meter: VoiceMeter = .shared,
         askMicrophone: @escaping @Sendable () async -> Bool = { await AVAudioApplication.requestRecordPermission() },
         findListener: @escaping @Sendable (HeardLanguage?) async -> (any SpeechListener)? = { await SpeechListeners.best($0?.rawValue ?? ConsentLogic.locale()) }) {
        self.recorder = recorder
        self.breath = breath
        self.silence = silence
        self.turns = turns
        self.pace = pace
        self.languages = languages
        self.patience = patience
        self.meter = meter
        self.askMicrophone = askMicrophone
        self.findListener = findListener
        recorder.onFinal = { [weak self] words in
            guard let self else { return }
            text.take(.settled(words))
            onWords(text.all)
            onFinal(text.all)
        }
    }

    var listening: Bool { live || recorder.listening }
    /// The microphone is closed and the last words are on their way.
    var transcribing: Bool { finishing || recorder.transcribing }
    var error: String? { problem ?? recorder.error }
    /// How loud the voice is now, 0…1, for Orbi's globe.
    var level: Double { live ? meter.level : recorder.level }
    /// Its last moments, for the wave in the field.
    var bars: [Double] { live ? meter.bars : recorder.bars }

    func toggle() {
        if preparing || transcribing { return }
        if listening { stop() } else { Task { await start() } }
    }

    /// The microphone is open, or opening, or closing.
    var busy: Bool { preparing || listening || transcribing }

    /// "Done": the turn ends now, and he goes on listening.
    func finishTurn() { if turns, live { cut() } else { stop() } }

    /// Something happened that is worth their time: the silence is counted anew.
    func stir() { if turns, live, text.all.isEmpty { rest(true) } }

    /// Ends the talk; what was said is kept.
    func stop() {
        if recorder.listening { recorder.toggle(); return }
        guard live, let listener else { return }
        live = false
        finishing = true
        rest(false)
        Task { await listener.stop() }
    }

    /// The page is left: a microphone still opening never does, and an open one ends the talk.
    func leave() {
        token += 1
        preparing = false
        stop()
    }

    /// "Erase": the microphone closes, and nothing of this talk is written down or sent.
    func drop() {
        token += 1
        preparing = false
        problem = nil
        text = SpokenText()
        if recorder.listening { recorder.cancel(); return }
        guard live, let listener else { return }
        dropped = true
        live = false
        finishing = true
        rest(false)
        Task { await listener.stop() }
    }

    private func start() async {
        problem = nil
        preparing = true
        let mine = token
        guard await askMicrophone() else {
            guard mine == token else { return }
            preparing = false
            problem = String(localized: "track.voice.micDenied", defaultValue: "The microphone isn't allowed. You can enable it in Settings, or type your answer.")
            onEnd(.refused)
            return
        }
        let found = await findListener(languages?.now)
        guard mine == token else { return }
        text = SpokenText()
        talk = SpokenTurns()
        strangers = nil
        since = nil
        latest = nil
        pause = 0
        onStart()
        guard var found else { preparing = false; record(); return }
        do {
            let words: AsyncThrowingStream<Heard, any Error>
            do { words = try await found.listen() } catch where turns {
                // Just called from the locked screen, the phone may not give the microphone yet: once more, a moment later.
                Log.data.error("speech.early: \(String(describing: error), privacy: .public)")
                try? await Task.sleep(for: .seconds(Self.secondTry * pace))
                let next = await findListener(languages?.now)
                guard mine == token else { return }
                if let next { found = next }
                words = try await found.listen()
            }
            guard mine == token else { await found.stop(); return }
            preparing = false
            listener = found
            live = true
            rest(true)
            startLimit()
            Task { await follow(words) }
        } catch {
            Log.data.error("speech.start: \(String(describing: error), privacy: .public)")
            guard mine == token else { return }
            preparing = false
            record()
        }
    }

    private func record() {
        if turns { onEnd(.recorder) }
        if !recorder.listening { recorder.toggle() }
        if turns { awaitEnd() }
    }

    /// A phone that writes nothing down while they talk still hears when they have finished. With no voice at all the recording is thrown away.
    private func awaitEnd() {
        let rest = SpokenPatience.longest, most = SpeechDictation.storySeconds
        let silence: Double = Double(self.silence.components.seconds)
        resting?.cancel()
        resting = Task { [weak self] in
            var began = false, tries = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled, let self else { return }
                guard recorder.listening else {
                    tries += 1
                    if began || recorder.error != nil || tries > 300 { return }
                    continue
                }
                began = true
                switch recorder.phase(rest: rest, most: most) {
                case .over: recorder.toggle(); return
                case .waiting where recorder.heardFor >= silence: recorder.cancel(); return
                case .waiting, .speaking, .tooLong: break
                }
            }
        }
    }

    private func startLimit() {
        limit?.cancel()
        limit = Task { [weak self] in
            try? await Task.sleep(for: .seconds(SpeechDictation.storySeconds))
            guard !Task.isCancelled, let self else { return }
            if turns { cut() } else { stop() }
        }
    }

    // MARK: Turns

    /// Hands over what was said since the last turn; the microphone stays open.
    private func cut() {
        spoken = talk.language ?? languages?.now
        if languages != nil, let spoken, SpokenTurns.isTurn(text.all) { LanguagesLately.add(spoken) }
        let words = talk.cut(), began = since ?? Date()
        patience.learn(pause)
        if languages != nil { patience.write() }
        settle()
        if SpokenTurns.isTurn(words) { onTurn(words, began) }
    }

    private func settle() {
        text = SpokenText()
        since = nil
        strangers = nil
        pause = 0
        told = ""
        startLimit()
        rest(true)
        let listener = self.listener
        Task { await listener?.turn() }
    }

    private func take(_ heard: Heard) {
        guard turns else { text.take(heard); return }
        let before = text.all
        talk.take(heard)
        if before.isEmpty, isRoom() { return }
        let now = Date(), after = talk.text
        if after.all != before {
            if before.isEmpty { since = now; early = latest.map { now.timeIntervalSince($0) } } else if let latest { pause = max(pause, now.timeIntervalSince(latest)) }
            latest = now
            if before.isEmpty { toldAt = now }
        }
        text = after
        // Somebody who does not breathe is heard as well.
        if now.timeIntervalSince(toldAt) > Self.steady * pace { tell() }
    }

    /// The first words of a turn with nobody near the phone are the room's (a table behind, a radio): they wait a moment for a voice, then they are forgotten.
    private func isRoom() -> Bool {
        guard !meter.near(within: VoiceMeter.first), !talk.text.all.isEmpty else { strangers = nil; return false }
        let from = strangers ?? Date()
        strangers = from
        if Date().timeIntervalSince(from) > Self.room * pace {
            _ = talk.cut()
            strangers = nil
        }
        return true
    }

    /// The turn before was cut too early: they went on with the same sentence. He waits longer for this person from now on.
    func cutTooEarly() {
        guard let early, early < SpokenPatience.longest * 1.6 else { return }
        patience.learn(early)
        if languages != nil { patience.write() }
        self.early = nil
    }

    // MARK: Languages

    /// A breath: the phrase is heard again in the other languages, on the phone, and stands in the one that understood it best. Its words are shown meanwhile.
    private func breathe() {
        guard languages != nil, let listener, let now = languages?.now, let place = talk.breathe(now) else { tell(); return }
        let turn = talk.turn, live = talk.phrases[place].words, before = reading
        readings += 1
        reading = Task { [weak self] in
            await before?.value
            await self?.read(live, now, place, turn, listener)
            guard let self else { return }
            readings -= 1
            if turn == talk.turn { tell() }
        }
    }

    private func tell() {
        let words = text.all
        guard words != told, SpokenTurns.isTurn(words) else { return }
        told = words
        toldAt = Date()
        spoken = talk.language ?? languages?.now
        onLive(words)
    }

    private func read(_ live: String, _ now: HeardLanguage, _ place: Int, _ turn: Int, _ listener: any SpeechListener) async {
        guard let sound = await listener.phrase(), var choice = languages else { return }
        var heard: [HeardPhrase] = []
        // Where the phone does not say how sure it was, the first language hears it again as well.
        if let sure = sound.confidence { heard.append(HeardPhrase(language: now, words: live, confidence: sure)) }
        while let next = choice.next(after: heard) { heard.append(await listener.write(sound, in: next) ?? HeardPhrase(language: next, words: "", confidence: nil)) }
        if sound.confidence == nil, heard.allSatisfy(\.words.isEmpty) { return }
        guard let best = choice.best(heard) else { return }
        // Languages and how sure each was, never a word: what the numbers of `LanguageChoice` are set by.
        let line = heard.map { "\($0.language.rawValue) \(Int(($0.confidence ?? 0) * 100))" }.joined(separator: ", ") + " -> " + best.language.rawValue
        Log.data.info("speech.language \(line, privacy: .public)")
        if best.language != now {
            talk.write(best.words, best.language, at: place, in: turn)
            if turn == talk.turn, live != best.words { text = talk.text }
        }
        choice.speaks(best)
        guard choice.now != languages?.now else { languages = choice; return }
        languages = choice
        await listener.speak(choice.now)
    }

    private func follow(_ words: AsyncThrowingStream<Heard, any Error>) async {
        var failed = false
        do {
            for try await heard in words where !dropped {
                let before = text.all
                take(heard)
                guard text.all != before else { continue }
                onWords(text.all)
                // What the room says does not keep the microphone open.
                if live, before.isEmpty || meter.near() { rest(true) }
            }
        } catch {
            Log.data.error("speech.listen: \(String(describing: error), privacy: .public)")
            failed = true
        }
        let cutShort = live
        rest(false)
        limit?.cancel()
        // Whatever ended the words, the microphone is closed before Orbi stops showing that he listens, and before a recording opens it again.
        await listener?.stop()
        live = false
        finishing = false
        listener = nil
        if dropped { dropped = false; text = SpokenText(); onEnd(.asked); return }
        // The phone could not after all, and nothing was lost yet: the recording takes over.
        if failed, cutShort, text.all.isEmpty { record(); return }
        if turns {
            spoken = talk.language ?? languages?.now
            let words = text.all, began = since ?? Date()
            text = SpokenText()
            if SpokenTurns.isTurn(words) { onTurn(words, began) }
            onEnd(cutShort ? .cut : .asked)
            return
        }
        if text.all.isEmpty { problem = String(localized: "food.voice.empty", defaultValue: "No speech detected · try again.") }
        onFinal(text.all)
    }

    /// Counts from the latest word: first a pause, then the end.
    private func rest(_ on: Bool) {
        resting?.cancel()
        guard on else { resting = nil; return }
        let breath = self.breath, silence = self.silence
        if turns { restInConversation(); return }
        resting = Task { [weak self] in
            try? await Task.sleep(for: breath)
            guard !Task.isCancelled, let self else { return }
            if !text.all.isEmpty { onPause(text.all) }
            try? await Task.sleep(for: silence)
            guard !Task.isCancelled else { return }
            stop()
        }
    }

    /// A breath, then the end of the turn; with no word at all, first the quiet, then the end of his patience.
    private func restInConversation() {
        let said = text.all, silence = self.silence, pace = self.pace
        guard SpokenTurns.isTurn(said) else {
            resting = Task { [weak self] in
                let quiet: Duration = .seconds(Self.quiet * pace)
                try? await Task.sleep(for: min(quiet, silence))
                guard !Task.isCancelled else { return }
                if quiet < silence {
                    self?.onQuiet()
                    try? await Task.sleep(for: silence - quiet)
                    guard !Task.isCancelled else { return }
                }
                self?.onSilence()
            }
            return
        }
        let wait: Double = patience.rest(after: said, command: isCommand(said))
        resting = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.breathing * pace))
            guard !Task.isCancelled, let self else { return }
            breathe()
            if SpokenTurns.goesOn(said) { onPause(said) }
            try? await Task.sleep(for: .seconds((wait - Self.breathing) * pace))
            // The words in the right language, and those of a voice that still sounds, if it takes no longer than this.
            var waited = 0.0
            while readings > 0 || meter.speaking, waited < Self.languagesMost, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(50))
                waited += 0.05
            }
            guard !Task.isCancelled else { return }
            cut()
        }
    }

    #if DEBUG
    /// The screenshots' talk; no microphone.
    func showcase(_ words: String, listening: Bool) {
        text = SpokenText()
        text.take(.tentative(words))
        live = listening
        for place in 0..<90 { meter.hear(decibels: place % 7 == 0 ? -62 : -32 + 14 * sin(Double(place) * 0.9), seconds: VoiceWave.step) }
    }
    #endif
}
