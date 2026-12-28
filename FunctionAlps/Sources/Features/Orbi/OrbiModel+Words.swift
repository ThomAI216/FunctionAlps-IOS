import Foundation

// Which words never leave the phone, and what a failure is called, for the member.
extension OrbiModel {
    /// The barriers the phone holds itself: words that need a person never leave it. An ordinary ache is not one of them.
    static func stops(_ text: String) -> CoachGuard.Reason? {
        let reasons = CoachGuard.reasons(text)
        return [CoachGuard.Reason.emergency, .selfHarm, .eatingDisorder].first(where: reasons.contains)
    }

    func words(_ error: any Error) async -> String {
        if let life = error as? FoodLifeError {
            switch life {
            case .consentRequired: return Self.words(.consentRequired)
            case .aiOff: return Self.words(.aiOff)
            case .dailyLimit: return String(localized: "coach.limit", defaultValue: "That is all my questions for today. Come back tomorrow.")
            case .unreadable: return Self.words(.unreadable)
            }
        }
        if let coach = error as? CoachError {
            switch coach {
            case .consentRequired: return Self.words(.consentRequired)
            case .aiOff: return Self.words(.aiOff)
            case .dailyLimit: return String(localized: "coach.limit", defaultValue: "That is all my questions for today. Come back tomorrow.")
            }
        }
        guard let app = error as? AppError else { return AppError.unknown(detail: "orbi").userMessage }
        Log.error(app, in: Log.data, context: "orbi")
        if case .unauthorized = app { await dependencies.auth.handleUnauthorized() }
        return app.userMessage
    }

    static func words(_ error: OrbiError) -> String {
        switch error {
        case .consentRequired: String(localized: "coach.consent", defaultValue: "To answer, I need your agreement to the processing of your health data. You can give it in your consents.")
        case .choiceRequired: String(localized: "orbi.error.choice", defaultValue: "Orbi needs your agreement first.")
        case .aiOff: String(localized: "coach.aiOff", defaultValue: "AI is turned off for your account, so I can't answer. Your practitioner can help you turn it back on.")
        case .unreadable: String(localized: "orbi.error.unreadable", defaultValue: "I didn't catch that. Say it another way?")
        case .unavailable: String(localized: "orbi.error.unavailable", defaultValue: "I can't answer just now. Try again in a moment.")
        }
    }
}
