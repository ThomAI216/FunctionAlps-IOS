import SwiftUI

/// Today's picture and its lanes, read and kept up to date in one place: Home's "Fuel today" and the day's page show the same day, on the same
/// hours. It loads the drinks, the supplements' times and the meals' digestion estimates by itself and follows every change of them.
struct FoodDayLive<Content: View>: View {
    /// Today's meals.
    let meals: [MealLog]
    @ViewBuilder let content: (FoodDayPicture, FoodDayLanes) -> Content
    @Environment(AppDependencies.self) private var dependencies
    /// The server's digestion estimates, by meal.
    @State private var courses: [String: FoodDayPicture.Course] = [:]

    private var lanes: FoodDayLanes {
        FoodDayLanes(drinks: dependencies.drinks.today?.drinks ?? [], supplements: dependencies.supplements.today, french: Kitchen.french)
    }

    var body: some View {
        let lanes = self.lanes
        FoodDayReader(meals: meals, extras: FoodDayPicture.Extras(courses: courses, hours: lanes.hours)) { picture in
            content(picture, lanes)
        }
        .task { await dependencies.drinks.load() }
        .task(id: dependencies.supplements.version) { await dependencies.supplements.loadDay() }
        .task(id: meals) { await readCourses() }
    }

    /// Quiet when one cannot be read: its digestion then keeps the usual length.
    private func readCourses() async {
        let service = dependencies.meals
        let ids: [String] = meals.filter(\.isAnalysed).map(\.id)
        let read = await withTaskGroup(of: (String, FoodDayPicture.Course?).self) { group in
            for id in ids {
                group.addTask {
                    guard let profile = await service.digestion(mealId: id) else { return (id, nil) }
                    return (id, FoodDayPicture.Course(drawnMinutes: profile.drawnMinutes, stepMinutes: profile.stepMinutes, digestion: profile.digestion))
                }
            }
            var found: [String: FoodDayPicture.Course] = [:]
            for await (id, course) in group { if let course { found[id] = course } }
            return found
        }
        guard !Task.isCancelled, !read.isEmpty else { return }
        courses.merge(read) { _, new in new }
    }
}

/// Beside a flat line: what is so, and no more. Nobody skipped anything, and nobody is fasting unless they say so.
struct FoodDayQuiet: View {
    var body: some View {
        Text(String(localized: "food.day.a11y.none", defaultValue: "Nothing logged yet.")).font(FATypography.sans(13.5, relativeTo: .footnote))
            .foregroundStyle(Color.white.opacity(0.86))
            .fixedSize(horizontal: false, vertical: true)
    }
}
