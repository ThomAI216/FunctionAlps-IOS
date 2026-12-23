import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// Where the page under the member's finger stands: at its top, at its end, or somewhere between. The bottom bar and the profile orb
/// follow it. It works for every page without a word from the page: the finger tells which scroll it moves, and that one is watched.
@MainActor
@Observable
final class PageScroll {
    private(set) var atEnd = false
    /// The tabs whose first page has left its top. Each tab keeps its place while another one shows.
    private(set) var scrolled: Set<AppRouter.Tab> = []

    @ObservationIgnored private weak var page: UIScrollView?
    @ObservationIgnored private var watch: NSKeyValueObservation?
    /// The tab whose first page is watched; nil on a pushed page.
    @ObservationIgnored private var root: AppRouter.Tab?

    /// Another page shows: what was watched no longer counts.
    func turned(to root: AppRouter.Tab?) {
        watch?.invalidate()
        watch = nil
        page = nil
        self.root = root
        if atEnd { atEnd = false }
    }

    func follow(_ page: UIScrollView) {
        guard page !== self.page else { return }
        watch?.invalidate()
        self.page = page
        watch = page.observe(\.contentOffset, options: [.initial, .new]) { [weak self] _, _ in
            Task { @MainActor [weak self] in self?.read() }
        }
    }

    private func read() {
        guard let page, page.window != nil else { return }
        let inset = page.adjustedContentInset
        let end = PageScrollRule.atEnd(offset: page.contentOffset.y, height: page.bounds.height, content: page.contentSize.height + inset.bottom, was: atEnd)
        if end != atEnd { atEnd = end }
        guard let root else { return }
        let left = page.contentOffset.y + inset.top > 24
        if left != scrolled.contains(root) { if left { scrolled.insert(root) } else { scrolled.remove(root) } }
    }
}

enum PageScrollRule {
    /// Reached 50 points before the end; it takes 110 points back up to leave it, so the bar never flickers.
    static func atEnd(offset: CGFloat, height: CGFloat, content: CGFloat, was: Bool) -> Bool {
        content - height - offset <= (was ? 110 : 50)
    }
}

/// Puts the watching finger on the window. It takes no touch from anyone.
struct PageScrollFinger: UIViewRepresentable {
    let scroll: PageScroll

    func makeUIView(context: Context) -> Host { Host(scroll: scroll) }
    func updateUIView(_ view: Host, context: Context) {}

    final class Host: UIView {
        private let finger: Finger

        init(scroll: PageScroll) {
            finger = Finger(scroll: scroll)
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        override func willMove(toWindow newWindow: UIWindow?) {
            super.willMove(toWindow: newWindow)
            finger.view?.removeGestureRecognizer(finger)
            newWindow?.addGestureRecognizer(finger)
        }
    }

    final class Finger: UIGestureRecognizer {
        private weak var scroll: PageScroll?

        init(scroll: PageScroll) {
            self.scroll = scroll
            super.init(target: nil, action: nil)
            cancelsTouchesInView = false
            delaysTouchesEnded = false
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            if let found = page(under: touches.first?.view) { scroll?.follow(found) }
            state = .failed
        }

        /// The outermost scroll as wide as the screen; a sheet over the page is not the page.
        private func page(under touched: UIView?) -> UIScrollView? {
            guard let window = view as? UIWindow, window.rootViewController?.presentedViewController == nil else { return nil }
            var found: UIScrollView?
            var current = touched
            while let view = current {
                if let candidate = view as? UIScrollView, candidate.bounds.height > window.bounds.height * 0.5,
                   candidate.contentSize.width <= candidate.bounds.width + 1 { found = candidate }
                current = view.superview
            }
            return found
        }
    }
}
