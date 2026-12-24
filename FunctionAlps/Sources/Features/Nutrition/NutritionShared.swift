import SwiftUI

/// What every macros / micros page needs: the member (targets, sex), the recent meals and today's
/// day row. One load per screen — the pages are pushed, never kept alive.
@MainActor
@Observable
final class NutritionScreenModel {
    private(set) var member: Member?
    private(set) var meals: [MealLog] = []
    private(set) var checkin: DailyCheckin?
    /// Today's nutrients as `member_nutrients` sends them, read apart (`loadNutrients`) by the pages that show them, so no other page waits
    /// for them; and the words that go with them.
    private(set) var dayNutrients: NutrientLoad = .loading
    private(set) var nutrientText: NutrientTextCatalogue?
    private(set) var loaded = false
    private(set) var errorMessage: String?
    private let calendar = Calendar.current

    func load(_ dependencies: AppDependencies) async {
        let members = dependencies.members
        let mealService = dependencies.meals
        let backend = dependencies.backend
        do {
            let member = try await members.currentMember()
            self.member = member
            let patientId = member.patientId
            let today = ISO8601.dayString(Date(), calendar: Calendar.current)
            async let recent = mealService.recentMeals(patientId: patientId)
            async let day: DailyCheckin? = { try? await backend.dailyCheckin(patientId: patientId, day: today) }()
            meals = try await recent
            checkin = await day
            errorMessage = nil
        } catch let error as AppError {
            // Something was written meanwhile and the page reads again: that is not a failure.
            guard !Task.isCancelled else { return }
            errorMessage = error.userMessage
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = String(localized: "food.error.title", defaultValue: "Couldn't load your meals")
        }
        loaded = true
    }

    func loadNutrients(_ dependencies: AppDependencies, words: Bool = false) async {
        let service = dependencies.meals
        async let day = service.nutrients(day: ISO8601.dayString(Date(), calendar: calendar))
        if words, nutrientText == nil { nutrientText = await service.nutrientText() }
        let payload = await day
        // Leaving the page stops the reading: that is not a failure.
        guard !Task.isCancelled else { return }
        dayNutrients = NutrientLoad(payload)
    }

    /// Re-read the profile row after the targets page saved.
    func replaceProfile(_ profile: MemberProfile?) {
        guard let member, let profile else { return }
        self.member = Member(userId: member.userId, patientId: member.patientId, email: member.email, displayName: member.displayName, profile: profile)
    }

    var profile: MemberProfile? { member?.profile }
    var sex: MemberProfile.Sex? { profile?.sex }

    /// Today's meals, oldest first.
    var todayMeals: [MealLog] {
        meals.filter { calendar.isDateInToday($0.loggedAt) }.sorted { $0.loggedAt < $1.loggedAt }
    }

    /// Per-nutrient sums over today's meals.
    var consumedToday: [String: Double] { MicroCoverage.consumed(from: todayMeals) }

    /// Presence of each tracked nutrient in today's meals (no data / some meals / measured).
    var todayStatuses: [String: MicroPresence.Status] { MicroPresence.statuses(meals: todayMeals) }

    /// Nutrient keys that have a value today; the others are "no data", not a shortfall.
    var availableNutrientKeys: Set<String> { Set(todayStatuses.filter { $0.value.hasValue }.keys) }

    /// One value per day for a nutrient, the last `days` days, oldest first. Nil = no analysed meal that day has a value
    /// for it (not zero).
    func dailySeries(nutrientKey: String, days: Int) -> [(day: Date, value: Double?)] {
        // A key the catalogue does not know is the food data's own ("leucine_g").
        let field = MicroCoverage.field(for: nutrientKey)
        return (0..<days).reversed().compactMap { back in
            guard let day = calendar.date(byAdding: .day, value: -back, to: Date()) else { return nil }
            let withValue = meals.filter { calendar.isDate($0.loggedAt, inSameDayAs: day) && $0.isAnalysed }.compactMap { $0.micros[field] }
            return (day: calendar.startOfDay(for: day), value: withValue.isEmpty ? nil : withValue.reduce(0, +))
        }
    }
}

/// Read, on its way, or not to be had just now. A day without a meal is read: every nutrient then says "No data".
enum NutrientLoad: Sendable {
    case loading, ready(NutrientPayload), failed

    init(_ payload: NutrientPayload?) { self = payload.map(NutrientLoad.ready) ?? .failed }

    var payload: NutrientPayload? { if case .ready(let payload) = self { payload } else { nil } }
}

// MARK: - Shared pieces

/// Numbers on the micro pages: whole above 10, one decimal below (2.4 mcg, 157 mg).
enum NutrientFormat {
    static func amount(_ value: Double) -> String {
        if value >= 10 || value == 0 { return "\(Int(value.rounded()))" }
        return String(format: "%.1f", value)
    }
}
