import SwiftUI

/// The picture: the composed drawing through the scene's shader, the moving things over it; pinch, drag and tap.
struct LivingCanvas: View {
    let model: LivingModel
    let picture: LivingPicture
    let paused: Bool
    /// The drawing fades into the words above and below (upright, in the story).
    var fadesEdges = false
    /// The drawing fades into the words beside it (on its side).
    var fadesLeft = false

    @Environment(\.displayScale) private var displayScale
    @State private var dragged: (from: CGPoint, by: CGSize)?
    @State private var pinched: (from: CGPoint, by: Double)?

    var body: some View {
        GeometryReader { geo in
            // Read so that a change made while the clock rests is drawn.
            let _ = model.revision
            TimelineView(.animation(paused: paused)) { context in
                if let play = model.frame(context.date, size: geo.size) {
                    layers(play, size: geo.size)
                }
            }
        }
        .clipped()
        .contentShape(Rectangle())
        .gesture(SpatialTapGesture().onEnded { model.tap(at: $0.location) })
        .simultaneousGesture(drag)
        .simultaneousGesture(pinch)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "living.drawing.a11y", defaultValue: "Drawing: \(model.scene?.title.string ?? "")"))
        .accessibilityAddTraits(.isImage)
        .accessibilityActions {
            ForEach(Array((model.scene?.spots ?? []).enumerated()), id: \.offset) { _, spot in
                Button(spot.label?.string ?? model.topics.topics[spot.topic]?.words().title ?? spot.topic) {
                    model.openTopic(spot.topic, spot: spot)
                }
            }
        }
    }

    private func layers(_ play: LivingPlayback, size: CGSize) -> some View {
        let edges = (top: fadesEdges ? 0.0 : -99.0, bottom: fadesEdges ? Double(size.height) : 100_000.0, left: fadesLeft ? 0.0 : -99.0)
        let painter = LivingPainter(play: play, picture: picture, edges: edges, dots: model.trail.isEmpty)
        return ZStack {
            Rectangle()
                .fill(Color.white)
                .colorEffect(shader(play, size: size, edges: edges))
            Canvas { context, canvasSize in
                painter.paint(&context, size: canvasSize)
            }
        }
    }

    private func shader(_ play: LivingPlayback, size: CGSize, edges: (top: Double, bottom: Double, left: Double)) -> Shader {
        let camera = play.cameraNow
        var blobs: [Float] = []
        for (life, state) in zip(play.scene.life, play.states) {
            guard blobs.count < 12 * 7, case .squeeze(let l) = life, state.level > 0.02 else { continue }
            let amp = l.amp * LivingMotion.beat(l, clock: state.clock) * state.level
            blobs += [Float(l.at.x), Float(l.at.y), Float(l.rx), Float(l.ry), Float(amp), Float(l.lean ?? 0), Float(l.glow ?? 0)]
        }
        let blobCount = blobs.count / 7
        let from = Self.rects(play.lookFrom), to = Self.rects(play.look)
        return ShaderLibrary.livingScene(
            .float2(play.scene.size),
            .float2(camera.x, camera.y),
            .float2(size.width / 2, size.height / 2),
            .float(camera.k),
            .float(displayScale),
            .float(LivingMotion.soft(play.mixed)),
            .float3(edges.top, edges.bottom, edges.left),
            // An empty array has no buffer to bind: one unread value instead.
            .floatArray(blobs.isEmpty ? [0] : blobs),
            .float(Double(blobCount)),
            .floatArray(from.values),
            .float(Double(from.count)),
            .floatArray(to.values),
            .float(Double(to.count)),
            .image(Image(decorative: picture.base, scale: 1))
        )
    }

    private static func rects(_ boxes: [LivingBox]?) -> (values: [Float], count: Int) {
        let some = (boxes ?? []).prefix(8)
        let values = some.flatMap { [Float($0.x), Float($0.y), Float($0.rx), Float($0.ry)] }
        return (values.isEmpty ? [0] : values, some.count)
    }

    // MARK: Gestures

    private var drag: some Gesture {
        DragGesture(minimumDistance: 9)
            .onChanged { value in
                // A gesture the system cancelled leaves no end: a new start begins again from nothing.
                let before = dragged?.from == value.startLocation ? (dragged?.by ?? .zero) : .zero
                dragged = (value.startLocation, value.translation)
                guard pinched == nil else { return }
                model.pan(CGSize(width: value.translation.width - before.width, height: value.translation.height - before.height))
            }
            .onEnded { _ in dragged = nil }
    }

    private var pinch: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let before = pinched?.from == value.startLocation ? (pinched?.by ?? 1) : 1
                let now = Double(value.magnification)
                pinched = (value.startLocation, now)
                if before > 0 { model.zoom(now / before, at: value.startLocation) }
            }
            .onEnded { _ in pinched = nil }
    }
}
