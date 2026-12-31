import Foundation

/// Where a call to Orbi goes: one decision, here.
extension AppRouter {
    /// The member has Orbi (the server said so), or it is theirs once they accept and they have not answered; or the screenshots.
    static var orbiIsAmbient: Bool {
        #if DEBUG
        return CoachFeature.isOpenForMember || CoachFeature.offersOrbi || Showcase.isOn
        #else
        return CoachFeature.isOpenForMember || CoachFeature.offersOrbi
        #endif
    }

    /// True when Orbi opened over the app; false when this member keeps what there was before.
    @discardableResult
    func talkToOrbi(listening: Bool) -> Bool {
        guard Self.orbiIsAmbient else { return false }
        if !orbiShown { orbiFrom = orbiPageName }
        orbiWantsMic = listening
        orbiOpenings += 1
        orbiShown = true
        return true
    }

    /// The middle button, Orbi on Home and on the day page.
    func askOrbi(otherwise: () -> Void) {
        if !talkToOrbi(listening: true) { otherwise() }
    }

    /// A question the member chose or wrote on a page: Orbi opens and asks it. Does nothing where there is no Orbi.
    func askOrbi(question: String) {
        guard talkToOrbi(listening: false) else { return }
        pendingOrbiQuestion = question
    }

    func takeOrbiQuestion() -> String? { defer { pendingOrbiQuestion = nil }; return pendingOrbiQuestion }

    /// The page on screen, by the server's names (`PAGES` in `orbi.ts`).
    var orbiPageName: String {
        let tabName = switch tab {
        case .home: "home"
        case .trends: "trends"
        case .food: "food"
        case .library: "library"
        case .profile: "profile"
        }
        guard let top = topRoute else { return tabName }
        return switch top {
        case .messages, .messagesAbout: "messages"
        case .supplements, .supplement, .supplementScan, .orbiSupplements: "supplements"
        case .workouts, .training, .trainingEntry, .trainingExercise, .exerciseHistory: "workouts"
        case .carePlan: "careplan"
        case .documents, .reportDoc: "documents"
        case .settings: "settings"
        case .health: "health"
        case .todayActions: "actions"
        case .recipe: "recipes"
        case .foodLife(let page): Self.orbiName(page, else: tabName)
        default: tabName
        }
    }

    private static func orbiName(_ page: FoodLifePage, else tabName: String) -> String {
        switch page {
        case .day, .hub, .week, .different: "day"
        case .pantry: "pantry"
        case .recipes: "recipes"
        default: tabName
        }
    }

    /// "Show me my groceries": Orbi steps aside and the page opens.
    func openOrbiPage(_ page: String) {
        orbiShown = false
        switch page {
        case "home": tab = .home; homePath = []
        case "trends": tab = .trends; trendsPath = []
        case "food": tab = .food; foodPath = []
        case "library": tab = .library; libraryPath = []
        case "profile": tab = .profile; profilePath = []
        case "day": push(.foodLife(.day))
        case "messages": push(.messages)
        case "supplements": push(.supplements)
        case "workouts": push(.workouts)
        case "careplan": push(.carePlan)
        case "documents": push(.documents)
        case "settings": push(.settings)
        case "health": push(.health)
        case "actions": push(.todayActions(supplementsFirst: false))
        case "groceries": tab = .food; foodPath = []; pendingGroceries = true
        case "pantry": push(.foodLife(.pantry))
        case "recipes": push(.foodLife(.recipes))
        default: break
        }
    }

    func takeMessageDraft() -> String? { defer { pendingMessageDraft = nil }; return pendingMessageDraft }
}
