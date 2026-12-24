import Foundation

/// A call to Orbi, as his page sees it: from the middle button, or from a widget, which may come before the app is active (a cold start, the locked screen,
/// Face ID). A change of any of these asks again.
struct OrbiCall: Sendable, Equatable {
    /// How many calls so far.
    let count: Int
    /// The app is in front: before that the microphone cannot open.
    let active: Bool
    /// The choice about Claude is settled, and his page is ready.
    let open: Bool

    /// Whether he listens now. A call that has to wait is not used up.
    func listens(wanted: Bool, shown: Bool) -> Bool { wanted && shown && active && open }
}

/// The conversation by voice (owner, 2026-12-24: "an ambient voice mode; I don't want to click again and again on talking"): one tap starts it, then it goes on
/// by itself until something rests it. Pure: `OrbiTalk` opens and closes the microphone as it says.
struct OrbiVoiceMode: Sendable, Equatable {
    /// Why he does not listen though they talk with him.
    enum Rest: Sendable { case tap, silence }
    /// What keeps the microphone closed for a while: something that sounds, another page over the conversation.
    enum Hold: Sendable { case sound, page }

    private(set) var on = false
    private(set) var rest: Rest?
    private(set) var holds: Set<Hold> = []
    /// One turn said over what sounds.
    private(set) var over = false
    /// With VoiceOver he would hear the phone's own voice: one tap is one turn.
    var single = false

    /// No word for this long, and he rests.
    static let patience: Double = 60
    /// Quiet for this long after telling: the recap, when there is one to give.
    static let recapAfter: Double = 20

    var listens: Bool { on && rest == nil && (holds.isEmpty || (over && !holds.contains(.page))) }

    mutating func start() {
        on = true
        rest = nil
    }

    /// Called by voice: he listens whatever rested him; over something that sounds, for one turn.
    mutating func call() {
        start()
        over = holds.contains(.sound)
    }

    /// On him, or on the microphone.
    mutating func tap() {
        if listens {
            if over { over = false } else { rest = .tap }
            return
        }
        call()
    }

    mutating func silent() { if over { over = false } else { rest = .silence } }

    /// A turn was said.
    mutating func turned() {
        over = false
        if single { rest = .tap }
    }

    mutating func hold(_ hold: Hold, _ holds: Bool) {
        if holds { self.holds.insert(hold) } else { self.holds.remove(hold) }
        if hold == .sound { over = false }
    }

    /// He is closed, the app is left, a call came, the keyboard opened: a tap begins again.
    mutating func off() {
        on = false
        rest = nil
        over = false
    }
}
