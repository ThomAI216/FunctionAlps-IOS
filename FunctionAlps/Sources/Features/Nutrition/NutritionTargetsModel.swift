import SwiftUI

/// The Expo `(screens)/nutrition-macros.tsx` editing state: the body inputs, the goal, the member's
/// hand-tuned overrides, and the DB-authoritative targets read back after Validate. The instant
/// preview (`NutritionMath`) shows while editing; the stored row shows once validated.
@MainActor
@Observable
final class NutritionTargetsModel {
    typealias Goal = MemberProfile.GoalMode

    private(set) var member: Member?
    /// Today's meals only: every figure read from them is set against ONE day's targets.
    private(set) var meals: [MealLog] = []
    private(set) var loaded = false
    /// The member's own week, for the numbers that were never set here.
    private var week: MealCounts?

    // Inputs (the profile row; the screen's fallbacks 72 / 175 / 34 are never persisted).
    var sex: MemberProfile.Sex = .male
    var age: Int?
    var heightCm: Double?
    var weightKg: Double?
    var bodyFat: Double?
    var activity: ActivityLevel?
    var goal: Goal = .maintain
    var customOffset: Int?
    var customProtein: Int?
    var customCarbs: Int?
    var customFat: Int?
    var mealsPerDay: Int?
    var snacksPerDay: Int?

    private(set) var dirty = false
    private(set) var saving = false
    private(set) var saved = false
    private(set) var saveError: String?
    private var savedTask: Task<Void, Never>?

    /// The stored targets (`target_*`, `tdee_kcal`) — shown when not editing and complete.
    private(set) var stored: (tdee: Int?, calories: Int?, protein: Int?, carbs: Int?, fat: Int?)?

    func load(_ dependencies: AppDependencies) async {
        if let member = try? await dependencies.members.currentMember() {
            self.member = member
            let recent = (try? await dependencies.meals.recentMeals(patientId: member.patientId)) ?? []
            meals = Self.today(recent)
            apply(member.profile)
            if let read = try? await dependencies.foodLife.loadLife(), read.tellsMeals { week = MealCounts.usual(read.life) }
        }
        loaded = true
    }

    nonisolated static func today(_ meals: [MealLog], now: Date = .now, calendar: Calendar = .current) -> [MealLog] {
        meals.filter { calendar.isDate($0.loggedAt, inSameDayAs: now) }
    }

    private func apply(_ p: MemberProfile?) {
        guard let p else { return }
        sex = p.sex == .female ? .female : .male
        age = p.age
        heightCm = p.heightCm
        weightKg = p.weightKg
        bodyFat = p.estimatedBodyFatPercent
        activity = p.activityLevel.flatMap(ActivityLevel.init(rawValue:))
        goal = p.goalMode ?? NutritionMath.goal(fromHealthGoals: p.healthGoals)
        customOffset = p.customCalorieOffsetKcal
        mealsPerDay = p.mealsPerDay
        snacksPerDay = p.snacksPerDay
        // The week knows three meals: a fourth one is a snack, here too.
        if let meals = p.mealsPerDay, meals > MealCounts.maxMeals {
            let counts = MealCounts(meals: meals, snacks: p.snacksPerDay ?? 0)
            mealsPerDay = counts.meals
            snacksPerDay = counts.snacks
        }
        if p.macrosCustomized {
            customProtein = p.targetProteinG
            customCarbs = p.targetCarbsG
            customFat = p.targetFatG
        } else {
            customProtein = nil; customCarbs = nil; customFat = nil
        }
        stored = (p.tdeeKcal.map { Int($0) }, p.targetCalories, p.targetProteinG, p.targetCarbsG, p.targetFatG)
    }

    var hasBodyData: Bool { weightKg != nil && heightCm != nil }

    // Preview values (fallbacks keep the maths alive on a half-filled row).
    var weightValue: Double { weightKg ?? 72 }
    var heightValue: Double { heightCm ?? 175 }
    var ageValue: Int { age ?? 34 }
    var bodyFatForGoal: Double { bodyFat ?? 22 }

    var tdee: Int { NutritionMath.tdee(weightKg: weightValue, heightCm: heightValue, age: ageValue, sex: sex, activity: activity ?? .moderatelyActive, bodyFatPercent: bodyFat) }
    var activeOffset: Int { customOffset ?? NutritionMath.goalOffset(goal: goal, bodyFatPercent: bodyFatForGoal) }
    var goalCalories: Int { tdee + activeOffset }
    var isCustom: Bool { customProtein != nil || customCarbs != nil || customFat != nil }

    var macroTargets: NutritionMath.MacroTargets {
        var t = NutritionMath.goalMacros(tdee: tdee, weightKg: weightValue, sex: sex, goal: goal, bodyFatPercent: bodyFat, offset: customOffset)
        if let customProtein { t.proteinG = customProtein }
        if let customCarbs { t.carbsG = customCarbs }
        if let customFat { t.fatG = customFat }
        return t
    }

