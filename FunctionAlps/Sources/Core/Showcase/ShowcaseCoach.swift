#if DEBUG
import Foundation

/// The coach's screenshot: two questions about protein and two answers, without any network.
enum NutritionCoachSample {
    static var turns: [CoachTurn] {
        [
            CoachTurn(role: .user, text: String(localized: "coach.start.protein.today", defaultValue: "How am I doing on protein today?")),
            CoachTurn(role: .assistant, text: String(localized: "coach.sample.answer1", defaultValue: "You have logged 62 g of protein so far, and your target is 100 g. Dinner is a good place for the rest: fish, eggs, tofu or lentils all help.")),
            CoachTurn(role: .user, text: String(localized: "coach.start.protein.meal", defaultValue: "A simple breakfast with more protein?")),
            CoachTurn(role: .assistant, text: String(localized: "coach.sample.answer2", defaultValue: "Try plain Greek yoghurt with berries and a spoon of seeds, or two eggs on wholegrain bread. Both are quick to make.")),
        ]
    }

    static var suggestions: [String] {
        [String(localized: "coach.start.protein.foods", defaultValue: "Which foods would add protein?")]
    }
}

extension ShowcaseBackend {
    func askCoach(_ request: CoachRequest) async throws -> CoachReply {
        CoachReply(answer: String(localized: "coach.sample.answer2", defaultValue: "Try plain Greek yoghurt with berries and a spoon of seeds, or two eggs on wholegrain bread. Both are quick to make."),
                   suggestions: NutritionCoachSample.suggestions, kind: .answer)
    }
}
#endif
