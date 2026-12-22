import Foundation
import Observation

/// The microphone and the service around `LifeTalkFlow`. Sending happens on the member's own tap; saving is a second one.
@MainActor
@Observable
final class LifeTalkModel {
    enum Phase: Equatable { case loading, ready, failed(String) }

    private(set) var phase: Phase = .loading
    private(set) var flow: LifeTalkFlow?
    /// What is typed, or the words of an answer that did not get through.
    var typed = ""
    /// The part of the dial that lights up after an answer.
    private(set) var lit: DialKind?
    private(set) var dictation: SpeechDictation?

    @ObservationIgnored private var service: FoodLifeService?
    @ObservationIgnored private var auth: AuthService?

    var listening: Bool { dictation?.listening ?? false }
    var waiting: Bool { (dictation?.transcribing ?? false) || (flow?.busy ?? false) }

    func load(_ dependencies: AppDependencies) async {
        guard flow == nil else { return }
        phase = .loading
        service = dependencies.foodLife
        auth = dependencies.auth
        if dictation == nil {
            let meals = dependencies.meals
            let microphone = SpeechDictation(purpose: .answer, maxSeconds: SpeechDictation.storySeconds) { audio, mime in try await meals.transcribe(audio: audio, mimeType: mime) }
            microphone.onFinal = { [weak self] words in
                guard let self else { return }
                Task { await self.send(words) }
            }
            dictation = microphone
        }
        do {
            let read = try await dependencies.foodLife.loadLife()
            flow = LifeTalkFlow(read: read, weekday: PlanDates.isoWeekday(Date()))
            phase = .ready
        } catch {
            guard !Task.isCancelled else { return }
            phase = .failed(await words(for: error))
        }
    }

    func microphone() {
        guard flow?.busy == false else { return }
        dictation?.toggle()
    }

    func leave() { dictation?.cancel() }

    func sendTyped() async { await send(typed) }

    func send(_ text: String) async {
        guard let service, var flow, !flow.busy else { return }
        flow.reduce(.said(text))
        guard flow.busy, let said = flow.words else { return }
        self.flow = flow
        do {
            let answer = try await service.talk(said, life: flow.life, asked: flow.asked.map(\.rawValue))
            self.flow?.reduce(.understood(answer))
        } catch {
            let why = await refusal(error)
            self.flow?.reduce(.refused(why))
        }
        // What was not understood stays in the field, to be changed and sent again.
        typed = self.flow?.refusal == nil ? "" : said
    }

    func react(_ event: LifeTalkFlow.Event) {
        flow?.reduce(event)
        // Putting a time right by hand leaves a running recording and half-typed words alone.
        if case .corrected = event { return }
        dictation?.cancel()
        typed = ""
    }

    func save() async {
        guard let service, let flow, !flow.busy else { return }
        self.flow?.reduce(.saving)
        do {
            try await service.save(LifeTalkEdit.merge(flow.told, from: flow.life, into: service.life))
            self.flow?.reduce(.saved)
        } catch {
            let message = await words(for: error)
            self.flow?.reduce(.refused(.failed(message)))
        }
    }

    /// Lights what the last answer changed, one part after the other.
    func light() async {
        lit = nil
        guard let flow, flow.turn > 0 else { return }
        for kind in flow.fresh.compactMap(\.dial) {
            lit = kind
            try? await Task.sleep(for: .seconds(1.4))
            if Task.isCancelled { return }
        }
        lit = nil
    }

    private func refusal(_ error: any Error) async -> LifeTalkFlow.Refusal {
        guard let known = error as? FoodLifeError else { return .failed(await words(for: error)) }
        switch known {
        case .consentRequired: return .consent
        case .aiOff: return .aiOff
        case .dailyLimit: return .dailyLimit
        case .unreadable: return .unreadable
        }
    }

