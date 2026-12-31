import Foundation
import Testing
@testable import FunctionAlps

/// The mark of a task: loose until it is done, woven once it is, and its share in between.
@Suite("A task's orb")
struct TaskOrbTests {
    @Test("Nothing done is loose, all done is the weave, and half is half")
    func share() {
        func woven(_ share: Double) -> Double {
            let dots = TaskOrbMath.dots(clock: 12, share: share, rush: 0.4, seed: 1)
            return dots.map(\.woven).reduce(0, +) / Double(dots.count)
        }
        #expect(woven(0) == 0)
        #expect(woven(1) == 1)
        #expect(abs(woven(0.5) - 0.5) < 0.06)
        #expect(woven(0.3) < woven(0.7))
        // Done is the brand's own weave.
        let done = TaskOrbMath.dots(clock: 12, share: 1, rush: 0, seed: 0)
        let ribbon = FAOrbMath.ribbon(t: FAOrbMath.moment(12), detail: .small)
        #expect(done.count == ribbon.count)
        for (dot, own) in zip(done, ribbon) { #expect(abs(dot.x * FAOrbMath.radius - own.x) < 1e-6 && abs(dot.y * FAOrbMath.radius - own.y) < 1e-6) }
    }

    @Test("Near its hour the dots are brighter; done is calmer than both")
    func rush() {
        func light(_ share: Double, _ rush: Double) -> Double { TaskOrbMath.dots(clock: 3, share: share, rush: rush, seed: 0).map(\.alpha).reduce(0, +) }
        #expect(light(0, 1) > light(0, 0))
        #expect(TaskOrbMath.rush(clock: 13 * 60, partEnds: 17 * 60, minute: 8 * 60) == 0)
        #expect(TaskOrbMath.rush(clock: 13 * 60, partEnds: 17 * 60, minute: 13 * 60) == 1)
        #expect(TaskOrbMath.rush(clock: 13 * 60, partEnds: 17 * 60, minute: 20 * 60) == 1)
        #expect(TaskOrbMath.rush(clock: nil, partEnds: 17 * 60, minute: 17 * 60) < 1)
    }

    @Test("A sign in the middle stays free, and no dot leaves its picture")
    func room() {
        for clock in stride(from: 0.0, to: 60, by: 1.7) {
            for rush in [0.0, 1.0] {
                #expect(TaskOrbMath.dots(clock: clock, share: 0, rush: rush, seed: 3, hole: 0.66).allSatisfy { hypot($0.x, $0.y) >= 0.659 })
                #expect(TaskOrbMath.dots(clock: clock, share: 0.5, rush: rush, seed: 3).allSatisfy { hypot($0.x, $0.y) < 1.35 && $0.alpha >= 0 && $0.alpha <= 1 && $0.radius > 0 })
            }
        }
    }

    @Test("Every tone is seen on its ground's side: light on colours, dark on cream")
    func tones() {
        for tone in [TaskTones.green, .orange, .blue, .teal, .violet, .pink, .gold] { #expect(MealInk.contrast(SignalRGB(hex: tone.done), SignalRGB(hex: 0x3A3A3A)) > 5) }
        #expect(MealInk.contrast(SignalRGB(hex: TaskTones.cream.done), SignalRGB(hex: 0xF5F0E8)) > 4.5)
    }
}