    /// DB values only when calories + all three macros are present, and only while not editing.
    private var storedReady: (tdee: Int?, calories: Int, protein: Int, carbs: Int, fat: Int)? {
        guard !dirty, let s = stored, let c = s.calories, let p = s.protein, let cb = s.carbs, let f = s.fat else { return nil }
        return (s.tdee, c, p, cb, f)
    }
    var displayMacros: NutritionMath.MacroTargets {
        if let s = storedReady { return NutritionMath.MacroTargets(proteinG: s.protein, carbsG: s.carbs, fatG: s.fat, calories: s.calories) }
        return macroTargets
    }
    var displayTdee: Int { storedReady?.tdee ?? tdee }
    var displayGoalCalories: Int { storedReady?.calories ?? goalCalories }

    var loggedSnacks: Int { meals.filter { $0.mealType == .snack }.count }
    var mealsCount: Int { min(MealCounts.maxMeals, max(1, mealsPerDay ?? week?.meals ?? 3)) }
    var snacksCount: Int { min(MealCounts.maxSnacks, max(0, snacksPerDay ?? week?.snacks ?? loggedSnacks)) }

    var consumedFiber: Double { meals.reduce(0) { $0 + ($1.totalFiberG ?? $1.micros["fiber_g"] ?? 0) } }
    /// Worked out from the weight on the page: there is no stored fibre target.
    var fiberTarget: Int { NutritionMath.fiberTarget(weightKg: weightKg, calories: displayMacros.calories) }

    // MARK: Edits

    func touch() { dirty = true; saved = false }

    func setGoal(_ g: Goal) {
        goal = g
        customOffset = nil
        customProtein = nil; customCarbs = nil; customFat = nil
        touch()
    }

    /// 50 kcal up or down. Hand-tuned protein and fat stay and carbs take the difference: a tuned row is saved from its grams, so
    /// without this the new calories would be gone after Validate.
    func nudgeOffset(up: Bool) {
        customOffset = NutritionMath.steppedOffset(activeOffset, up: up)
        if isCustom { fillWithCarbs() }
        touch()
    }

    /// More protein or fat takes its calories from the carbs, so the day stays at its goal (owner, 2026-12-22: "trop de glucides").
    private func fillWithCarbs() {
        let grams = macroTargets
        customCarbs = NutritionMath.carbsRemainder(calories: goalCalories, proteinG: grams.proteinG, fatG: grams.fatG)
    }

    func setProteinPerKg(_ gPerKg: Double) { customProtein = Int((weightValue * gPerKg).rounded()); fillWithCarbs(); touch() }
    func setFatPercent(_ pct: Double) { customFat = Int((Double(goalCalories) * (pct / 100) / 9).rounded()); fillWithCarbs(); touch() }
    func nudgeCarbs(_ delta: Int) { customCarbs = max(0, macroTargets.carbsG + delta); touch() }

    // MARK: Validate

    func validate(_ dependencies: AppDependencies) async {
        guard let member, let heightCm, let weightKg else { return }
        saving = true
        saveError = nil
        let t = macroTargets
        let write = NutritionProfileWrite(
            appSex: sex.rawValue, appAge: age, appHeightCm: heightCm, appWeightKg: weightKg,
            estimatedBodyFatPercent: bodyFat, activityLevel: activity?.rawValue, goalMode: goal.rawValue,
            macrosCustomized: isCustom, mealsPerDay: mealsPerDay, snacksPerDay: snacksPerDay, customCalorieOffsetKcal: customOffset,
            targetCalories: isCustom ? t.proteinG * 4 + t.carbsG * 4 + t.fatG * 9 : nil,
            targetProteinG: isCustom ? t.proteinG : nil, targetCarbsG: isCustom ? t.carbsG : nil, targetFatG: isCustom ? t.fatG : nil,
            tdeeKcal: isCustom ? tdee : nil
        )
        do {
            let profile = try await dependencies.profile.saveNutritionProfile(patientId: member.patientId, profile: write)
            dirty = false
            await dependencies.foodLife.followTargets(meals: mealsPerDay, snacks: snacksPerDay)
            if let profile {
                self.member = Member(userId: member.userId, patientId: member.patientId, email: member.email, displayName: member.displayName, profile: profile)
                apply(profile)
            }
            saved = true
            savedTask?.cancel()
            savedTask = Task { try? await Task.sleep(for: .seconds(2.5)); saved = false }
        } catch let error as AppError {
            saveError = error.userMessage
        } catch {
            saveError = String(localized: "targets.saveFailed", defaultValue: "Your changes couldn't be saved. Try again.")
        }
        saving = false
    }
}
