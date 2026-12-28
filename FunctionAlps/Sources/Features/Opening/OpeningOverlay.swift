import SwiftUI

/// The deep green every start of the app begins on: the system shows it (`LaunchBackground`) before anything of ours can run, so it cannot
/// follow the hour.
enum OpeningGround {
    static let flat = SignalRGB(hex: 0x10291F)
    static let glow = SignalRGB(hex: 0x1D4A36)
    static let rim = SignalRGB(hex: 0x0B1C15)
    static var middle: UnitPoint { UnitPoint(x: 0.5, y: 0.458) }

    /// Where the orb weaves while nothing else is there.
    static func orb(_ script: OpeningScript, in size: CGSize) -> OpeningOrb {
        OpeningOrb(x: Double(size.width) / 2, y: Double(size.height) * 0.458, side: script.orb * Double(size.width) / 402)
    }
}

/// Over the whole app while it opens. One canvas: the ground that opens around the orb, the mountain's grains, the orb.
struct OpeningOverlay: View {
    let stage: OpeningStage
    /// Kept, so that it still draws while it fades out.
    let script: OpeningScript
    let begun: Date
    @State private var grains: MountainGrains?

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if script.style == .crossing { crossing }
                TimelineView(.animation(minimumInterval: 1.0 / 60)) { timeline in
                    canvas(moment(timeline.date, size: geo.size))
                }
            }
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { stage.skip() }
        .modifier(OpeningTouches(stage: stage, script: script))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "app.loading", defaultValue: "Loading FunctionAlps"))
        .task(id: stage.picture) {
            guard script.style == .dots, let place = stage.picture ?? guess, grains?.place != place else { return }
            grains = await MountainPicture.read(place)
        }
    }

    /// The picture is read before Home has said which one it is.
    private var guess: MountainGrains.Place? {
        guard case .home(let hour) = stage.page else { return nil }
        return .init(mountain: .at(hour, morning: hour < Double(HomeLayout.middayHour)), width: Double(UIScreen.main.bounds.width), extra: 0, hour: hour)
    }

    /// The sign-in page's own ground, the same as Home's: it goes once Home stands behind it.
    private var crossing: some View {
        MountainGround(page: stage.page)
            .opacity(stage.landed == nil ? 1 : 0)
            .animation(.easeInOut(duration: script.uncover.length).delay(script.uncover.start), value: stage.landed)
    }

    private func moment(_ date: Date, size: CGSize) -> OpeningPicture {
        var since: Double = max(0, date.timeIntervalSince(begun))
        var landed: Double? = stage.landed.map { max(0, date.timeIntervalSince($0)) }
        if let frozen = stage.frozen {
            since = frozen
            landed = stage.landed == nil ? nil : frozen - script.least
        }
        let centre = (script.style == .crossing ? stage.origin : nil) ?? OpeningGround.orb(script, in: size)
        let landing = landed.flatMap { time in
            stage.orbi.map { orbi in
                OpeningDots.Landing(orbi: OpeningOrb(orbi), bar: stage.bar.map(OpeningOrb.init), time: time, glide: script.glide, tone: script.tone,
                                    light: stage.page.dark ? 1 : 0)
            }
        }
        return OpeningPicture(script: script, since: since, clock: date.timeIntervalSinceReferenceDate, landed: landed, centre: centre, landing: landing,
                              cards: stage.cards, dark: stage.page.dark, grains: grains)
    }

    private func canvas(_ picture: OpeningPicture) -> some View {
        Canvas { context, size in OpeningPainter.paint(picture, in: &context, size: size) }
    }
}

/// While the orb gathers a touch means "enough"; once Home is nearly there it is for Home.
private struct OpeningTouches: ViewModifier {
    let stage: OpeningStage
    let script: OpeningScript
    @State private var through = false

    func body(content: Content) -> some View {
        content
            .allowsHitTesting(!through)
            .task(id: stage.landed) {
                guard stage.landed != nil else { return }
                try? await Task.sleep(for: .seconds(script.open))
                through = true
            }
    }
}

/// Home's picture and colours without anything on them: under the sign-in page, and under the orb on its way from there. There is no bar,
/// so the ground does not deepen at its foot: words stand down to there.
struct MountainGround: View {
    let page: LivingPage

    var body: some View {
        GeometryReader { geo in
            Color.clear
                .livingGround(page, mountain: true, bar: false)
                .overlay(alignment: .top) {
                    if case .home(let hour) = page, geo.size.width > 0 {
                        LivingMountainView(hour: hour, mountain: .at(hour, morning: hour < Double(HomeLayout.middayHour)), width: geo.size.width)
                    }
                }
        }
        .background { Color(page.base) }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// While the app looks for the member and there is no opening over it: the same ground, the same orb.
struct LaunchView: View {
    /// Not at once: on a start the opening is about to cover it with its loose dots.
    @State private var late = false

    var body: some View {
        GeometryReader { geo in
            let orb = OpeningGround.orb(.of(.back), in: geo.size)
            Color(OpeningGround.flat)
                .overlay {
                    FAOrbMark(size: CGFloat(orb.side), tone: .white).position(x: CGFloat(orb.x), y: CGFloat(orb.y))
                        .opacity(late ? 1 : 0)
                }
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "app.loading", defaultValue: "Loading FunctionAlps"))
        .task {
            try? await Task.sleep(for: .milliseconds(700))
            withAnimation(.easeOut(duration: 0.4)) { late = true }
        }
    }
}
