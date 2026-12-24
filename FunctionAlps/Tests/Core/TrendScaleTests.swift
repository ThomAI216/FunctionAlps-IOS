import Foundation
import Testing
@testable import FunctionAlps

/// Where an opened signal's days, average, goal and edge stand (approved mockup, 2026-12-24).
@Suite("Trends scale — one step is seen, a high average stands high, the goal has its line")
struct TrendScaleTests {
    private let span: Double = 146

    private func line(_ values: [Double?], unit: TrendLine.Unit = .outOfTen) -> TrendLine {
        let present = values.compactMap { $0 }
        return TrendLine(days: values.indices.map { "2026-11-0\($0 + 1)" }, values: values, scores: values, unit: unit,
                         average: present.isEmpty ? nil : present.reduce(0, +) / Double(present.count), previousAverage: nil)
    }

    private func scale(_ values: [Double?], unit: TrendLine.Unit = .outOfTen, low: Bool = false) throws -> TrendScale {
        try #require(TrendScale(line(values, unit: unit), low: low, span: span))
    }

    @Test("Energy at 6.3 stands above the middle, one step is a clear rise, and ten is the line at the top")
    func energy() throws {
        let s = try scale([6, 6, 6, 6, 7, 7, 6])
        #expect(s.y(6.3) < span / 2)
        #expect(s.y(6) - s.y(7) > 27)
        #expect(s.y(10) == 0 && s.edge == 10)
        #expect(s.y(7) > s.y(8.5) && s.y(8.5) > s.y(10))
    }

    @Test("The average stands as high as it is")
    func averages() throws {
        let high = try scale([8, 8, 9, 8, 7, 8, 9]), low = try scale([5, 3, 4, 3, 2, 4, 3])
        #expect(high.y(8.1) < span * 0.4 && low.y(3.4) > span * 0.65)
        #expect(low.y(3) - low.y(4) > 15)
    }

    @Test("Stress is upside down: the calmest is the line at the foot and its goal lies just above it")
    func stress() throws {
        let s = try scale([8, 8, 7, 7, 5, 5, 4], low: true)
        #expect(s.edge == 1 && abs(s.y(1) - span) < 0.001)
        #expect(s.y(8) < s.y(4) && s.y(4) < s.y(3) && s.y(3) < s.y(1))
    }

    @Test("Everything stays inside and in order, for any days, in every unit")
    func order() throws {
        for low in [false, true] {
            for days in [[1.0, 10], [10, 10], [1, 1], [5], [2, 9, 4], [9, 10, 10]] {
                for unit in [TrendLine.Unit.outOfTen, .outOfHundred] {
                    let k: Double = unit == .outOfHundred ? 10 : 1
                    let s = try scale(days.map { $0 * k }, unit: unit, low: low)
                    let ys: [Double] = stride(from: 1.0, through: 10, by: 0.5).map { s.y($0 * k) }
                    #expect(ys.allSatisfy { $0 >= 0 && $0 <= span })
                    #expect(zip(ys, ys.dropFirst()).allSatisfy { $0 >= $1 })
                }
            }
        }
        #expect(try scale([11.5, 8], unit: .hours).edge == 11.5)
        #expect(TrendScale(line([nil, nil]), low: false, span: span) == nil)
    }

    @Test("The labels at the left never touch and stay in the picture")
    func labels() {
        #expect(TrendScale.apart([20, 60, 100], bottom: 170) == [20, 60, 100])
        let close = TrendScale.apart([20, 58, 55], bottom: 170)
        #expect(close[2] == 55 && close[1] == 71 && close[0] == 20)
        let foot = TrendScale.apart([166, 165, 160], bottom: 169).sorted()
        #expect(foot[2] <= 169 && zip(foot, foot.dropFirst()).allSatisfy { $1 - $0 >= 16 })
    }

    @Test("A figure goes to the free side of its day")
    func figures() {
        #expect(TrendScale.over(7, average: 6.3, y: 50, reach: 16, lines: [70]))
        #expect(!TrendScale.over(6, average: 6.3, y: 80, reach: 16, lines: [70]))
        #expect(!TrendScale.over(9, average: 8, y: 20, reach: 16, lines: [4]))
        #expect(TrendScale.over(9, average: 8, y: 20, reach: 16, lines: [4, 36]))
    }

    @Test("A goal is one of its signal's own numbers, or it is not drawn; stress is reached from above")
    func goals() throws {
        #expect(SignalGoal(signal: "energy", target: 8.5, unit: nil)?.text == TrendsFormat.oneDecimal(8.5))
        #expect(SignalGoal(signal: "digestion", target: 8, unit: nil)?.value == 80)
        #expect(SignalGoal(signal: "sleep", target: 8, unit: "hours")?.hours == true)
        #expect(SignalGoal(signal: "energy", target: 80, unit: "kg") == nil && SignalGoal(signal: "weight", target: 7, unit: nil) == nil)
        #expect(SignalGoal(signal: nil, target: 7, unit: nil) == nil && SignalGoal(signal: "mood", target: nil, unit: nil) == nil)
        let stress = try #require(SignalGoal(signal: "stress", target: 3, unit: nil)), mood = try #require(SignalGoal(signal: "mood", target: 7, unit: nil))
        #expect(stress.reached(by: 2.8) && !stress.reached(by: 4) && mood.reached(by: 7) && !mood.reached(by: 6.9))
    }
}
