import Foundation

/// What Orbi can ask about, by the server's names.
enum LifeTopic: String, CaseIterable, Sendable, Hashable {
    case sleep, work, meals, training, household, kitchen, cooking, budget, coffee

    /// The part of the dial it lights, when it has one.
    var dial: DialKind? {
        switch self {
        case .sleep: return .sleep
        case .work: return .work
        case .meals: return .meal
        case .training: return .training
        case .household, .kitchen, .cooking, .budget, .coffee: return nil
        }
    }

    /// The topics the member already told us about, here or in an earlier questionnaire.
    static func known(_ read: FoodLifeRead) -> Set<LifeTopic> {
        var known: Set<LifeTopic> = read.saved ? [.sleep, .work, .meals, .training] : Set(read.fromAnswers.compactMap(LifeTopic.init(rawValue:)))
        if read.life.household != nil { known.insert(.household) }
        if read.life.kitchen != nil { known.insert(.kitchen) }
        if read.life.cooking != nil { known.insert(.cooking) }
        if read.life.budget != nil { known.insert(.budget) }
        if read.life.lastCoffee != nil { known.insert(.coffee) }
        return known
    }
}

/// The conversation, apart from the microphone and the network: one question at a time, what was understood, what went
/// wrong. It holds a draft; saving is a step of its own that only the member takes.
struct LifeTalkFlow: Equatable, Sendable {
    enum Step: Equatable, Sendable {
        /// "Tell me about an ordinary day": the open question that starts the talk.
        case opening
        case question(LifeTopic)
        case summary
        case saved
    }

    enum Refusal: Equatable, Sendable {
        case consent, aiOff, dailyLimit, unreadable
        case failed(String)
    }

    enum Event: Sendable {
        case said(String)
        case understood(FoodLifeTalk)
        case refused(Refusal)
        case skipped
        /// The member wants to say this part again.
        case again(LifeTopic)
        /// The member put it right by hand.
        case corrected(LifeTopic, FoodLife)
        case finished
        /// From the summary back to telling.
        case more
        case saving
        case saved
    }

    private(set) var life: FoodLife
    private(set) var step: Step = .opening
    /// Waiting for the server, to understand or to save.
    private(set) var busy = false
    /// What was said last, kept until it is understood so it can be sent again.
    private(set) var words: String? = nil
    private(set) var refusal: Refusal? = nil
    /// Done with, as the server sees it: the questions put and the parts already told.
    private(set) var asked: [LifeTopic] = []
    /// The parts told in this talk, the first one first.
    private(set) var told: [LifeTopic] = []
    /// The parts the last answer changed: they light up on the dial.
    private(set) var fresh: [LifeTopic] = []
    private(set) var days: [LifeTopic: [Int]] = [:]
    /// The day the dial shows.
    private(set) var weekday: Int
    /// Counts the answers, so the dial can light the same part twice.
    private(set) var turn = 0
    let known: Set<LifeTopic>

    init(read: FoodLifeRead, weekday: Int) {
        life = read.life
        known = LifeTopic.known(read)
        self.weekday = weekday
    }

    var topic: LifeTopic? {
        if case .question(let topic) = step { return topic }
        return nil
    }

    var changed: Bool { !told.isEmpty }

    /// Only what the member told is on the dial: a default day must not pass for theirs.
    var dial: DialDay {
        let kinds = known.union(told).compactMap(\.dial)
        return DialDay(life.day(weekday: weekday), known: Set(kinds))
    }

    mutating func reduce(_ event: Event) {
        switch event {
        case .said(let text):
            let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty, !busy else { return }
            words = clean
            refusal = nil
            busy = true
        case .understood(let talk):
            busy = false
            take(talk)
        case .refused(let why):
            busy = false
            refusal = why
        case .skipped:
            guard !busy else { return }
            refusal = nil
            words = nil
            fresh = []
            go(nextLocal())
        case .again(let topic):
            guard !busy else { return }
            refusal = nil
            words = nil
            go(topic)
        case .corrected(let topic, let changed):
            guard changed != life else { return }
            life = changed
            tell([topic], on: [])
        case .finished:
            guard !busy else { return }
            refusal = nil
            step = .summary
        case .more:
            guard !busy else { return }
            refusal = nil
            words = nil
            step = .opening
        case .saving:
            refusal = nil
            busy = true
        case .saved:
            busy = false
            step = .saved
        }
    }

    private mutating func take(_ talk: FoodLifeTalk) {
        let topics = talk.changed.compactMap(LifeTopic.init(rawValue:))
        let next = talk.ask.flatMap(LifeTopic.init(rawValue:))
        // Nothing came out of it and the same thing is still open: say so, instead of moving on in silence.
        if topics.isEmpty, step == .opening || (next != nil && next == topic) {
            refusal = .unreadable
            return
        }
        words = nil
        refusal = nil
        life = talk.life
        if !topics.isEmpty {
            tell(topics, on: talk.weekdays)
            // An answer that equals the usual day looks unanswered to the server: naming the part keeps it from asking again.
            for topic in topics where !asked.contains(topic) { asked.append(topic) }
            if !talk.weekdays.isEmpty, !talk.weekdays.contains(weekday) { weekday = talk.weekdays[0] }
        }
        if talk.ask == nil { step = .summary; return }
        // A code this build does not know, or a question already asked, never stops the talk.
        if let next, !asked.contains(next) { go(next) } else { go(nextLocal()) }
    }

    private mutating func tell(_ topics: [LifeTopic], on weekdays: [Int]) {
        for topic in topics {
            if !told.contains(topic) { told.append(topic) }
            if !weekdays.isEmpty { days[topic] = weekdays }
        }
        fresh = topics
        turn += 1
    }

    private func nextLocal() -> LifeTopic? {
        LifeTopic.allCases.first { !asked.contains($0) && !told.contains($0) && !known.contains($0) }
    }

    private mutating func go(_ topic: LifeTopic?) {
        guard let topic else { step = .summary; return }
        if !asked.contains(topic) { asked.append(topic) }
        step = .question(topic)
    }
}
