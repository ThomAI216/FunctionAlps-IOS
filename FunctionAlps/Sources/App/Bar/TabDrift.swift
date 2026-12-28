import SwiftUI
import UIKit

/// From one main page to another (owner, 2026-12-28, approved moving mockup "Drift"): the page that goes fades where it stands, the next one
/// arrives from the side of its sign, on a ground that is already there. Half a second, and nothing waits for it: the new page takes touches
/// from the first moment, and another tap simply starts again from what is seen. Between two changes it does nothing.
@MainActor
@Observable
final class TabDrift {
    /// Grows with every change.
    private(set) var count = 0
    private(set) var to: AppRouter.Tab?
    /// 1: from the right, -1: from the left.
    private(set) var side: CGFloat = 1

    @ObservationIgnored fileprivate weak var curtain: TabCurtain.Host?

    static let away: CGFloat = 34

    func turn(from old: AppRouter.Tab, to new: AppRouter.Tab) {
        guard old != new else { return }
        curtain?.fall()
        side = Self.side(from: old, to: new)
        to = new
        count += 1
    }

    /// The side the next page comes from: where its sign stands, seen from the one before. The profile is at the far right.
    nonisolated static func side(from old: AppRouter.Tab, to new: AppRouter.Tab) -> CGFloat {
        let order: [AppRouter.Tab] = [.home, .trends, .food, .library, .profile]
        return (order.firstIndex(of: new) ?? 0) >= (order.firstIndex(of: old) ?? 0) ? 1 : -1
    }
}

/// The page that goes, as a picture over the new one, for a quarter of a second. It never takes a touch.
struct TabCurtain: UIViewRepresentable {
    let drift: TabDrift

    func makeUIView(context: Context) -> Host {
        let host = Host()
        host.isUserInteractionEnabled = false
        host.isAccessibilityElement = false
        host.accessibilityElementsHidden = true
        drift.curtain = host
        return host
    }

    func updateUIView(_ view: Host, context: Context) { drift.curtain = view }

    final class Host: UIView {
        private var picture: UIView?

        /// Takes what is on the screen now: the new page has not been drawn yet.
        func fall() {
            picture?.removeFromSuperview()
            picture = nil
            // Under a sheet or a cover the page is not what one sees.
            guard let window, window.rootViewController?.presentedViewController == nil, UIApplication.shared.applicationState == .active,
                  let shot = window.snapshotView(afterScreenUpdates: false) else { return }
            shot.frame = convert(window.bounds, from: window)
            shot.isUserInteractionEnabled = false
            addSubview(shot)
            picture = shot
            #if DEBUG
            if Showcase.screen == .tabChange, Showcase.nutritionPage == nil { shot.alpha = 0.45; return }   // half-way, for a picture
            #endif
            UIView.animate(withDuration: 0.3, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
                shot.alpha = 0
            } completion: { [weak self] _ in
                shot.removeFromSuperview()
                if self?.picture === shot { self?.picture = nil }
            }
        }
    }
}

/// What stands on a main page's ground: it comes in beside the ground, which stays.
struct TabDriftArrival: ViewModifier {
    /// nil: not a main page.
    let tab: AppRouter.Tab?
    @Environment(TabDrift.self) private var drift: TabDrift?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var seen = 0
    /// 0: still at the side; 1: in its place.
    @State private var come: Double = 1

    func body(content: Content) -> some View {
        content
            .opacity(come)
            .offset(x: reduceMotion ? 0 : TabDrift.away * (drift?.side ?? 1) * CGFloat(1 - come))
            .onAppear { arrive() }
            .onChange(of: drift?.count) { _, _ in arrive() }
    }

    private func arrive() {
        guard let drift, let tab, drift.to == tab, drift.count != seen else { return }
        seen = drift.count
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) { come = 0 }
        #if DEBUG
        if Showcase.screen == .tabChange, Showcase.nutritionPage == nil { come = 0.55; return }
        #endif
        // A moment later: both at once would be no movement at all. The picture of the old page covers it.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(30))
            withAnimation(.timingCurve(0.16, 1, 0.3, 1, duration: 0.5)) { come = 1 }
        }
    }
}

/// What moves around the main pages: the change from one to another, and the opening, which makes room as soon as something else than Home's
/// first page is asked for (a widget, a link, a notification, Orbi).
struct MainPagesMotion: ViewModifier {
    let router: AppRouter
    let drift: TabDrift
    @Environment(OpeningStage.self) private var opening: OpeningStage?

    func body(content: Content) -> some View {
        content
            .environment(drift)
            .onChange(of: router.tab) { old, new in if opening?.isUp != true { drift.turn(from: old, to: new) } }
            .onChange(of: router.place) { _, _ in opening?.giveWay() }
            .onChange(of: router.orbiShown) { _, shown in if shown { opening?.giveWay() } }
            #if DEBUG
            .task {
                guard Showcase.screen == .tabChange else { return }
                try? await Task.sleep(for: .seconds(6))
                router.tab = Showcase.nutritionPage == "library" ? .library : .trends
            }
            #endif
    }
}

extension LivingPage {
    /// The main page this ground belongs to.
    var tab: AppRouter.Tab? {
        switch self {
        case .home: .home
        case .trends: .trends
        case .food: .food
        case .library: .library
        }
    }
}
