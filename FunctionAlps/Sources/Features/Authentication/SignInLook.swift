import SwiftUI

/// The sign-in page's colours, from Home's ground of the hour.
struct SignInLook: Equatable {
    let page: LivingPage

    var dark: Bool { page.dark }
    var ink: Color { page.ink }
    var muted: Color { page.muted }
    var field: Color { Color.white.opacity(dark ? 0.16 : 0.72) }
    var rim: Color { dark ? Color.white.opacity(0.34) : Color(hex: 0x14231F, opacity: 0.18) }
    var error: Color { dark ? Color(hex: 0xFFD2CB) : Color(hex: 0x8E1F17) }

    /// Where the orb stands on the page's first step, for a picture taken without the page.
    @MainActor static var usualOrb: OpeningOrb {
        let size = UIScreen.main.bounds.size
        return OpeningOrb(x: Double(size.width) / 2, y: 236 * Double(size.height) / 874, side: 226)
    }
}

/// The picture and the ground of the hour. `pale`: most of the picture goes back into the ground's own colour, for a long step of words.
struct SignInGround: View {
    let look: SignInLook
    let pale: Bool

    var body: some View {
        MountainGround(page: look.page)
            .overlay { Color(look.page.base).opacity(pale ? 0.86 : 0).ignoresSafeArea() }
            .accessibilityHidden(true)
    }
}

/// The dots, loose over the whole screen, then the orb in its place. With Reduce Motion it is there, still.
struct SignInOrb: View {
    let orb: OpeningOrb?
    @State private var begun = Date()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            if let orb {
                TimelineView(.animation(minimumInterval: 1.0 / 60, paused: reduceMotion || scenePhase != .active)) { timeline in
                    SignInOrbDrawing(orb: orb, since: reduceMotion ? 9 : max(0, timeline.date.timeIntervalSince(begun)),
                                     clock: reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct SignInOrbDrawing: View, Animatable {
    var orb: OpeningOrb
    let since: Double
    let clock: Double

    nonisolated var animatableData: AnimatablePair<Double, AnimatablePair<Double, Double>> {
        get { AnimatablePair(orb.x, AnimatablePair(orb.y, orb.side)) }
        set { orb = OpeningOrb(x: newValue.first, y: newValue.second.first, side: newValue.second.second) }
    }

    var body: some View {
        Canvas { context, size in
            let gather = OpeningScript.Span(start: 0.35, length: 1.35)
            OpeningPainter.marks(OpeningDots.marks(since: since, clock: clock, gather: gather, centre: orb, landing: nil, size: size), share: 1, in: &context)
        }
    }
}

/// The page's own words come up one after the other, once.
struct SignInArrival: ViewModifier {
    let order: Int
    @State private var here = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(here ? 1 : 0)
            .offset(y: here || reduceMotion ? 0 : 20)
            .onAppear {
                withAnimation(reduceMotion ? .easeOut(duration: 0.3) : .timingCurve(0.16, 1, 0.3, 1, duration: 0.8).delay(0.9 + 0.18 * Double(order))) { here = true }
            }
    }
}

struct SignInField: ViewModifier {
    let look: SignInLook

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        content
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .background(look.field, in: shape)
            .overlay { shape.strokeBorder(look.rim, lineWidth: 1) }
    }
}

/// The two envelope states: the sign-up confirmation and the reset link.
struct SignInInbox: View {
    let look: SignInLook
    let title: String
    let lead: String
    let email: String
    let trail: String
    let link: String?
    let onLink: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Circle().fill(look.field)
                Image(systemName: "envelope").font(.system(size: 22, weight: .medium)).foregroundStyle(look.ink)
            }
            .frame(width: 56, height: 56)
            .accessibilityHidden(true)
            .padding(.bottom, 16)
            Text(title).font(FATypography.display(30, relativeTo: .title)).foregroundStyle(look.ink).accessibilityAddTraits(.isHeader)
            (Text(verbatim: lead + " ") + Text(verbatim: email).font(FATypography.sans(17, .bold, relativeTo: .body)).foregroundStyle(look.ink) + Text(verbatim: ". " + trail))
                .font(FATypography.sans(17, relativeTo: .body))
                .foregroundStyle(look.muted)
                .lineSpacing(4)
                .padding(.top, 10)
            if let link {
                Button(action: onLink) {
                    Text(link).font(FATypography.sans(16, relativeTo: .callout)).foregroundStyle(look.ink).underline()
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.top, 12)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
    }
}

struct SignInPasswordChecklist: View {
    let look: SignInLook
    let check: OnboardingLogic.PasswordCheck

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            line(check.length, String(localized: "signup.pw.length", defaultValue: "At least 8 characters"))
            line(check.upper, String(localized: "signup.pw.upper", defaultValue: "One uppercase letter"))
            line(check.special, String(localized: "signup.pw.special", defaultValue: "One special character"))
        }
        .padding(.top, 8)
    }

    private func line(_ done: Bool, _ text: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle").font(.system(size: 13))
            Text(text).font(FATypography.sans(15, relativeTo: .callout))
        }
        .foregroundStyle(done ? look.ink : look.muted)
    }
}
