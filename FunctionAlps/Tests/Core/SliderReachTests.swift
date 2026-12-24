import SwiftUI
import Testing
import UIKit
@testable import FunctionAlps

/// The finger must reach the whole bar whatever stands on it. The area was once as wide as the longest piece of the line, so from 6 up the orb
/// lay outside it and a score could not be taken again (owner, 2026-12-24).
@MainActor
@Suite("Sliders — the finger reaches the whole bar at every score")
struct SliderReachTests {
    private static let wide: CGFloat = 330

    /// The areas that take the finger, in the slider's own points, once it is laid out in a window.
    private func areas(_ slider: some View) -> [CGRect] {
        let host = UIHostingController(rootView: slider.frame(width: Self.wide, height: 60).ignoresSafeArea())
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: Self.wide, height: 60))
        window.rootViewController = host
        window.isHidden = false
        host.view.layoutIfNeeded()
        defer { window.isHidden = true }
        func all(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(all) }
        return all(host.view).filter { $0 is SliderTouchView }.map { $0.convert($0.bounds, to: host.view) }
    }

    @Test("The check-in's score, unanswered and from 1 to 10", arguments: [nil] + (1...10).map(Optional.some))
    func score(value: Int?) throws {
        let ink = CheckinCardInk(kind: .energy, waiting: value == nil, dark: false)
        let found = areas(CheckinSlider(label: "Energy", value: value, spoken: "", ink: ink) { _ in })
        let area = try #require(found.first)
        #expect(found.count == 1 && area.width >= Self.wide)
    }

    @Test("The night, short and long", arguments: [("22:30", "06:30"), ("05:00", "09:30"), ("20:00", "11:00")])
    func night(bed: String, wake: String) throws {
        let ink = CheckinCardInk(kind: .sleep, waiting: false, dark: false)
        let area = try #require(areas(NightSlider(bed: bed, wake: wake, told: true, ink: ink) { _, _ in }).first)
        #expect(area.width >= Self.wide)
    }

    @Test("How a meal felt, every answer", arguments: [nil] + MealFeedback.Read.allCases.map(Optional.some))
    func meal(read: MealFeedback.Read?) throws {
        let ink = CheckinCardInk(kind: .energy, waiting: read == nil, dark: false)
        let area = try #require(areas(MealFeltSlider(label: "Energy", words: MealFeedbackCopy.focusWords(), read: .constant(read), ink: ink)).first)
        #expect(area.width >= Self.wide)
    }
}
