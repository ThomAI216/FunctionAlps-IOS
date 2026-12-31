import Foundation
import Testing
@testable import FunctionAlps

/// A voice is what rises over the room, whatever the room sounds like (docs/orbi.md, "Less of the room").
@Suite("The microphone: a voice or the room")
struct SpeechGateTests {
    /// The same noise at every run.
    private struct Dice {
        var state: UInt64 = 42
        mutating func roll() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(state >> 33) / Double(UInt32.max >> 1) * 2 - 1
        }
    }

    /// One room, heard in pieces of 20 ms.
    private struct Room {
        var gate = SpeechGate()
        var spoke = false
        var dice = Dice()
        let noise: Double
        var swing = 1.0

        mutating func hum(_ seconds: Double) {
            for _ in 0..<Int(seconds / 0.02) { hear(noise + dice.roll() * swing) }
        }

        /// Words of a third of a second with a short gap after each: a voice at `level` over the noise.
        mutating func talk(_ seconds: Double, level: Double) {
            for piece in 0..<Int(seconds / 0.02) {
                let gap = piece % 22 >= 16
                hear(gap ? noise + dice.roll() * swing : max(noise, level + dice.roll() * 4))
            }
        }

        private mutating func hear(_ level: Double) {
            gate.hear(decibels: level, seconds: 0.02)
            if gate.speaking { spoke = true }
        }

        func phase(most: Double = 300) -> SpeechGate.Phase { gate.phase(rest: 3, most: most) }
    }

    @Test("A quiet room is no speech, and a recording in it is still waiting")
    func quiet() {
        var room = Room(noise: -72)
        room.hum(20)
        #expect(!room.spoke && room.phase() == .waiting && room.gate.loudness == 0)
        #expect(!room.gate.heard(within: 6))
    }

    @Test("A steady noise is no speech, soft or loud", arguments: [-55.0, -42, -30, -22])
    func steady(_ noise: Double) {
        var room = Room(noise: noise, swing: 2)
        room.hum(20)
        #expect(!room.spoke && room.phase() == .waiting && room.gate.loudness < 0.1)
    }

    @Test("A café swings more than a fan, and is still the room")
    func cafe() {
        var room = Room(noise: -38, swing: 4)
        room.hum(30)
        #expect(!room.spoke && room.phase() == .waiting)
    }

    @Test("Noise, then a voice, then noise: it begins with the voice and is over once the voice has rested", arguments: [(-72.0, -30.0), (-42, -20), (-34, -14)])
    func between(_ noise: Double, _ voice: Double) {
        var room = Room(noise: noise, swing: 2)
        room.hum(5)
        #expect(room.phase() == .waiting)
        room.talk(4, level: voice)
        #expect(room.gate.speaking && room.phase() == .speaking && room.gate.heard(within: 0.5))
        room.hum(2)
        // A breath is no end.
        #expect(!room.gate.speaking && room.phase() == .speaking && room.gate.heard(within: 2.5))
        room.hum(1.5)
        #expect(room.phase() == .over && !room.gate.heard(within: 2.5))
        room.talk(1, level: voice)
        #expect(room.phase() == .speaking)
    }

    @Test("They speak from the first instant")
    func atOnce() {
        var room = Room(noise: -50)
        room.talk(1.5, level: -26)
        #expect(room.gate.speaking)
    }

    @Test("A fan that starts later becomes the room within a few seconds")
    func later() {
        var gate = SpeechGate()
        for _ in 0..<250 { gate.hear(decibels: -60, seconds: 0.02) }
        for _ in 0..<300 { gate.hear(decibels: -35, seconds: 0.02) }
        #expect(!gate.speaking && gate.room == -35 && gate.loudness == 0)
        #expect(gate.phase(rest: 0.5, most: 300) == .over)
    }

    @Test("Speech that never ends stays speech, until the longest a recording may be")
    func endless() {
        var room = Room(noise: -45, swing: 2)
        room.talk(59, level: -20)
        #expect(room.gate.speaking && room.phase(most: 60) == .speaking)
        room.talk(1.5, level: -20)
        #expect(room.phase(most: 60) == .tooLong)
    }

    @Test("A door is no voice; nothing measured doubts nobody; silence without a number is silence")
    func edges() {
        #expect(SpeechGate().heard(within: 1) && SpeechGate().phase(rest: 1, most: 9) == .waiting)
        var gate = SpeechGate()
        for _ in 0..<100 { gate.hear(decibels: -.infinity, seconds: 0.02) }
        gate.hear(decibels: -5, seconds: 0.1)
        for _ in 0..<100 { gate.hear(decibels: -.infinity, seconds: 0.02) }
        #expect(!gate.speaking && !gate.heard(within: 60) && gate.loudness == 0)
        gate.hear(decibels: 0, seconds: 0)
        #expect(abs(gate.clock - 4.1) < 0.001)
    }

    @Test("Long pieces of sound count as long as they are")
    func pieces() {
        var gate = SpeechGate()
        for _ in 0..<20 { gate.hear(decibels: -70, seconds: 0.25) }
        #expect(abs(gate.clock - 5) < 0.001)
        for _ in 0..<2 { gate.hear(decibels: -20, seconds: 0.25) }
        #expect(gate.speaking && gate.loudness > 0.8)
    }

    @Test("The wave: the newest at the end, never more than it keeps, silence before the first sound")
    func wave() {
        var wave = VoiceWave()
        for place in 0..<1000 { wave.add(Double(place % 2), seconds: 0.02) }
        #expect(wave.bars.count == VoiceWave.kept && wave.bars.allSatisfy { $0 == 1 })
        #expect(VoiceWave.row([0.2, 0.9], count: 4) == [0, 0, 0.2, 0.9] && VoiceWave.row([0.1, 0.2, 0.9], count: 2) == [0.2, 0.9] && VoiceWave.row([1], count: 0).isEmpty)
        let still = VoiceWave.still(0.8, count: 5)
        #expect(still[2] == 0.8 && still[0] == still[4] && still[0] < still[1] && VoiceWave.still(0, count: 3) == [0, 0, 0])
    }
}
