import Observation
import SwiftUI

/// The app's opening while it runs: launch, the member's gate and Home's first read are one scene, held by one overlay over all of them.
/// It always ends: Home stands and the orb lands, or another screen has something to say, or the longest wait is over. Nothing on Home is
/// hidden but while the overlay is there, so losing it can only show more.
@MainActor
@Observable
final class OpeningStage {
    private(set) var script: OpeningScript?
    private(set) var begun: Date?
    /// Since then Home is being uncovered.
    private(set) var landed: Date?
    /// The ground and the picture of the hour the opening began in.
    private(set) var page: LivingPage = .home(hour: 12)
    /// Where the orb weaves until Home stands; nil: the middle of the screen.
    private(set) var origin: OpeningOrb?

    /// Where the orb goes, as Home and the bar say it: Orbi beside his question, the orb in the bar.
    var orbi: CGRect?
    var bar: CGRect?
    /// The day's circle on Home: its bars are small grey pills until the wave has crossed it. nil: as always.
    private(set) var wake: DialWake?
    /// The sign-in page's orb, for the way from there.
    @ObservationIgnored var signInOrb: CGRect?

    @ObservationIgnored private var stands: Date?
    @ObservationIgnored private var opened = false
    /// Another screen spoke before the app came forward.
    @ObservationIgnored private var yielded = false
    /// A picture for review: the scene stands still at this second.
    @ObservationIgnored private(set) var frozen: Double?

    private static let dayKey = "fa.opening.day"

    var isUp: Bool { script != nil }
    /// The overlay draws Orbi and the bar's orb: their own wait.
    var carriesOrbs: Bool { script.map { $0.style != .fade } ?? false }

    /// Whether a piece of Home is there yet.
    func shows(_ piece: OpeningScript.Piece) -> Bool {
        guard let script, script.style != .fade else { return true }
        guard landed != nil else { return false }
        if let frozen { return frozen - script.least >= script.arrival(piece).start + 0.2 }
        return true
    }

    func animation(_ piece: OpeningScript.Piece, after delay: Double = 0) -> Animation {
        guard let script, landed != nil, frozen == nil else { return .easeOut(duration: 0.3) }
        let span = script.arrival(piece)
        return .timingCurve(0.16, 1, 0.3, 1, duration: span.length).delay(span.start + delay)
    }

    // MARK: Beginning

    /// The app comes forward for the first time since it was started.
    func open(still: Bool, largeText: Bool) {
        guard !opened else { return }
        opened = true
        // It was started behind the scenes and Home is already there.
        guard stands == nil, !yielded else { return }
        #if DEBUG
        if Showcase.isOn {
            guard Showcase.screen == .opening else { return }
            frozen = Showcase.openingMoment
            begin(Showcase.nutritionPage.flatMap(OpeningScript.Style.init(rawValue:)) ?? .light)
            return
        }
        #endif
        let today = ISO8601.dayString(Date(), calendar: .current)
        let style = OpeningScript.style(today: today, lastDay: UserDefaults.standard.string(forKey: Self.dayKey), still: still, largeText: largeText)
        if style == .light { UserDefaults.standard.set(today, forKey: Self.dayKey) }
        begin(style)
    }

    /// Signed in: the orb of the sign-in page goes over to Home.
    func cross(still: Bool) {
        stands = nil
        yielded = false
        orbi = nil
        bar = nil
        origin = signInOrb.map(OpeningOrb.init)
        withAnimation(.easeOut(duration: 0.3)) { begin(still ? .fade : .crossing) }
    }

    private func begin(_ style: OpeningScript.Style) {
        if style == .crossing, origin == nil { origin = SignInLook.usualOrb }
        page = HomeClock.page()
        landed = nil
        begun = Date()
        script = .of(style)
        wake = style == .light ? .waiting : nil
    }

    // MARK: Ending

    /// Home is on screen with its content.
    func homeStands() { if stands == nil { stands = Date() } }

