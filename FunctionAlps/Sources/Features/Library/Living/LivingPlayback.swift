import CoreGraphics
import Foundation

/// Where a living scene stands: the story's step and time, exploring, the camera and what moves. Pure (the web player's state).
struct LivingPlayback: Sendable, Equatable {
    enum Mode: Sendable, Equatable { case story, free }

    let scene: LivingScene
    private(set) var index = 0
    private(set) var t = 0.0
    private(set) var mode = Mode.story
    private(set) var playing = false
    /// The place flown to from a topic or a tap.
    private(set) var focus: LivingBox?
    private(set) var look: [LivingBox]?
    private(set) var lookFrom: [LivingBox]?
    /// 0 → 1 from `lookFrom` to `look`.
    private(set) var mixed = 1.0
    private(set) var camera: LivingCamera?
    private(set) var hold = LivingCamera(x: 0, y: 0, k: 1)
    private(set) var states: [LivingLifeState]
    private(set) var view = CGSize(width: 390, height: 390)
    /// Seconds this has run, for the pulse of the places to tap.
    private(set) var time = 0.0
    /// Reduce Motion: nothing flies or flows.
    var still = false
    private var ended = false

    init(scene: LivingScene) {
        self.scene = scene
        states = scene.life.map { life in
            var state = LivingLifeState()
            if case .stream(let l) = life { state.count = Double(l.n) }
            return state
        }
        look = scene.steps[0].look
    }

    var step: LivingScene.Step { scene.steps[index] }
    var isLast: Bool { index == scene.steps.count - 1 }
    /// The step shows the whole drawing (the first and the last).
    var isWhole: Bool { mode == .story && step.look == nil }
    var story: Bool { mode == .story }
    /// The time the picture is drawn at: still and not playing, the step as it ends.
    var shownTime: Double { still && !playing ? max(t, step.secs - 0.5) : t }
    var progress: Double { min(1, t / max(0.001, step.secs)) }

    // MARK: Story

    mutating func go(_ i: Int, play: Bool) {
        lookFrom = look
        index = max(0, min(scene.steps.count - 1, i))
        t = 0
        ended = false
        mode = .story
        focus = nil
        look = step.look
        mixed = 0
        playing = play
    }

    /// Play or pause; from exploring, back into the story at the same step.
    mutating func toggle() {
        guard mode == .story else { return go(index, play: true) }
        playing.toggle()
    }

    mutating func stop() { playing = false }

    // MARK: Exploring

    mutating func free() {
        guard mode != .free else { return }
        mode = .free
        playing = false
        focus = nil
        lookFrom = look
        look = nil
        mixed = 0
        hold = camera ?? target()
    }

    /// Exploring, the whole drawing in the view.
    mutating func whole() {
        free()
        focus = nil
        hold = wholeCamera
        lookFrom = look
        look = nil
        mixed = 0
    }

    /// Fly to a place and keep the colour on it.
    mutating func show(_ box: LivingBox, look places: [LivingBox]? = nil) {
        playing = false
        mode = .free
        focus = box
        lookFrom = look
        look = places ?? [box]
        mixed = 0
    }

    mutating func leave() {
        guard focus != nil else { return }
        focus = nil
        hold = camera ?? target()
        lookFrom = look
        look = nil
        mixed = 0
    }

    mutating func zoom(_ factor: Double, at point: CGPoint? = nil) {
        free()
        leave()
        let at = point ?? middle
        let dx = Double(at.x - middle.x), dy = Double(at.y - middle.y)
        let least = wholeCamera.k * 0.8
        let k = max(least, min(least * 14, hold.k * factor))
        let wx = hold.x + dx / hold.k, wy = hold.y + dy / hold.k
        hold = LivingCamera(x: wx - dx / k, y: wy - dy / k, k: k)
        bound()
    }

    mutating func pan(_ delta: CGSize) {
        free()
        leave()
        hold.x -= Double(delta.width) / hold.k
        hold.y -= Double(delta.height) / hold.k
        bound()
    }

    private mutating func bound() {
        hold.x = max(0, min(Double(scene.size.width), hold.x))
        hold.y = max(0, min(Double(scene.size.height), hold.y))
    }

    // MARK: Geometry

    var middle: CGPoint { CGPoint(x: view.width / 2, y: view.height / 2) }

    private var wholeCamera: LivingCamera {
        let eye = LivingEye(x: Double(scene.size.width) / 2, y: Double(scene.size.height) / 2, w: Double(scene.size.width))
        return LivingMotion.frame(eye, whole: true, view: view, scene: scene.size)
    }

    /// Where the camera is going.
    func target() -> LivingCamera {
        if let focus {
            let eye = LivingEye(x: focus.x, y: focus.y, w: max(focus.rx * 2.5, focus.ry * 2.9, 90))
            return LivingMotion.frame(eye, whole: false, view: view, scene: scene.size)
        }
        if mode == .free { return hold }
        return LivingMotion.storyCamera(step, t: shownTime, view: view, scene: scene.size)
    }

    var cameraNow: LivingCamera { camera ?? target() }

    func screen(_ p: CGPoint) -> CGPoint {
        let c = cameraNow
        let x: Double = Double(middle.x) + (Double(p.x) - c.x) * c.k
        let y: Double = Double(middle.y) + (Double(p.y) - c.y) * c.k
        return CGPoint(x: x, y: y)
    }

    func world(_ p: CGPoint) -> CGPoint {
        let c = cameraNow
        let x: Double = c.x + Double(p.x - middle.x) / c.k
        let y: Double = c.y + Double(p.y - middle.y) / c.k
        return CGPoint(x: x, y: y)
    }

    /// The smallest place to tap under a point of the view.
    func spot(at point: CGPoint) -> LivingScene.Spot? {
        let p = world(point), more = 14 / cameraNow.k
        return scene.spots.filter { $0.at.contains(p, more: more) }.min { $0.at.rx * $0.at.ry < $1.at.rx * $1.at.ry }
    }

    /// The place a topic is about: its step's close view, else its own place to tap.
    func place(of topic: String) -> (box: LivingBox, look: [LivingBox]?)? {
        if let s = scene.steps.first(where: { $0.topic == topic && $0.look != nil }) {
            return (LivingBox(x: s.eye[1].x, y: s.eye[1].y, rx: s.eye[1].w / 2.5, ry: 1), s.look)
        }
        if let spot = scene.spots.first(where: { $0.topic == topic }) { return (spot.at, spot.look) }
        return nil
    }

    func lit(_ p: CGPoint) -> Double { LivingMotion.lit(p, from: lookFrom, to: look, mixed: mixed) }

    // MARK: Time

    /// One frame. True once when a playing step has run out: the caller goes on.
    mutating func tick(dt: Double, view size: CGSize) -> Bool {
        if size.width > 0, size.height > 0 { view = size }
        time += dt
        if playing || t < step.secs * 0.35 { t += dt }
        let all = mode != .story || step.look == nil
        for i in states.indices {
            if still {
                LivingMotion.settle(&states[i], scene.life[i], step: step.id, all: all)
            } else {
                LivingMotion.advance(&states[i], scene.life[i], step: step.id, all: all, dt: dt)
            }
        }
        let to = target()
        if let camera, !still {
            self.camera = LivingMotion.follow(camera, to: to, dt: dt, rate: mode == .free && focus == nil ? 14 : 3.6)
        } else {
            camera = to
        }
        mixed = still ? 1 : min(1, mixed + dt / 0.8)
        guard story, playing, t >= step.secs, !ended else { return false }
        ended = true
        return true
    }
}
