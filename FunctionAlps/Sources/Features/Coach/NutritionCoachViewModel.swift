import Foundation
import Observation

/// The coach's page: the conversation (memory only), the wait, and what went wrong.
@MainActor
@Observable
final class NutritionCoachViewModel {
    enum Problem: Equatable {
        case consent, aiOff, dailyLimit
        case failed(String)
    }

    let topic: String?
    private(set) var turns: [CoachTurn] = []
    private(set) var suggestions: [String] = []
    private(set) var waiting = false
    private(set) var problem: Problem?
    private let service: NutritionCoachService

    init(topic: String?, service: NutritionCoachService) {
        self.topic = topic
        self.service = service
        #if DEBUG
        if NutritionCoachSample.isShown { turns = NutritionCoachSample.turns; suggestions = NutritionCoachSample.suggestions }
        #endif
    }

    var started: Bool { !turns.isEmpty }

    func ask(_ text: String) async {
        let question = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(CoachLogic.maxCharacters))
        guard !question.isEmpty, !waiting else { return }
        suggestions = []
        problem = nil
        if let reason = CoachGuard.check(question) {
            turns.append(CoachTurn(role: .user, text: question, stopped: true))
            append(CoachCopy.reply(for: reason))
            return
        }
        turns.append(CoachTurn(role: .user, text: question))
        await send()
    }

    /// After a failure: the question is still on the page, so it only has to be sent again.
    func retry() async {
        guard !waiting, turns.last?.role == .user else { return }
        problem = nil
        await send()
    }

    private func send() async {
        waiting = true
        defer { waiting = false }
        do {
            let reply = try await service.ask(CoachLogic.history(turns), topic: topic)
            // The server stopped it: keep it out of what is sent next.
            if reply.kind != .answer, let index = turns.indices.last { turns[index].stopped = true }
            append(reply)
        } catch let error as CoachError {
            switch error {
            case .consentRequired: problem = .consent
            case .aiOff: problem = .aiOff
            case .dailyLimit: problem = .dailyLimit
            }
        } catch let error as AppError {
            problem = .failed(error.userMessage)
        } catch {
            problem = .failed(AppError.unknown(detail: "coach").userMessage)
        }
    }

    private func append(_ reply: CoachReply) {
        turns.append(CoachTurn(role: .assistant, text: reply.answer, kind: reply.kind, cards: reply.cards))
        suggestions = reply.suggestions
    }
}
