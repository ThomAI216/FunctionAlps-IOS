import SwiftUI
import UIKit

/// Edge swipe to go back — the system interactive pop gesture. Most screens hide the system
/// navigation bar (each has its own `CenteredHeader`; the check-in and the Library's track, episode and
/// reader keep the standard bar), and UIKit disables the gesture whenever the bar is hidden. This re-enables it on the stack's `UINavigationController` with a delegate that
/// only lets it begin when there is somewhere to go back to (a swipe on a root screen would freeze
/// the stack). Installed on every root and every pushed destination, because the navigation
/// controller re-asserts its own delegate on some pushes.
struct SwipeBackEnabler: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Controller { Controller() }
    func updateUIViewController(_ controller: Controller, context: Context) { controller.install() }

    final class Controller: UIViewController {
        private let popDelegate = PopGestureDelegate()

        override func viewDidLoad() {
            super.viewDidLoad()
            view.isUserInteractionEnabled = false
            view.backgroundColor = .clear
        }

        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            install()
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            install()
        }

        func install() {
            guard let nav = navigationController ?? nearestNavigationController(), let gesture = nav.interactivePopGestureRecognizer else { return }
            popDelegate.navigationController = nav
            if gesture.delegate !== popDelegate { gesture.delegate = popDelegate }
            gesture.isEnabled = true
            EdgeSwipe.install(on: nav)
        }

        private func nearestNavigationController() -> UINavigationController? {
            var node: UIViewController? = parent
            while let current = node {
                if let nav = current as? UINavigationController { return nav }
                if let nav = current.navigationController { return nav }
                node = current.parent
            }
            return nil
        }
    }
}

@MainActor
final class PopGestureDelegate: NSObject, UIGestureRecognizerDelegate {
    weak var navigationController: UINavigationController?

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let nav = navigationController else { return false }
        return nav.viewControllers.count > 1 && nav.transitionCoordinator == nil
    }

    /// The edge comes first: a list, a chart or a wheel that also wants the finger waits until this one has said no.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
        other is UIPanGestureRecognizer && !(other is EdgeSwipe)
    }
}

/// A wider way back than the system's few points (owner, 2026-12-24: "a hitbox at the side, without spoiling what is there"): a finger that lands within `band`
/// of the left edge and goes right. On a pushed page it goes back; on a tab's first page it goes to the tab on the left. It says no at once to anything else,
/// so nothing under it feels it. The system's own gesture, at the very edge, keeps its place and follows the finger.
@MainActor
final class EdgeSwipe: UIPanGestureRecognizer, UIGestureRecognizerDelegate {
    nonisolated static let band: CGFloat = 32
    /// How far, or how fast, before it counts.
    nonisolated static let reach: CGFloat = 46
    nonisolated static let quick: CGFloat = 480
    /// What a swipe on a tab's first page does.
    static var atRoot: (() -> Void)?

    private weak var navigation: UINavigationController?
    private var started: CGFloat = .infinity

    static func install(on nav: UINavigationController) {
        guard !(nav.view.gestureRecognizers ?? []).contains(where: { $0 is EdgeSwipe }) else { return }
        nav.view.addGestureRecognizer(EdgeSwipe(nav))
    }

    private init(_ nav: UINavigationController) {
        navigation = nav
        super.init(target: nil, action: nil)
        maximumNumberOfTouches = 1
        delegate = self
        addTarget(self, action: #selector(moved))
    }

    /// Where the finger landed; the recogniser itself only knows where it was once it had moved.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        started = touch.location(in: view).x
        return started <= Self.band
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let nav = navigation, nav.transitionCoordinator == nil, nav.presentedViewController == nil else { return false }
        let speed = velocity(in: view)
        guard Self.goesBack(from: started, speed: speed) else { return false }
        return nav.viewControllers.count > 1 || (nav.tabBarController != nil && Self.atRoot != nil)
    }

    nonisolated static func goesBack(from x: CGFloat, speed: CGPoint) -> Bool { x <= band && speed.x > 0 && speed.x > abs(speed.y) * 1.4 }
    nonisolated static func counts(moved: CGFloat, speed: CGFloat) -> Bool { moved >= reach || (moved > 12 && speed >= quick) }

    /// The system's own edge gesture goes first; everything else that pans waits for this one.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRequireFailureOf other: UIGestureRecognizer) -> Bool {
        other === navigation?.interactivePopGestureRecognizer
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
        other is UIPanGestureRecognizer && other !== navigation?.interactivePopGestureRecognizer
    }

    @objc private func moved() {
        guard state == .ended, let nav = navigation, Self.counts(moved: translation(in: view).x, speed: velocity(in: view).x) else { return }
        if nav.viewControllers.count > 1 { nav.popViewController(animated: true) } else { Self.atRoot?() }
    }
}

extension View {
    /// Re-enables the edge swipe-back on this screen (see `SwipeBackEnabler`). Zero-size, no touches.
    func faSwipeBack() -> some View {
        background(SwipeBackEnabler().frame(width: 0, height: 0).allowsHitTesting(false))
    }
}
