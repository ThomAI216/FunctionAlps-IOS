import Foundation
import Testing
@testable import FunctionAlps

/// Coffees on the day page's circle: beans outside the ring, never counted among the supplements.
struct HubMarksTests {
    @Test func coffeesAreSignsOnly() {
        let marks = DrinkLogic.caffeineMarks([(minute: 8 * 60, mg: 80), (minute: 15 * 60 + 5, mg: 60)])
        let layer = DialSupplements(.empty, coffees: marks)
        #expect(layer.marks.map(\.minute) == [8 * 60, 15 * 60])
        #expect(layer.marks.allSatisfy { $0.sign == .bean && $0.ticked })
        #expect(layer.items.isEmpty)
        #expect(layer.tickedCount == 0)
    }
}
