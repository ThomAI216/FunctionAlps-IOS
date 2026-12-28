import Foundation

/// What a talk with him is doing, as the button and the field show it (owner, 2026-12-28: "make them like GPT and Claude; a stop sign when it's recording"). One value
/// for the whole page, read from what the microphone and the question are really doing, so that no sign says more than what is true. He answers in writing: there is
/// no state for a voice of his own.
enum OrbiVoiceState: Sendable, Equatable, CaseIterable {
    /// A microphone, or the arrow once there are words in the field.
    case resting
    /// Between the tap and the sound.
    case opening
    /// The field is a wave, the button a stop square.
    case listening
    /// The microphone is closed, the last words are being written down.
    case writing
    /// The words are with him. In a conversation the microphone may still be open.
    case thinking

    /// What goes on now.
    struct Facts: Sendable, Equatable {
        var opening = false
        var listening = false
        /// They are saying something, more than an "um".
        var said = false
        var writing = false
        var waiting = false
    }

    init(_ facts: Facts) {
        if facts.writing {
            self = .writing
        } else if facts.listening {
            // He thinks though he could hear them; their next words come first.
            self = facts.waiting && !facts.said ? .thinking : .listening
        } else if facts.waiting {
            self = .thinking
        } else {
            self = facts.opening ? .opening : .resting
        }
    }

    enum Sign: Sendable, Equatable { case microphone, arrow, stop, working }

    /// What the button shows. `typed`: there are words in the field.
    func sign(typed: Bool) -> Sign {
        switch self {
        case .resting: typed ? .arrow : .microphone
        case .opening, .listening, .thinking: .stop
        case .writing: .working
        }
    }

    enum Event: Sendable, Equatable {
        /// The button. `typed`: with words in the field.
        case tap(typed: Bool)
        /// The cross in the field: throw it away.
        case cancel
        /// The microphone is open.
        case opened
        /// They rested after a sentence; the microphone stays open.
        case turn
        /// The words are written down.
        case words
        /// The microphone is closed and nothing was said.
        case nothing
        /// `listens`: the conversation goes on by itself.
        case answered(listens: Bool)
        /// A call, another app, no permission.
        case lost
    }

    /// What the page does about it.
    enum Act: Sendable, Equatable {
        case listen, send
        /// What was said so far goes now, and the microphone closes.
        case finish
        /// The microphone closes, and what was said goes nowhere.
        case drop
        /// The answer is not waited for; the microphone closes too.
        case stopAnswer
    }

    struct Step: Sendable, Equatable {
        let state: OrbiVoiceState
        var act: Act?
    }

    func after(_ event: Event) -> Step {
        switch (self, event) {
        case (.resting, .tap(typed: true)): Step(state: .thinking, act: .send)
        case (.resting, .tap(typed: false)): Step(state: .opening, act: .listen)
        case (.opening, .tap), (.opening, .cancel): Step(state: .resting, act: .drop)
        case (.opening, .opened): Step(state: .listening)
        case (.listening, .tap): Step(state: .writing, act: .finish)
        case (.listening, .cancel): Step(state: .resting, act: .drop)
        case (.listening, .turn), (.writing, .words): Step(state: .thinking)
        case (.writing, .nothing): Step(state: .resting)
        case (.thinking, .tap): Step(state: .resting, act: .stopAnswer)
        // The microphone only: he goes on with what they asked.
        case (.thinking, .cancel): Step(state: .thinking, act: .drop)
        case (.thinking, .answered(let listens)): Step(state: listens ? .listening : .resting)
        case (.opening, .lost), (.listening, .lost), (.writing, .lost): Step(state: .resting)
        default: Step(state: self)
        }
    }
}
