import AVFoundation
import Foundation
import Testing
@testable import FunctionAlps

struct FoodLoggingTests {
    @Test func aRefusedCameraIsNotOpened() {
        #expect(CameraAccess.of(available: true, status: .authorized) == .ready)
        #expect(CameraAccess.of(available: true, status: .notDetermined) == .ready)
        #expect(CameraAccess.of(available: true, status: .denied) == .denied)
        #expect(CameraAccess.of(available: true, status: .restricted) == .denied)
        #expect(CameraAccess.of(available: false, status: .authorized) == .unavailable)
    }

    @Test @MainActor func anUnusableCameraPresentsNothing() {
        let c = MealCaptureCoordinator()
        #expect(!c.openCamera(access: .denied))
        #expect(!c.openCamera(access: .unavailable))
        #expect(!c.showCamera)
    }

    @Test func noMealsIsNoDataNotZero() {
        let totals = FoodDayTotals(meals: [])
        #expect(totals.kcal == nil && totals.protein == nil && totals.carbs == nil && totals.fat == nil)
    }

    @Test func aLineNeedsAValueAndATarget() {
        #expect(FoodDayTotals.fraction(50, of: 100) == 0.5)
        #expect(FoodDayTotals.fraction(nil, of: 100) == 0)
        #expect(FoodDayTotals.fraction(50, of: nil) == 0)
        #expect(FoodDayTotals.fraction(50, of: 0) == 0)
    }

    @Test func theDaysEnergyInOneLine() throws {
        #expect(FoodDayEnergy.line(nil, target: 900) == nil)
        let alone = try #require(FoodDayEnergy.line(640.4, target: nil))
        #expect(alone.contains("640") && !alone.contains("·"))
        let under = try #require(FoodDayEnergy.line(640, target: 900))
        #expect(under.contains("640") && under.contains("900") && under.contains("260"))
        // Past the target it says by how much, never a minus.
        let over = try #require(FoodDayEnergy.line(950, target: 900))
        #expect(over.contains("50") && !over.contains("-") && over != FoodDayEnergy.line(850, target: 900))
    }
}
