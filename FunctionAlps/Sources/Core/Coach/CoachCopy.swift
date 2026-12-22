import Foundation

/// The fixed answers, the same words as the server's (`guard.ts`), so a referral shows at once and without a network.
enum CoachCopy {
    static func reply(for reason: CoachGuard.Reason) -> CoachReply {
        switch reason {
        case .emergency:
            return CoachReply(answer: String(localized: "coach.fixed.emergency", defaultValue: "This could be urgent, and I can't help with it. Call 144 in Switzerland or 112 in Europe now."), suggestions: [], kind: .emergency)
        case .selfHarm:
            return CoachReply(answer: String(localized: "coach.fixed.selfHarm", defaultValue: "I'm glad you said it. You deserve help from a person, now. Call 144 in Switzerland or 112 in Europe. In Switzerland, 143 (La Main Tendue) also listens day and night."), suggestions: [], kind: .emergency)
        case .eatingDisorder:
            return CoachReply(answer: String(localized: "coach.fixed.eating", defaultValue: "Thank you for telling me. This deserves a real person, not an app. Please write to your practitioner. If you are in danger, call 144 in Switzerland or 112 in Europe."), suggestions: [], kind: .referral)
        case .pregnancy, .medical, .medication, .supplementDose, .labs, .children:
            return CoachReply(answer: String(localized: "coach.fixed.referral", defaultValue: "That one is for your practitioner, not for me. Send them a message and you can look at it together."), suggestions: [], kind: .referral)
        }
    }
}
