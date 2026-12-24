import Foundation

// The CM OS names behind `DrinksBackend`: the RPCs of `20261223160000_drinks_amounts.sql`, as the signed-in member, and their list.
extension SupabaseBackend {
    private struct DayBody: Encodable, Sendable { let pDay: String }
    private struct OneBody: Encodable, Sendable { let key: String?; let label: String?; let ml: Int; let servings: Double?; let at: String? }
    private struct AddBody: Encodable, Sendable { let pDrinks: [OneBody]; let pDay: String; let pVia: String }
    private struct UpdateBody: Encodable, Sendable { let pId: String; let pMl: Int?; let pServings: Double?; let pAt: String?; let pDay: String? }
    private struct RemoveBody: Encodable, Sendable { let pId: String }

    func drinkCatalogue() async throws -> [DrinkKind] {
        try await rest.select("drink_catalogue", query: [PG.select("key,grp,name_en,name_fr,sizes,aliases,caffeine_mg_per_serving,alcohol_percent"), PG.eq("active", "true"), PG.order("sort"), PG.limit(200)])
    }

    func drinks(day: String) async throws -> DrinkDay { try await rest.rpc("member_drinks", body: DayBody(pDay: day)) }

    func addDrinks(_ drafts: [DrinkDraft], day: String) async throws -> DrinkDay {
        let drinks = drafts.map { OneBody(key: $0.key, label: $0.label, ml: $0.ml, servings: $0.servings, at: Self.stamp($0.at)) }
        return try await rest.rpc("member_drinks_add", body: AddBody(pDrinks: drinks, pDay: day, pVia: (drafts.first?.via ?? .app).rawValue))
    }

    func updateDrink(id: String, ml: Int?, servings: Double?, at: Date?, day: String?) async throws -> DrinkDay {
        try await rest.rpc("member_drink_change", body: UpdateBody(pId: id, pMl: ml, pServings: servings, pAt: Self.stamp(at), pDay: day))
    }

    func removeDrink(id: String) async throws -> DrinkDay { try await rest.rpc("member_drink_remove", body: RemoveBody(pId: id)) }
    func favouriteDrinks() async throws -> [DrinkFavourite] { try await rest.rpc("member_drink_favourites", body: EmptyBody()) }

    private static func stamp(_ date: Date?) -> String? { date?.formatted(.iso8601) }
}
