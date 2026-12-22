import Foundation

/// The nutrition coach: one question in, one bounded answer back. Nothing is kept, on the phone or on the server.
struct NutritionCoachService: Sendable {
    private let backend: any FunctionAlpsBackend

    init(backend: any FunctionAlpsBackend) { self.backend = backend }

    func ask(_ history: [CoachMessage], topic: String?, locale: String = ConsentLogic.locale(), timeZone: TimeZone = .current) async throws -> CoachReply {
        // The barrier again, here: whoever calls, a stopped question does not leave the phone.
        if let last = history.last, last.role == .user, let reason = CoachGuard.check(last.text) {
            return CoachCopy.reply(for: reason)
        }
        let safe = history.filter { $0.role == .assistant || CoachGuard.check($0.text) == nil }
        return try await backend.askCoach(CoachRequest(messages: safe, topic: topic, locale: locale, timeZone: timeZone.identifier))
    }
}