    /// Another screen has something to show: the overlay goes at once.
    func giveWay() {
        yielded = true
        wake = nil
        guard isUp else { return }
        withAnimation(.easeOut(duration: 0.35)) { script = nil }
    }

    /// A touch: to the end if Home is there, else out of the way.
    func skip() { giveWay() }

    // MARK: The day's circle

    /// The circle can be seen: the wave crosses it at its moment, or now when it was further down the page. It outlives the overlay.
    func seeCircle() {
        guard wake == .waiting, let landed else { return }
        let start = landed.addingTimeInterval(OpeningScript.of(.light).circle ?? 0)
        wake = .from(max(start, Date().addingTimeInterval(0.15)))
    }

    func circleDone() { if frozen == nil { wake = nil } }

    /// Seconds since the wave began, below zero or nil while it has not.
    func circleTime(at date: Date) -> Double? {
        guard case .from(let start) = wake else { return nil }
        if let frozen { return frozen - OpeningScript.of(.light).least - (OpeningScript.of(.light).circle ?? 0) }
        return date.timeIntervalSince(start)
    }

    /// Runs as long as the overlay is there, and decides when it lands and when it goes.
    func run() async {
        while let script, !Task.isCancelled {
            step(script, at: Date())
            try? await Task.sleep(for: .milliseconds(33))
        }
    }

    private func step(_ script: OpeningScript, at now: Date) {
        guard let begun else { return }
        if frozen != nil {
            if landed == nil, stands != nil, orbi != nil, let frozen, frozen >= script.least { landed = now }
            return
        }
        switch script.step(since: now.timeIntervalSince(begun), stands: stands.map(now.timeIntervalSince), placed: orbi != nil || script.style == .fade,
                           landed: landed.map(now.timeIntervalSince)) {
        case .wait: break
        case .land: landed = now
        case .giveWay: giveWay()
        case .finish:
            // The real orbs stand exactly where the drawn ones are: no fade.
            var quiet = Transaction()
            quiet.disablesAnimations = true
            withTransaction(quiet) { self.script = nil }
        }
    }
}

// MARK: Home's side

/// A piece of Home that comes by itself when the app opens. The rest of the time it changes nothing.
struct OpeningArrival: ViewModifier {
    let piece: OpeningScript.Piece
    var after: Double = 0
    var rise: CGFloat = 0
    var scale: CGFloat = 1
    /// Out of focus until it is there, in points.
    var mist: CGFloat = 0
    @Environment(OpeningStage.self) private var stage: OpeningStage?

    func body(content: Content) -> some View {
        let here = stage?.shows(piece) ?? true
        content
            .scaleEffect(here ? 1 : scale)
            .blur(radius: here ? 0 : mist)
            .offset(y: here ? 0 : rise)
            .opacity(here ? 1 : 0)
            .animation(stage?.animation(piece, after: after) ?? .easeOut(duration: 0.3), value: here)
    }
}

/// Tells the opening where a view stands, while it is there to hear it.
struct OpeningPlace: ViewModifier {
    let target: ReferenceWritableKeyPath<OpeningStage, CGRect?>
    /// It is one of the two orbs the opening draws itself until it is over.
    var isOrb = false
    @Environment(OpeningStage.self) private var stage: OpeningStage?

    func body(content: Content) -> some View {
        content
            .opacity(isOrb && stage?.carriesOrbs == true ? 0 : 1)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                guard let stage, stage.isUp, stage[keyPath: target] != frame else { return }
                stage[keyPath: target] = frame
            }
    }
}

extension View {
    func arrives(_ piece: OpeningScript.Piece, after: Double = 0, rise: CGFloat = 0, scale: CGFloat = 1, mist: CGFloat = 0) -> some View {
        modifier(OpeningArrival(piece: piece, after: after, rise: rise, scale: scale, mist: mist))
    }

    func tellsOpening(_ target: ReferenceWritableKeyPath<OpeningStage, CGRect?>, isOrb: Bool = false) -> some View {
        modifier(OpeningPlace(target: target, isOrb: isOrb))
    }
}
