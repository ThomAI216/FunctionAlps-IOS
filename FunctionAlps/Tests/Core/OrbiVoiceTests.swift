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

    @Test("They are not done after \"and\", a comma, a number, \"I want\"", arguments: ["I had eggs and", "du riz, du saumon,", "j'ai marché 20", "I want", "Je veux.", "un café avec", "I'd like", "J'ai mangé"])
    func goesOn(_ words: String) { #expect(SpokenTurns.rest(after: words) == SpokenTurns.longRest) }

    @Test("A sentence that is one ends after the short rest", arguments: ["I had eggs and bread.", "The first one", "Non merci", "J'ai bien dormi", "yes"])
    func done(_ words: String) { #expect(SpokenTurns.rest(after: words) == SpokenTurns.rest) }

    @Test("No turn from nothing, an \"um\" or a noise")
    func nothing() {
        for words in ["", "  ", "Um.", "euh… heu", "hmm", "a"] { #expect(!SpokenTurns.isTurn(words), "\(words)") }
        for words in ["oui", "no", "euh un café", "2"] { #expect(SpokenTurns.isTurn(words), "\(words)") }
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
            // For him.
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
