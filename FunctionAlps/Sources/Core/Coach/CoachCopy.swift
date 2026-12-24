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

    /// To words in German or Italian, which the app itself does not speak: the same answer in the language it was asked in.
    static func reply(for reason: CoachGuard.Reason, to words: String) -> CoachReply {
        let own = reply(for: reason)
        guard let spoken = SpokenLanguage.of(words), let text = others[spoken]?[own.kind == .emergency ? (reason == .selfHarm ? "selfHarm" : "emergency") : (reason == .eatingDisorder ? "eating" : "referral")] else { return own }
        return CoachReply(answer: text, suggestions: [], kind: own.kind)
    }

    private static let others: [SpokenLanguage: [String: String]] = [
        .german: ["emergency": "Das kann dringend sein, und dabei kann ich nicht helfen. Rufen Sie jetzt die 144 in der Schweiz oder die 112 in Europa an.",
                  "selfHarm": "Gut, dass Sie es gesagt haben. Sie verdienen jetzt die Hilfe eines Menschen. Rufen Sie die 144 in der Schweiz oder die 112 in Europa an. In der Schweiz hört Ihnen auch die 143 (Die Dargebotene Hand) Tag und Nacht zu.",
                  "eating": "Danke, dass Sie es mir gesagt haben. Das verdient einen Menschen, keine App. Schreiben Sie Ihrer Fachperson. Wenn Sie in Gefahr sind, rufen Sie die 144 in der Schweiz oder die 112 in Europa an.",
                  "referral": "Diese Frage ist für Ihre Fachperson, nicht für mich. Schreiben Sie ihr, dann schauen Sie es gemeinsam an."],
        .italian: ["emergency": "Potrebbe essere urgente e io non posso aiutarla. Chiami subito il 144 in Svizzera o il 112 in Europa.",
                   "selfHarm": "Ha fatto bene a dirlo. Merita l'aiuto di una persona, adesso. Chiami il 144 in Svizzera o il 112 in Europa. In Svizzera anche il 143 (Telefono Amico) ascolta giorno e notte.",
                   "eating": "Grazie di avermelo detto. Questo merita una persona vera, non un'app. Scriva al suo professionista. Se è in pericolo, chiami il 144 in Svizzera o il 112 in Europa.",
                   "referral": "Questa domanda è per il suo professionista, non per me. Gli scriva un messaggio e potrete guardarla insieme."],
    ]
}
