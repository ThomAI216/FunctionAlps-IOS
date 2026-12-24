import Combine
import SwiftUI

/// Seconds for the shaders and the drawings: small enough for a float, the same everywhere so that all move together.
enum LivingTime {
    /// The moment shown when nothing may move.
    static let still: Double = 40

    static func seconds(_ date: Date) -> Double { date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3_600) }

    @MainActor static let powerChanges: AnyPublisher<Notification, Never> = NotificationCenter.default
        .publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: DispatchQueue.main).eraseToAnyPublisher()
}

/// How often the grounds and their drawings are made again, in seconds between two pictures.
enum LivingPace {
    static let usual: Double = 1.0 / 12.0
    /// Low Power Mode slows them down and never stops them (owner, 2026-12-24): every eighth frame of a screen at 60. Slower than this
    /// a crest of the tide, up to 30 points a second, is seen to step.
    static let slowest: Double = 1.0 / 7.5

    static func interval(_ usual: Double, saving: Bool) -> Double { saving ? max(usual, min(usual * 2, slowest)) : usual }
}

/// Draws its content a few times a second while it is on screen, less often in Low Power Mode. It rests when scrolled away and in the
/// background; with Reduce Motion it shows one still moment. Under another page or tab the system draws nothing, so there is nothing to
/// do here: a rest of our own there, on `onDisappear`, could outlast the page's return (docs/LIVING_GROUND.md).
struct LivingClock<Content: View>: View {
    var interval: Double = LivingPace.usual
    /// Nothing in it moves at this hour.
    var calm = false
    /// It is there before it is seen. The drawings are not: a long page would hold the picture of each of them.
    var keeps = false
    @ViewBuilder let content: (Double) -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var onScreen = false
    @State private var saving = ProcessInfo.processInfo.isLowPowerModeEnabled

    var body: some View {
        let holds: Bool = reduceMotion || calm
        // Not `!= .active`: behind the control centre or a system question the page is still seen.
        let rests: Bool = holds || !onScreen || scenePhase == .background
        ZStack {
            if keeps || onScreen {
                TimelineView(.animation(minimumInterval: LivingPace.interval(interval, saving: saving), paused: rests)) { timeline in
                    content(holds ? LivingTime.still : LivingTime.seconds(timeline.date))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .modifier(OnScreenModifier(visible: $onScreen))
        // Read again on the way back too: the change may have come while nobody listened.
        .onAppear { readPower() }
        .onChange(of: scenePhase) { readPower() }
        .onReceive(LivingTime.powerChanges) { _ in readPower() }
    }

    private func readPower() {
        let now = ProcessInfo.processInfo.isLowPowerModeEnabled
        if saving != now { saving = now }
    }
}

/// The colours of the ground, as large as the screen (shaders `livingHome` and `livingSection`). They have no edge finer than a few
/// points, so one dot of the picture per point is enough: a ninth of the work on a phone with three.
struct LivingPane: View {
    let page: LivingPage
    let mountain: Bool
    /// How far down the page the upper edge of this view stands, and how long the page is.
    let scroll: CGFloat
    let length: CGFloat
    let size: CGSize
    /// Where the upper edge of this view stands on the screen, and whether the ground deepens towards the screen's foot.
    let origin: CGFloat
    let foot: Bool
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let shrink: CGFloat = max(1, displayScale)
        LivingClock(keeps: true) { time in
            Rectangle()
                .fill(Color(page.base))
                .frame(width: size.width / shrink, height: size.height / shrink)
                .colorEffect(shader(time, shrink: shrink))
                .drawingGroup(opaque: true)
                .scaleEffect(shrink, anchor: .topLeading)
                .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .frame(width: size.width, height: size.height)
    }

    private func shader(_ time: Double, shrink: CGFloat) -> Shader {
        let unit = Float(LivingPlan.width / Double(size.width) * Double(shrink))
        let down = Float(scroll / shrink), long = Float(length / shrink)
        let deepens = deepening(shrink)
        if case .home(let hour) = page { return home(LivingSky.at(hour), hour: hour, unit: unit, down: down, long: long, time: Float(time), deepens: deepens) }
        let tone: LivingTone = page.tone ?? .trends
        return ShaderLibrary.livingSection(
            .float(unit), .float(down), .float(long), .float(Float(time)), deepens, Self.argument(page.foot),
            Self.argument(tone.deep), Self.argument(tone.middle), Self.argument(tone.low), Self.argument(tone.light), Self.argument(tone.corner)
        )
    }

    private func home(_ sky: LivingSky, hour: Double, unit: Float, down: Float, long: Float, time: Float, deepens: Shader.Argument) -> Shader {
        // Without the mountain the slope begins at the top, and there is no foot for the clouds to gather at.
        let points: Double = LivingPlan.width / Double(size.width)
        let melt = LivingMountain.at(hour, morning: hour < 10).melt
        let start: Float = mountain ? Float(melt.lowerBound * points) : 0
        let end: Float = mountain ? Float(melt.upperBound * points) : -700
        return ShaderLibrary.livingHome(
            .float(unit), .float(down), .float(long), .float(time), .float2(start, end),
            .float4(Float(sky.patches), Float(sky.veils), Float(sky.clouds), Float(sky.night)),
            deepens, Self.argument(sky.foot),
            Self.argument(sky.deep), Self.argument(sky.middle), Self.argument(sky.low), Self.argument(sky.light),
            Self.argument(sky.corner), Self.argument(sky.veil), Self.argument(sky.shade)
        )
    }

    /// In dots of the picture: this view's upper edge on the screen, the screen's foot, how far up the deepening begins, and whether it does.
    private func deepening(_ shrink: CGFloat) -> Shader.Argument {
        let screen: CGFloat = UIScreen.main.bounds.height
        return .float4(Float(origin / shrink), Float(screen / shrink), Float(CGFloat(LivingFoot.room) / shrink), foot ? Float(1) : Float(0))
    }

    private static func argument(_ color: SignalRGB) -> Shader.Argument { .float3(Float(color.r), Float(color.g), Float(color.b)) }
}
