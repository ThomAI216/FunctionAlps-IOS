import Foundation

/// What the member drinks. A part of `FunctionAlpsBackend` kept in its own file. Defaults: absent from a backend that does not model it.
protocol DrinksBackend: Sendable {
    /// `drink_catalogue`, in its own order.
    func drinkCatalogue() async throws -> [DrinkKind]
    /// `member_drinks(p_day)`
    func drinks(day: String) async throws -> DrinkDay
    /// `member_drinks_add`: one or several, all or none. Answers the whole day. `day` is the phone's day.
    func addDrinks(_ drafts: [DrinkDraft], day: String) async throws -> DrinkDay
    /// `member_drink_change`: nil keeps a value. Answers the day it belongs to now.
    func updateDrink(id: String, ml: Int?, servings: Double?, at: Date?, day: String?) async throws -> DrinkDay
    /// `member_drink_remove`
    func removeDrink(id: String) async throws -> DrinkDay
    /// `member_drink_favourites()`
    func favouriteDrinks() async throws -> [DrinkFavourite]
    /// `member_drink_profile()`: do they drink alcohol, caffeine, and who said so.
    func drinkHabits() async throws -> DrinkHabits
    /// `member_drink_profile_set`: nil keeps an answer.
    func setDrinkHabits(alcohol: DrinkHabits.Answer?, caffeine: DrinkHabits.Answer?) async throws -> DrinkHabits
}

extension DrinksBackend {
    func drinkCatalogue() async throws -> [DrinkKind] { throw AppError.notFound }
    func drinks(day: String) async throws -> DrinkDay { throw AppError.notFound }
    func addDrinks(_ drafts: [DrinkDraft], day: String) async throws -> DrinkDay { throw AppError.notFound }
    func updateDrink(id: String, ml: Int?, servings: Double?, at: Date?, day: String?) async throws -> DrinkDay { throw AppError.notFound }
    func removeDrink(id: String) async throws -> DrinkDay { throw AppError.notFound }
    func favouriteDrinks() async throws -> [DrinkFavourite] { throw AppError.notFound }
    func drinkHabits() async throws -> DrinkHabits { throw AppError.notFound }
    func setDrinkHabits(alcohol: DrinkHabits.Answer?, caffeine: DrinkHabits.Answer?) async throws -> DrinkHabits { throw AppError.notFound }
}
