import Testing
@testable import FunctionAlps

@Suite("Micro trend")
struct MicroTrendTests {
    @Test("Fewer than two measured days says nothing")
    func needsTwoDays() {
        #expect(MicroTrend.direction([]) == nil)
        #expect(MicroTrend.direction([12]) == nil)
    }

    @Test("The last two days against the week's mean")
    func direction() {
        #expect(MicroTrend.direction([10, 10, 20, 20]) == .up)
        #expect(MicroTrend.direction([20, 20, 10, 10]) == .down)
        #expect(MicroTrend.direction([10, 10, 10]) == .stable)
    }

    @Test("The bars reach the highest day or the target, and never divide by zero")
    func ceiling() {
        #expect(MicroTrend.ceiling([0.4, 0.8], target: 1.6) == 1.6)
        #expect(MicroTrend.ceiling([120], target: 90) == 120)
        #expect(MicroTrend.ceiling([0], target: nil) == 1)
    }
}
