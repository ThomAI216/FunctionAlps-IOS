import Foundation
import Testing
@testable import FunctionAlps

/// The conversation by voice (docs/orbi.md): when a turn is over, what a word settles on the page, and when he rests.
@Suite("Orbi by voice: turns")
struct SpokenTurnsTests {
    @Test("What was handed over is never handed over again, whatever the recogniser still says of it")
    func once() {
        var talk = SpokenTurns()
        talk.take(.tentative("two coffees this morning"))
        #expect(talk.cut() == "two coffees this morning" && talk.text.all.isEmpty)
        // The same phrase in its last form, then a new one.
        talk.take(.settled("2 coffees this morning."))
        #expect(talk.text.all.isEmpty)
        talk.take(.tentative("and a walk"))
        #expect(talk.cut() == "and a walk")
    }

    @Test("Words that begin while the old phrase is being settled are kept")
    func joined() {
        var talk = SpokenTurns()
        talk.take(.settled("I slept well."))
        talk.take(.tentative("I had eggs"))
        #expect(talk.cut() == "I slept well. I had eggs")
        talk.take(.tentative("I had eggs and bread"))
        #expect(talk.text.all == "and bread")
        talk.take(.settled("I had eggs and bread"))
        talk.take(.tentative("with butter"))
        #expect(talk.cut() == "and bread with butter")
        // A new round of the older recogniser starts from nothing: nothing of it is taken for the old one.
        talk.take(.turn)
        talk.take(.tentative("yes"))
        #expect(talk.cut() == "yes")
    }

    @Test("A turn cut twice in one long phrase")
    func twice() {
        var talk = SpokenTurns()
        talk.take(.tentative("one coffee"))
        _ = talk.cut()
        talk.take(.tentative("one coffee and tea"))
        #expect(talk.cut() == "and tea")
        talk.take(.tentative("one coffee and tea please now"))
        #expect(talk.cut() == "please now")
    }