    private func words(for error: any Error) async -> String {
        guard let app = error as? AppError else { return AppError.unknown(detail: "").userMessage }
        if case .unauthorized = app { await auth?.handleUnauthorized() }
        return app.userMessage
    }
}

/// Orbi's questions.
enum LifeTalkWords {
    static func title(_ step: LifeTalkFlow.Step) -> String {
        switch step {
        case .opening: return String(localized: "life.talk.opening", defaultValue: "Tell me about an ordinary day")
        case .summary: return String(localized: "life.talk.summary", defaultValue: "This is your day")
        case .saved: return String(localized: "life.talk.saved", defaultValue: "I know your week now")
        case .question(let topic): return question(topic)
        }
    }

    private static func question(_ topic: LifeTopic) -> String {
        switch topic {
        case .sleep: return String(localized: "life.ask.sleep", defaultValue: "When do you go to bed, and when do you get up?")
        case .work: return String(localized: "life.ask.work", defaultValue: "When do you work, and where?")
        case .meals: return String(localized: "rhythm.meals.title", defaultValue: "When do you usually eat?")
        case .training: return String(localized: "rhythm.training.title", defaultValue: "When do you train?")
        case .household: return String(localized: "lifeHouse.title", defaultValue: "Who do you cook for?")
        case .kitchen: return String(localized: "life.ask.kitchen", defaultValue: "What is there at work for lunch?")
        case .cooking: return String(localized: "life.ask.cooking", defaultValue: "How much time do you have to cook?")
        case .budget: return String(localized: "life.ask.budget", defaultValue: "What would you like to spend on food in a week?")
        case .coffee: return String(localized: "life.ask.coffee", defaultValue: "When is your last coffee?")
        }
    }

    static func example(_ step: LifeTalkFlow.Step) -> String? {
        switch step {
        case .opening: return String(localized: "life.example.opening", defaultValue: "“I sleep from eleven to seven, work at the office until six, and train on Tuesday evening.”")
        case .summary, .saved: return nil
        case .question(let topic): return example(topic)
        }
    }

    private static func example(_ topic: LifeTopic) -> String {
        switch topic {
        case .sleep: return String(localized: "life.example.sleep", defaultValue: "“To bed at eleven, up at seven, an hour later at the weekend.”")
        case .work: return String(localized: "life.example.work", defaultValue: "“Nine to six at the office, Wednesday at home.”")
        case .meals: return String(localized: "life.example.meals", defaultValue: "“Breakfast at eight, lunch at half past twelve, dinner at seven.”")
        case .training: return String(localized: "life.example.training", defaultValue: "“Strength on Tuesday and Thursday at six, a long ride on Saturday.”")
        case .household: return String(localized: "life.example.household", defaultValue: "“Two adults and two children.”")
        case .kitchen: return String(localized: "life.example.kitchen", defaultValue: "“A fridge and a microwave, and a canteen downstairs.”")
        case .cooking: return String(localized: "life.example.cooking", defaultValue: "“Half an hour in the evening, more on Sunday.”")
        case .budget: return String(localized: "life.example.budget", defaultValue: "“About 180 francs for all of us.”")
        case .coffee: return String(localized: "life.example.coffee", defaultValue: "“Around two in the afternoon.”")
        }
    }

    static func refusal(_ why: LifeTalkFlow.Refusal) -> String {
        switch why {
        case .consent: return String(localized: "life.talk.consent", defaultValue: "To understand your words, I need your agreement to the processing of your health data. You can give it in your consents.")
        case .aiOff: return String(localized: "life.talk.aiOff", defaultValue: "AI is turned off for your account, so I can't read your words. You can fill in your day by hand.")
        case .dailyLimit: return String(localized: "life.talk.limit", defaultValue: "That is all I can listen to today. Fill in the rest by hand, or tell me more tomorrow.")
        case .unreadable: return String(localized: "life.talk.unreadable", defaultValue: "I didn't get that. Say it another way, or fill it in by hand.")
        case .failed(let message): return message
        }
    }
}
