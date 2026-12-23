import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// Whether a finger on a slider means the slider or the page.
enum SliderTouchRule {
    /// Under this many points nothing is decided yet.
    static let slack: CGFloat = 5
    /// How far from an orb's middle a finger still takes the orb itself.
    static let grip: CGFloat = 44
    /// A tap this close to an orb means that orb, not the next step.
    static let onOrb: CGFloat = 20

    /// True = the slider, false = the page, nil = not known yet. A finger that took the orb may lean a lot; elsewhere it goes the way it leans.
    static func isAcross(dx: CGFloat, dy: CGFloat, onHandle: Bool) -> Bool? {
        guard max(abs(dx), abs(dy)) >= slack else { return nil }
        return abs(dx) * (onHandle ? 3 : 1.2) >= abs(dy)
    }

    /// The orb nearest to the finger.
    static func nearest(_ x: CGFloat, handles: [CGFloat]) -> Int {
        handles.indices.min { abs(handles[$0] - x) < abs(handles[$1] - x) } ?? 0
    }
}

/// The finger on a slider (owner, 2026-12-23: "much simpler to slide again"). SwiftUI's own drag lost the finger to the page's scroll and
/// to the swipe back once the card had changed; this one is asked first, every time, and the page only moves once it has said no.
struct SliderTouch: UIViewRepresentable {
    /// The middle of each orb, in the slider's own points.
    let handles: [CGFloat]
    /// How far the area that takes the finger goes past the slider on each side.
    var margin: CGFloat = 0
    /// The orb under the finger, nil once it lets go.
    let onHold: (Int?) -> Void
    /// The orb and where its middle goes.
    let onMove: (Int, CGFloat) -> Void

    func makeUIView(context: Context) -> SliderTouchView { SliderTouchView() }

    func updateUIView(_ view: SliderTouchView, context: Context) {
        view.finger.handles = handles.map { $0 + margin }
        view.finger.margin = margin
        view.finger.onHold = onHold
        view.finger.onMove = onMove
    }
}

final class SliderTouchView: UIView, UIGestureRecognizerDelegate {
    let finger = SliderFinger(target: nil, action: nil)

    init() {
        super.init(frame: .zero)
        backgroundColor = .clear
        accessibilityElementsHidden = true
        finger.delegate = self
        addGestureRecognizer(finger)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// UIKit asks the touched view about the gestures around it too: while the orb is held, neither the page nor the swipe back may start.
    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        gestureRecognizer === finger || !finger.isSliding
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
        gestureRecognizer === finger && other is UIPanGestureRecognizer
    }
}

final class SliderFinger: UIGestureRecognizer {
    var handles: [CGFloat] = []
    var margin: CGFloat = 0
    var onHold: (Int?) -> Void = { _ in }
    var onMove: (Int, CGFloat) -> Void = { _, _ in }

    private(set) var isSliding = false
    private var touch: UITouch?
    private var start: CGPoint = .zero
    private var handle = 0
    /// From the finger to the orb's middle, so an orb taken by its edge does not jump.
    private var offset: CGFloat = 0
    private var onHandle = false
    /// The finger only stopped a page that was still gliding: lifting it there is no answer.
    private var stopsPage = false

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard touch == nil, let first = touches.first else {
            for extra in touches { ignore(extra, for: event) }
            return
        }
        for extra in touches where extra !== first { ignore(extra, for: event) }
        touch = first
        start = first.location(in: view)
        handle = SliderTouchRule.nearest(start.x, handles: handles)
        let gap = handles.indices.contains(handle) ? handles[handle] - start.x : 0
        onHandle = abs(gap) <= SliderTouchRule.grip
        offset = onHandle ? gap : 0
        stopsPage = pageGlides
        if !stopsPage { onHold(handle) }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch, touches.contains(touch) else { return }
        let at = touch.location(in: view)
        if isSliding {
            state = .changed
            onMove(handle, at.x + offset - margin)
            return
        }
        guard let across = SliderTouchRule.isAcross(dx: at.x - start.x, dy: at.y - start.y, onHandle: onHandle) else { return }
        if across {
            isSliding = true
            state = .began
            onHold(handle)
            onMove(handle, at.x + offset - margin)
        } else {
            onHold(nil)
            state = .failed
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch, touches.contains(touch) else { return }
        onHold(nil)
        if isSliding {
            state = .ended
        } else if stopsPage {
            state = .failed
        } else {
            onMove(handle, (abs(offset) <= SliderTouchRule.onOrb && onHandle ? start.x + offset : start.x) - margin)
            state = .ended
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch, touches.contains(touch) else { return }
        onHold(nil)
        state = isSliding ? .cancelled : .failed
    }

    override func reset() {
        super.reset()
        touch = nil
        isSliding = false
        stopsPage = false
    }

    private var pageGlides: Bool {
        var above = view?.superview
        while let current = above {
            if let page = current as? UIScrollView, page.isDecelerating { return true }
            above = current.superview
        }
        return false
    }
}
