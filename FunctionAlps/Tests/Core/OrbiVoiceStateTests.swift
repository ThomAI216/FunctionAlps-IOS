import Foundation
import Testing
@testable import FunctionAlps

/// One state for the button, the field and the globe (docs/orbi.md, "The states of a talk").
@Suite("Orbi by voice: what the button and the field show")
struct OrbiVoiceStateTests {
    private func state(opening: Bool = false, listening: Bool = false, said: Bool = false, writing: Bool = false, waiting: Bool = false) -> OrbiVoiceState {
        OrbiVoiceState(.init(opening: opening, listening: listening, said: said, writing: writing, waiting: waiting))
    }

    @Test("Read from what really goes on: words come before thoughts, writing before both")
    func facts() {
        #expect(state() == .resting && state(opening: true) == .opening && state(listening: true) == .listening && state(listening: true, said: true) == .listening)
        #expect(state(writing: true, waiting: true) == .writing && state(waiting: true) == .thinking && state(opening: true, waiting: true) == .thinking)
        // The microphone is open while he thinks; they go on, and he listens.
        #expect(state(listening: true, waiting: true) == .thinking && state(listening: true, said: true, waiting: true) == .listening)
    }

    @Test("A stop sign whenever something can be stopped, and nowhere else")
    func signs() {
        #expect(OrbiVoiceState.resting.sign(typed: false) == .microphone && OrbiVoiceState.resting.sign(typed: true) == .arrow)
        for state in [OrbiVoiceState.opening, .listening, .thinking] {
            #expect(state.sign(typed: false) == .stop && state.sign(typed: true) == .stop)
            #expect(state.after(.tap(typed: false)).act != nil)
        }
        #expect(OrbiVoiceState.writing.sign(typed: true) == .working && OrbiVoiceState.writing.after(.tap(typed: true)).act == nil)
    }

    @Test("A talk from the tap to the answer: stop sends what was said")
    func talk() {
        var state = OrbiVoiceState.resting, acts: [OrbiVoiceState.Act] = []
        for event in [OrbiVoiceState.Event.tap(typed: false), .opened, .tap(typed: false), .words, .answered(listens: false)] {
            let step = state.after(event)
            state = step.state
            if let act = step.act { acts.append(act) }
        }
        #expect(state == .resting && acts == [.listen, .finish])
    }

    @Test("By itself: a rest hands the turn over, and he listens again after the answer")
    func conversation() {
        let thinks = OrbiVoiceState.listening.after(.turn)
        #expect(thinks == .init(state: .thinking) && thinks.state.after(.answered(listens: true)).state == .listening)
    }

    @Test("Nothing said, thrown away, taken by a call: back to rest, and nothing is sent")
    func nothing() {
        #expect(OrbiVoiceState.writing.after(.nothing) == .init(state: .resting))
        #expect(OrbiVoiceState.listening.after(.cancel) == .init(state: .resting, act: .drop))
        for state in [OrbiVoiceState.opening, .listening, .writing] { #expect(state.after(.lost) == .init(state: .resting)) }
        #expect(OrbiVoiceState.thinking.after(.lost).state == .thinking)
    }

    @Test("Stop while he thinks stops the answer; the cross there closes the microphone only")
    func answer() {
        #expect(OrbiVoiceState.thinking.after(.tap(typed: false)) == .init(state: .resting, act: .stopAnswer))
        #expect(OrbiVoiceState.thinking.after(.cancel) == .init(state: .thinking, act: .drop))
        #expect(OrbiVoiceState.resting.after(.tap(typed: true)) == .init(state: .thinking, act: .send))
    }

    @Test("What does not belong to a state changes nothing")
    func strange() {
        #expect(OrbiVoiceState.resting.after(.words) == .init(state: .resting) && OrbiVoiceState.resting.after(.cancel) == .init(state: .resting) && OrbiVoiceState.writing.after(.cancel) == .init(state: .writing))
    }
}

@Suite("Orbi: coming back to a conversation")
struct OrbiLandingTests {
    private let known = OrbiLanding.Extent(page: 700, content: 2400, visit: 1)

    @Test("A page that opens on a conversation goes to its newest turn at every size it takes, and is seen once it is there")
    func opens() {
        var landing = OrbiLanding()
        #expect(!landing.goes(known) && !landing.veiled)
        landing.come(empty: false, built: true)
        #expect(landing.veiled && !landing.goes(.init(page: 0, content: 900)) && !landing.goes(.init(page: 700, content: 0)) && landing.goes(known))
        landing.unveil()
        // A picture came late.
        #expect(!landing.veiled && landing.goes(.init(page: 700, content: 2900, visit: 1)))
    }

    @Test("Once they read, nothing pulls them down; the next time they come, it does")
    func reads() {
        var landing = OrbiLanding()
        landing.come(empty: false, built: true)
        landing.leave()
        #expect(!landing.goes(known) && !landing.veiled)
        landing.come(empty: false, built: false)
        #expect(landing.goes(known) && !landing.veiled)
    }

    @Test("Nothing said yet: the opening stays as it is, and is never hidden")
    func empty() {
        var landing = OrbiLanding()
        landing.come(empty: true, built: true)
        #expect(!landing.goes(known) && !landing.veiled)
    }
}
