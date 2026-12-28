import SwiftUI

/// Orbi's globe, in the states of the website's orb. The same points travel from any mode to any other, never a cut. `.wave` is exactly
/// `FAOrbMark`. Decorative: hidden from VoiceOver, like `FAOrbMark`. It rests off screen and in the background; with Reduce Motion it is
/// a still picture of its mode, and a change is a fade.
struct OrbiGlobe: View {
    private let mode: OrbiGlobeMode
    private let size: CGFloat
    private let tone: FAOrbMark.Tone
    private let points: OrbiGlobePoints
    /// Seconds this globe runs ahead, so that several side by side do not move as one.
    private let ahead: Double
    /// The voice's loudness, 0…1, asked at every picture; it only counts while the points connect.
    private let level: @MainActor () -> Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var onScreen = true
    @State private var clock: OrbiGlobeClock

    init(mode: OrbiGlobeMode, size: CGFloat, tone: FAOrbMark.Tone = .brand, points: OrbiGlobePoints = .full, ahead: Double = 0,
         level: @escaping @MainActor () -> Double = { 0 }) {
        self.mode = mode
        self.size = size
        self.tone = tone
        self.level = level
        self.points = points
        self.ahead = ahead
        _clock = State(initialValue: OrbiGlobeClock(points: points))
    }

    var body: some View {
        Group {
            if reduceMotion { resting } else { moving }
        }
        .frame(width: size, height: size)
        .modifier(OnScreenModifier(visible: $onScreen))
        .accessibilityHidden(true)
        .onAppear { OrbiGlobeModel.warm() }
    }

    private var moving: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !onScreen || scenePhase != .active)) { timeline in
            canvas(clock.picture(mode, at: timeline.date.timeIntervalSinceReferenceDate + ahead, level: level()))
        }
    }

    private var resting: some View {
        ZStack {
            canvas(OrbiGlobePicture.still(mode, points: points)).id(mode).transition(.opacity)
        }
        .animation(.easeInOut(duration: 0.4), value: mode)
    }

    private func canvas(_ picture: OrbiGlobePicture) -> some View {
        let tone = self.tone
        let side: CGFloat = size * CGFloat(OrbiGlobePainter.room)
        return Canvas { context, canvasSize in
            OrbiGlobePainter.paint(picture, tone: tone, in: &context, size: canvasSize)
        }
        .frame(width: side, height: side)
    }
}

/// The globe's own memory between two pictures: the passage under way and the voice, smoothed. Not observed: the timeline asks it.
@MainActor
final class OrbiGlobeClock {
    private let points: OrbiGlobePoints
    private var motion: OrbiGlobeMotion?
    private var last: Double = 0
    private var loudness: Double = 0

    init(points: OrbiGlobePoints = .full) { self.points = points }

    func picture(_ mode: OrbiGlobeMode, at time: Double, level: Double) -> OrbiGlobePicture {
        let now: Double = max(time, last)
        loudness = Self.follow(loudness, toward: level, over: motion == nil ? 0 : now - last)
        last = now
        var current: OrbiGlobeMotion = motion ?? OrbiGlobeMotion(mode, at: now, points: points)
        current.go(to: mode, at: now, level: loudness)
        motion = current
        if current.mode == .wave, current.arrived(at: now) {
            return .wave(FAOrbMath.wave(t: FAOrbMath.moment(now), detail: points.detail))
        }
        return .points(current.frame(at: now, level: loudness))
    }

    /// Quick to rise with a word, slow to fall after it.
    nonisolated static func follow(_ value: Double, toward level: Double, over seconds: Double) -> Double {
        let goal: Double = level.isFinite ? FineMath.clamp(level) : 0
        let pace: Double = goal > value ? 0.08 : 0.4
        let step: Double = 1 - exp(-min(0.2, max(0, seconds)) / pace)
        return value + (goal - value) * step
    }
}

#Preview {
    VStack(spacing: 40) {
        ForEach(OrbiGlobeMode.allCases, id: \.self) { OrbiGlobe(mode: $0, size: 130) }
    }
    .padding()
    .background(FAColor.cream)
}