    @Test("They are not done after \"and\", a comma, a number, \"I want\"", arguments: ["I had eggs and", "du riz, du saumon,", "j'ai marché 20", "I want", "Je veux.", "un café avec", "I'd like", "J'ai mangé", "ho mangiato", "ich habe", "ein Kaffee und"])
    func goesOn(_ words: String) { #expect(SpokenTurns.goesOn(words)) }

    @Test("A sentence that is one", arguments: ["I had eggs and bread.", "The first one", "Non merci", "J'ai bien dormi", "yes", "ho dormito bene", "ich habe gut geschlafen"])
    func done(_ words: String) { #expect(!SpokenTurns.goesOn(words)) }

    @Test("A list may go on; a sentence with a comma in it is no list; \"that's all\" ends it")
    func lists() {
        #expect(SpokenTurns.lists("I had rice, salmon, some broccoli") && SpokenTurns.lists("J'ai lu, j'ai médité"))
        #expect(!SpokenTurns.lists("I slept well") && !SpokenTurns.lists("When I got up, I had a large breakfast with my brother") && !SpokenTurns.lists("Rice, salmon. I slept well"))
        for words in ["That's all", "ok c'est tout.", "Das ist alles", "È tutto"] { #expect(SpokenTurns.isDone(words), "\(words)") }
        #expect(!SpokenTurns.isDone("That's all I had for lunch"))
    }

    @Test("Phrases of one turn, each in its language, are one sentence; what comes too late is not written into the next turn")
    func phrases() throws {
        var talk = SpokenTurns()
        talk.take(.tentative("jay fay leg day"))
        let place = talk.breathe(.en), first = try #require(place), turn = talk.turn
        talk.take(.tentative("jay fay leg day and then rowing for a long time"))
        #expect(talk.text.all == "jay fay leg day and then rowing for a long time")
        talk.write("j'ai fait leg day", .fr, at: first, in: turn)
        #expect(talk.text.all == "j'ai fait leg day and then rowing for a long time")
        _ = talk.breathe(.en)
        let nothing = talk.breathe(.en)
        #expect(talk.language == .en && nothing == nil)
        #expect(talk.cut() == "j'ai fait leg day and then rowing for a long time")
        talk.write("trop tard", .fr, at: 0, in: turn)
        #expect(talk.text.all.isEmpty && talk.language == nil)
        talk.take(.settled("jay fay leg day and then rowing for a long time"))
        #expect(talk.text.all.isEmpty)
    }

    @Test("No turn from nothing, an \"um\" or a noise")
    func nothing() {
        for words in ["", "  ", "Um.", "euh… heu", "hmm", "a"] { #expect(!SpokenTurns.isTurn(words), "\(words)") }
        for words in ["oui", "no", "euh un café", "2"] { #expect(SpokenTurns.isTurn(words), "\(words)") }
    }
}

@Suite("Orbi by voice: patience")
struct SpokenPatienceTests {
    @Test("Longer than before, longer still when the sentence is not finished, short for a word that settles something")
    func usual() {
        let patience = SpokenPatience()
        #expect(patience.rest(after: "I slept well") == 3 && patience.rest(after: "I slept well and") == 4.5 && patience.rest(after: "I had rice, salmon, broccoli") == 4.5)
        #expect(patience.rest(after: "I had rice and salmon, and that's all.") == SpokenPatience.done && patience.rest(after: "Voilà, c'est tout") < 1)
        #expect(patience.rest(after: "yes", command: true) < 2)
    }

    @Test("It follows this person's own pauses, between two and a half and five seconds, and forgets old ones")
    func own() {
        var quick = SpokenPatience(), slow = SpokenPatience()
        for _ in 0..<4 { quick.learn(0.5); slow.learn(3.4) }
        #expect(quick.rest == 2.5 && slow.rest > 4 && slow.rest <= 5 && slow.rest(after: "and") > slow.rest)
        slow.learn(30)
        #expect(slow.rest == 5)
        for _ in 0..<SpokenPatience.kept { slow.learn(0.6) }
        #expect(slow.rest == 2.5)
        // A turn said in one breath teaches nothing.
        var none = SpokenPatience()
        none.learn(0.1)
        #expect(none == SpokenPatience())
    }

    @Test("One long pause is respected at once")
    func once() {
        var patience = SpokenPatience()
        patience.learn(3)
        #expect(patience.rest > 3)
    }
}

@Suite("Orbi by voice: which language")
struct LanguageChoiceTests {
    private func heard(_ language: HeardLanguage, _ words: String, _ confidence: Double?) -> HeardPhrase { HeardPhrase(language: language, words: words, confidence: confidence) }

    @Test("The small words of four languages")
    func guess() {
        let said: [(HeardLanguage, String)] = [
            (.en, "I slept well and I had a coffee with my brother"), (.fr, "J'ai bien dormi et j'ai pris un café avec mon frère"),
            (.it, "Ho dormito bene e poi ho fatto una passeggiata con mio fratello"), (.de, "Ich habe gut geschlafen und dann einen Kaffee mit meinem Bruder getrunken"),
        ]
        for (language, words) in said {
            let shares = LanguageGuess.shares(words)
            #expect(shares.max { $0.value < $1.value }?.key == language, "\(language) \(shares)")
            #expect((LanguageGuess.weave(heard(language, words, nil)) ?? 0) > 0.6, "\(language)")
        }
        #expect(LanguageGuess.shares("Bircher").isEmpty && LanguageGuess.weave(heard(.en, "leg day", nil)) == nil)
    }

    @Test("Each language wins over the phone's when it is the one spoken")
    func each() {
        let choice = LanguageChoice(app: .en, phone: [.en, .fr])
        #expect(choice.best([heard(.en, "jay be in dormy", 0.42), heard(.fr, "j'ai bien dormi", 0.9)])?.language == .fr)
        #expect(choice.best([heard(.en, "oh dorm eat oh", 0.38), heard(.fr, "au dormir tôt", 0.45), heard(.it, "ho dormito bene", 0.88)])?.language == .it)
        #expect(choice.best([heard(.en, "ish hah be goot", 0.35), heard(.fr, "il a bougé", 0.4), heard(.de, "ich habe gut geschlafen", 0.86)])?.language == .de)
        #expect(choice.best([heard(.en, "I slept well last night", 0.88), heard(.fr, "Aïe slip ouèl", 0.4)])?.language == .en)
        // Nearly the same: the one they speak now stays.
        #expect(choice.best([heard(.en, "OK", 0.8), heard(.fr, "OK", 0.82)])?.language == .en)
        #expect(choice.best([heard(.en, "", nil)]) == nil)
    }

    @Test("Sure of it, nobody else is asked; not sure, the likely ones are, three at most; the fourth only when all are lost")
    func asks() {
        let choice = LanguageChoice(app: .en, phone: [.fr], lately: [.de])
        #expect(choice.order == [.en, .fr, .de, .it])
        #expect(choice.next(after: [heard(.en, "I slept well and I had a coffee", 0.93)]) == nil)
        #expect(choice.next(after: [heard(.en, "jay be in", 0.6)]) == .fr)
        #expect(choice.next(after: [heard(.en, "jay be in", 0.6), heard(.fr, "j'ai bien dormi", 0.9)]) == nil)
        let three = [heard(.en, "a", 0.6), heard(.fr, "b", 0.62), heard(.de, "c", 0.55)]
        #expect(choice.next(after: three) == nil)
        #expect(choice.next(after: three.map { heard($0.language, $0.words, 0.3) }) == .it)
        #expect(choice.next(after: HeardLanguage.allCases.map { heard($0, "x", 0.1) }) == nil)
    }

    @Test("Mixed speech: he changes over with a phrase, not with a word")
    func mixed() {
        var choice = LanguageChoice(app: .fr)
        choice.speaks(heard(.en, "OK", 0.9))
        #expect(choice.now == .fr)
        choice.speaks(heard(.en, "then I did my leg day", 0.9))
        #expect(choice.now == .en && choice.order.prefix(2) == [.en, .fr])
        choice.speaks(heard(.fr, "et après j'ai mangé", 0.9))
        #expect(choice.now == .fr)
    }

    @Test("It begins with the app's language, unless they spoke another one twice in a row")
    func begins() {
        #expect(LanguageChoice(app: .en, lately: [.fr, .en]).now == .en && LanguageChoice(app: .en, lately: [.fr, .fr]).now == .fr)
        #expect(LanguageChoice(app: .en, lately: [.fr, .fr]).order.prefix(2) == [.fr, .en])
    }
}

@Suite("Orbi by voice: rest and resume")
struct OrbiVoiceModeTests {
    @Test("One tap starts it, the next pauses, another resumes; nothing listens before")
    func taps() {
        var mode = OrbiVoiceMode()
        #expect(!mode.listens)
        mode.tap()
        mode.turned()
        #expect(mode.listens)
        mode.tap()
        #expect(!mode.listens && mode.rest == .tap)
        mode.tap()
        #expect(mode.listens)
    }

    @Test("With no word he rests until a tap")
    func silence() {
        var mode = OrbiVoiceMode()
        mode.start()
        mode.silent()
        #expect(!mode.listens && mode.rest == .silence && mode.on)
        mode.tap()
        #expect(mode.listens)
    }

    @Test("He does not listen over what sounds; a tap is one turn over it; closed, he listens again")
    func sound() {
        var mode = OrbiVoiceMode()
        mode.start()
        mode.hold(.sound, true)
        #expect(!mode.listens)
        mode.tap()
        #expect(mode.listens)
        mode.turned()
        #expect(!mode.listens)
        mode.tap()
        mode.silent()
        #expect(!mode.listens && mode.rest == nil)
        mode.hold(.sound, false)
        #expect(mode.listens)
    }

    @Test("Paused before the sound, he stays paused after it; never behind another page")
    func holds() {
        var mode = OrbiVoiceMode()
        mode.start()
        mode.tap()
        mode.hold(.sound, true)
        mode.hold(.sound, false)
        #expect(!mode.listens)
        mode.tap()
        mode.hold(.page, true)
        #expect(!mode.listens)
        mode.hold(.page, false)
        #expect(mode.listens)
    }

    @Test("Off is off: closing a video does not open the microphone")
    func off() {
        var mode = OrbiVoiceMode()
        mode.start()
        mode.hold(.sound, true)
        mode.off()
        mode.hold(.sound, false)
        #expect(!mode.listens && !mode.on)
    }

    @Test("A call from a widget waits until the app is in front and the choice is settled, and is not used up meanwhile")
    func calls() {
        for active in [false, true] {
            for open in [false, true] {
                #expect(OrbiCall(count: 1, active: active, open: open).listens(wanted: true, shown: true) == (active && open))
            }
        }
        let ready = OrbiCall(count: 1, active: true, open: true)
        #expect(!ready.listens(wanted: false, shown: true) && !ready.listens(wanted: true, shown: false))
        // Each step on the way asks again, and so does a second call while he is open.
        #expect(OrbiCall(count: 1, active: false, open: true) != ready && OrbiCall(count: 1, active: true, open: false) != ready && OrbiCall(count: 2, active: true, open: true) != ready)
    }

    @Test("Called, he listens whatever rested him; over something that sounds, for one turn")
    func called() {
        var mode = OrbiVoiceMode()
        mode.start()
        mode.silent()
        mode.call()
        #expect(mode.listens)
        // Called while he listens already: he goes on.
        mode.call()
        #expect(mode.listens)
        mode.hold(.sound, true)
        mode.call()
        #expect(mode.listens)
        mode.turned()
        #expect(!mode.listens)
    }

    @Test("With VoiceOver one tap is one turn")
    func single() {
        var mode = OrbiVoiceMode()
        mode.single = true
        mode.tap()
        #expect(mode.listens)
        mode.turned()
        #expect(!mode.listens)
    }
}

@Suite("Orbi by voice: what a word settles")
struct OrbiSpokenTests {
    private let began = Date(timeIntervalSince1970: 1000)
    private func waits(_ ref: String, _ ago: Double, spoken: Bool = true) -> OrbiInView.Waits { .init(ref: ref, since: began.addingTimeInterval(-ago), spoken: spoken) }

    @Test("Read when they are all that was said")
    func read() {
        let all: [(String, OrbiSpoken?)] = [
            ("Yes, please.", .yes), ("Oui, vas-y", .yes), ("D'accord", .yes), ("Non merci", .no), ("The first one", .nth(1)), ("I'll take the second one, please", .nth(2)), ("Je prends la deuxième", .nth(2)),
            ("Numéro deux", .nth(2)), ("Close it", .close), ("Ferme ça", .close), ("Next step", .next), ("Étape suivante", .next), ("Pause", .pause), ("Arrête d'écouter", .pause),
            ("Ja, bitte", .yes), ("Sì, grazie", .yes), ("Nein danke", .no), ("Das zweite", .nth(2)), ("Vorrei il primo", .nth(1)), ("Weiter", .next), ("Zurück", .back), ("Schließen", .close), ("Chiudi", .close),
            // For him.
            ("Zwei Kaffee", nil), ("Il secondo ma più corto", nil), ("Ich will das nicht", nil),
            ("Two", nil), ("Two coffees", nil), ("The salmon", nil), ("Something else", nil), ("Yes but without onions", nil), ("The first one but shorter", nil), ("I stopped at the second shop", nil),
        ]
        for (words, wanted) in all { #expect(OrbiSpoken.read(words) == wanted, "\(words)") }
    }

    @Test("A yes confirms one thing, that stood there before they spoke, and that may be said")
    func yes() {
        #expect(OrbiInView(waits: [waits("a", 5)]).settle("yes", began: began) == .confirm("a"))
        #expect(OrbiInView(waits: [waits("a", 5), waits("b", 5)]).settle("yes", began: began) == .send)
        #expect(OrbiInView(waits: [waits("a", -1)]).settle("yes", began: began) == .send)
        #expect(OrbiInView(waits: [waits("a", 5, spoken: false)]).settle("yes", began: began) == .send)
        #expect(OrbiInView().settle("yes", began: began) == .send)
        // Leaving it needs no finger.
        #expect(OrbiInView(waits: [waits("a", 5, spoken: false)]).settle("no", began: began) == .decline("a"))
    }

    @Test("The second is the second answer, else the second thing; one that is not there is for him")
    func ranks() {
        let choices: [OrbiAsk.Choice] = [.init(key: "bed", label: "In bed"), .init(key: "sofa", label: "On the sofa")]
        let things: [OrbiInView.Thing] = [.init(ref: "a", index: 0), .init(ref: "a", index: 1)]
        #expect(OrbiInView(choices: choices, things: things).settle("the second", began: began) == .answer(choices[1]))
        #expect(OrbiInView(things: things).settle("the second", began: began) == .start(things[1]))
        #expect(OrbiInView(things: things).settle("the third", began: began) == .send)
        #expect(OrbiInView(things: things, open: .other).settle("the second", began: began) == .send)
    }

    @Test("Close, next and back are about what is open")
    func open() {
        #expect(OrbiInView(open: .other).settle("close it", began: began) == .close && OrbiInView().settle("close it", began: began) == .send)
        #expect(OrbiInView(open: .steps).settle("next step", began: began) == .next && OrbiInView(open: .other).settle("next step", began: began) == .send)
        #expect(OrbiInView(open: .steps).settle("back", began: began) == .back && OrbiInView().settle("pause", began: began) == .pause)
    }

    @Test("A card that asks anew, or whose content changed, is not the one they said yes to")
    func since() throws {
        var conversation = OrbiConversation()
        conversation.said("I paid 84")
        let ref = try #require(conversation.received(OrbiReply(acts: [OrbiAct(type: .spent)])).first?.ref)
        conversation.set(ref, state: .asks, result: .spent(OrbiSpent(chf: 84)), now: began)
        #expect(conversation.waiting.map(\.since) == [began])
        conversation.set(ref, result: .spent(OrbiSpent(chf: 85)), now: began.addingTimeInterval(9))
        #expect(conversation.waiting.map(\.since) == [began.addingTimeInterval(9)])
        conversation.set(ref, state: .declined)
        #expect(conversation.waiting.isEmpty)
    }

    @Test("Said in two breaths it is one sentence on the page, and in what he is told")
    func oneSentence() {
        var conversation = OrbiConversation()
        conversation.said("I had eggs")
        conversation.reword(said: "I had eggs and bread")
        #expect(conversation.exchanges.map(\.said) == ["I had eggs and bread"])
        _ = conversation.received(OrbiReply(say: "Noted."))
        // Answered: what comes now is another turn.
        conversation.reword(said: "no")
        #expect(conversation.exchanges.first?.said == "I had eggs and bread")
    }
}
