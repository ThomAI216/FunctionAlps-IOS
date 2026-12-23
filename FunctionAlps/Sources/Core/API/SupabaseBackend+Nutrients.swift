import Foundation

// The two nutrient functions of CM OS (docs/NUTRIENTS.md, 2026-12-23). Both are `security definer` and answer only a
// member session; the meal must be the member's own, and one that is not comes back as `null` — the same answer as a meal
// that does not exist, so nothing leaks.
extension SupabaseBackend {
    private struct NutrientsBody: Encodable, Sendable {
        let pMeal: String?
        let pDay: String?
        let pLocale: String?
    }

    private struct LocaleBody: Encodable, Sendable {
        let pLocale: String?
    }

    /// Exactly one of `mealId` / `day`: the function refuses both or neither (22023).
    func nutrients(mealId: String?, day: String?, locale: String?) async throws -> NutrientPayload? {
        let data = try await rest.rpcRaw("member_nutrients", body: NutrientsBody(pMeal: mealId, pDay: day, pLocale: locale))
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty || text == "null" { return nil }
        return try JSON.decode(NutrientPayload.self, from: data)
    }

    func nutrientText(locale: String?) async throws -> NutrientTextCatalogue? {
        let data = try await rest.rpcRaw("member_nutrient_catalogue", body: LocaleBody(pLocale: locale))
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty || text == "null" { return nil }
        return try JSON.decode(NutrientTextCatalogue.self, from: data)
    }
}
