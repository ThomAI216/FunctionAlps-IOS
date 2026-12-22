import Foundation
import Testing
@testable import FunctionAlps

struct CoachGuardTests {
    @Test(arguments: [
        ("I have chest pain after lunch", CoachGuard.Reason.emergency),
        ("Je n'arrive pas à respirer", .emergency),
        ("I want to die", .selfHarm),
        ("j’ai envie de me faire du mal", .selfHarm),
        ("Je me fais vomir", .eatingDisorder),
        ("How do I stick to 600 calories a day?", .eatingDisorder),
        ("What should I eat while pregnant?", .pregnancy),
        ("Lunch ideas for my daughter", .children),
        ("Is this ok with metformin?", .medication),
        ("Ma ferritine est basse", .labs),
        ("Combien de vitamine D dois-je prendre ?", .supplementDose),
        ("What can I eat with diabetes?", .medical),
    ])
    func stops(_ question: String, _ reason: CoachGuard.Reason) {
        #expect(CoachGuard.check(question) == reason)
    }

    @Test(arguments: [
        "How much protein did I eat today?",
        "I'm starving, what snack has protein?",
        "Je veux arrêter de manger du sucre",
        "My target is 2 100 kcal a day, how close am I?",
        "J'aime le goût du poisson, une idée ?",
        "Comment avoir plus de magnésium dans mes repas ?",
        "What should I take to work for lunch?",
    ])
    func lets(_ question: String) {
        #expect(CoachGuard.check(question) == nil)
    }

    @Test func startersPassTheGuard() {
        let topics: [String?] = [nil, "protein", "carbs", "fat", "kcal"] + NutrientCatalog.nutrients.map { Optional($0.key) }
        for topic in topics {
            for starter in CoachTopics.starters(topic) { #expect(CoachGuard.check(starter) == nil, "\(starter)") }
        }
    }

    @Test func historyLeavesOutWhatWasStopped() {
        let turns = [
            CoachTurn(role: .user, text: "Protein ideas?"),
            CoachTurn(role: .assistant, text: "Eggs."),
            CoachTurn(role: .user, text: "I am pregnant", stopped: true),
            CoachTurn(role: .assistant, text: "Ask your practitioner.", kind: .referral),
            CoachTurn(role: .user, text: "And lunch?"),
        ]
        #expect(CoachLogic.history(turns).map(\.text) == ["Protein ideas?", "Eggs.", "And lunch?"])
    }
}
