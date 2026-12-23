import Foundation

// The CM OS names behind `DrinksBackend`: the RPCs of `20261223122000_member_drinks.sql`, as the signed-in member, and their list.
extension SupabaseBackend {
    private struct DayBody: Encodable, Sendable { let pDay: String }
    private struct AddBody: Encodable, Sendable { let pKey: String?; let pMl: Int; let pAt: String?; let pLabel: String?; let pDay: String; let pVia: String }
    private struct UpdateBody: Encodable, Sendable { let pId: String; let pMl: Int?; let pAt: String?; let pDay: String? }
    private struct RemoveBody: Encodable, Sendable { let pId: String }

    func drinkCatalogue() async throws -> [DrinkKind] {
        try await rest.select("drink_catalogue", query: [PG.select("key,grp,name_en,name_fr,sizes"), PG.eq("active", "true"), PG.order("sort"), PG.limit(200)])
    }

    func drinks(day: String) async throws -> DrinkDay { try await rest.rpc("member_drinks", body: DayBody(pDay: day)) }

    func addDrink(_ draft: DrinkDraft, day: String) async throws -> DrinkDay {
        try await rest.rpc("member_drink_add", body: AddBody(
            pKey: draft.key, pMl: draft.ml, pAt: Self.stamp(draft.at), pLabel: draft.label, pDay: day, pVia: draft.via.rawValue))
    }

    func updateDrink(id: String, ml: Int?, at: Date?, day: String?) async throws -> DrinkDay {
        try await rest.rpc("member_drink_update", body: UpdateBody(pId: id, pMl: ml, pAt: Self.stamp(at), pDay: day))
    }

    func removeDrink(id: String) async throws -> DrinkDay { try await rest.rpc("member_drink_remove", body: RemoveBody(pId: id)) }
    func favouriteDrinks() async throws -> [DrinkFavourite] { try await rest.rpc("member_drink_favourites", body: EmptyBody()) }

    private static func stamp(_ date: Date?) -> String? { date?.formatted(.iso8601) }
}
