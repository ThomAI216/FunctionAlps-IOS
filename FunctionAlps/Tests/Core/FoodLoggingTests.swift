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
}
