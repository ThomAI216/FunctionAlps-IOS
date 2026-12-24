import SwiftUI

/// The kitchen's picture, drifting slowly behind white words and drawings; the moving green when the picture is missing.
struct KitchenGround: View {
    private static let picture = FAMedia.image("kitchen")
    /// Multiplied into the picture, so nothing of it gets brighter than this green: white words keep 5:1 anywhere on it.
    static let shade = Color(hex: 0x3A7A58)
    @State private var drift = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let picture = Self.picture { photo(picture) } else { FuelGround(.green) }
    }

    private func photo(_ picture: UIImage) -> some View {
        Self.shade
            .overlay {
                Image(uiImage: picture).resizable().scaledToFill()
                    .colorMultiply(Self.shade)
                    .scaleEffect(drift ? 1.22 : 1.1)
                    .offset(x: drift ? 12 : -12, y: drift ? -6 : 6)
            }
            .clipped()
            // The clipped picture still takes touches outside its frame.
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 18).repeatForever(autoreverses: true)) { drift = true }
            }
    }
}

/// An open fridge in fine white lines: its light breathes, the leaves sway. Decoration.
struct FridgeScene: View {
    @State private var visible = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let still = reduceMotion || !visible || scenePhase != .active
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: still)) { context in
            Canvas { ctx, size in
                FridgeDrawing.draw(&ctx, size: size, time: still ? 0 : context.date.timeIntervalSinceReferenceDate)
            }
        }
        .aspectRatio(FridgeDrawing.board.width / FridgeDrawing.board.height, contentMode: .fit)
        .modifier(OnScreenModifier(visible: $visible))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The drawing itself, on a board of 320 × 200.
private enum FridgeDrawing {
    static let board = CGSize(width: 320, height: 200)
    private static let lamp = CGPoint(x: 158, y: 24)
    private static let inside = CGRect(x: 103, y: 13, width: 110, height: 176)

    static func draw(_ ctx: inout GraphicsContext, size: CGSize, time: Double) {
        let scale: CGFloat = min(size.width / board.width, size.height / board.height)
        ctx.translateBy(x: (size.width - board.width * scale) / 2, y: (size.height - board.height * scale) / 2)
        ctx.scaleBy(x: scale, y: scale)
        let breath: Double = 0.5 + 0.5 * sin(time * 0.6)
        light(&ctx, breath: breath, time: time)
        ctx.stroke(cabinet, with: .color(Color.white.opacity(0.92)), style: stroke(1.4))
        ctx.stroke(food, with: .color(Color.white.opacity(0.88)), style: stroke(1.2))
        ctx.stroke(leaves(time), with: .color(Color.white.opacity(0.9)), style: stroke(1.2))
    }

    private static func stroke(_ width: CGFloat) -> StrokeStyle { StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round) }

    // MARK: Light

    private static func light(_ ctx: inout GraphicsContext, breath: Double, time: Double) {
        let warm = Color(hex: 0xFFF2CC)
        let strength: Double = 0.34 + 0.12 * breath
        let glow = Gradient(colors: [warm.opacity(strength), warm.opacity(strength * 0.35)])
        ctx.fill(Path(roundedRect: inside, cornerRadius: 8), with: .linearGradient(glow, startPoint: CGPoint(x: 158, y: 13), endPoint: CGPoint(x: 158, y: 189)))
        let spill = Gradient(colors: [warm.opacity(0.2 + 0.08 * breath), warm.opacity(0)])
        ctx.fill(Path(ellipseIn: CGRect(x: 58, y: 0, width: 200, height: 200)), with: .radialGradient(spill, center: CGPoint(x: 158, y: 100), startRadius: 20, endRadius: 100))
        // The rays start at the cabinet's open edge and stop on the floor.
        for index in 0..<18 {
            let angle: Double = (114 + Double(index) * 3.7) * .pi / 180
            let start: Double = Double(lamp.x - 94) / abs(cos(angle))
            let length: Double = (index.isMultiple(of: 2) ? 96 : 66) + 8 * sin(time * 0.5 + Double(index))
            let toFloor: Double = Double(196 - lamp.y) / sin(angle)
            guard toFloor > start else { continue }
            let from = point(angle, start), to = point(angle, start + length), end = point(angle, min(start + length, toFloor))
            var ray = Path()
            ray.move(to: from)
            ray.addLine(to: end)
            let fade = Gradient(colors: [warm.opacity(0.34 + 0.16 * breath), warm.opacity(0)])
            ctx.stroke(ray, with: .linearGradient(fade, startPoint: from, endPoint: to), style: stroke(0.9))
        }
    }

    private static func point(_ angle: Double, _ distance: Double) -> CGPoint {
        CGPoint(x: Double(lamp.x) + cos(angle) * distance, y: Double(lamp.y) + sin(angle) * distance)
    }

    // MARK: Lines

    private static func line(_ path: inout Path, _ x: CGFloat, _ y: CGFloat, _ toX: CGFloat, _ toY: CGFloat) {
        path.move(to: CGPoint(x: x, y: y))
        path.addLine(to: CGPoint(x: toX, y: toY))
    }

    private static func curve(_ path: inout Path, _ x: CGFloat, _ y: CGFloat, _ cx: CGFloat, _ cy: CGFloat, _ toX: CGFloat, _ toY: CGFloat) {
        path.move(to: CGPoint(x: x, y: y))
        path.addQuadCurve(to: CGPoint(x: toX, y: toY), control: CGPoint(x: cx, y: cy))
    }

    private static func box(_ path: inout Path, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) {
        path.addRoundedRect(in: CGRect(x: x, y: y, width: w, height: h), cornerSize: CGSize(width: r, height: r))
    }

    private static func oval(_ path: inout Path, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
        path.addEllipse(in: CGRect(x: x, y: y, width: w, height: h))
    }

    /// A jar: its body, its lid, the line of what is in it.
    private static func jar(_ path: inout Path, _ x: CGFloat, _ foot: CGFloat, _ w: CGFloat, _ h: CGFloat) {
        box(&path, x, foot - h, w, h, 4)
        box(&path, x + 2, foot - h - 5, w - 4, 5, 2)
        line(&path, x, foot - h * 0.6, x + w, foot - h * 0.6)
    }

    /// A bottle: its body and its neck.
    private static func bottle(_ path: inout Path, _ x: CGFloat, _ foot: CGFloat, _ w: CGFloat, _ h: CGFloat) {
        box(&path, x, foot - h, w, h, 4)
        line(&path, x + 3, foot - h, x + 3, foot - h - 8)
        line(&path, x + w - 3, foot - h, x + w - 3, foot - h - 8)
        line(&path, x + 2, foot - h - 8, x + w - 2, foot - h - 8)
    }

    private static let cabinet: Path = {
        var p = Path()
        box(&p, 96, 6, 124, 190, 13)
        box(&p, 103, 13, 110, 176, 8)
        for y: CGFloat in [58, 61, 101, 104, 143] { line(&p, 103, y, 213, y) }
        // The door, open toward us.
        curve(&p, 220, 12, 252, 12, 286, 26)
        line(&p, 286, 26, 286, 180)
        curve(&p, 286, 180, 252, 192, 220, 191)
        line(&p, 226, 52, 280, 60); line(&p, 226, 62, 280, 69)
        line(&p, 226, 104, 280, 107); line(&p, 226, 114, 280, 116)
        line(&p, 226, 156, 280, 151); line(&p, 226, 166, 280, 160)
        box(&p, 108, 152, 48, 33, 5)
        box(&p, 160, 152, 48, 33, 5)
        line(&p, 125, 158, 139, 158)
        line(&p, 177, 158, 191, 158)
        line(&p, 6, 196, 314, 196)
        return p
    }()

    private static let food: Path = {
        var p = Path()
        jar(&p, 112, 58, 20, 26)
        jar(&p, 138, 58, 17, 22)
        bottle(&p, 163, 58, 14, 30)
        oval(&p, 184, 40, 18, 18)
        curve(&p, 193, 40, 194, 35, 199, 34)
        // A bowl of fruit, a box of eggs.
        curve(&p, 110, 82, 111, 101, 126, 101)
        curve(&p, 148, 82, 147, 101, 132, 101)
        line(&p, 107, 82, 151, 82)
        oval(&p, 114, 68, 14, 14)
        oval(&p, 127, 67, 15, 15)
        box(&p, 158, 91, 46, 10, 3)
        for x: CGFloat in [161, 171, 181, 191] { oval(&p, x, 82, 9, 12) }
        // The door.
        bottle(&p, 233, 53, 11, 22)
        jar(&p, 252, 56, 12, 20)
        jar(&p, 234, 104, 14, 21)
        bottle(&p, 255, 106, 11, 19)
        box(&p, 236, 134, 12, 21, 3)
        box(&p, 254, 137, 12, 16, 3)
        // The herbs' pot.
        box(&p, 24, 164, 34, 32, 6)
        line(&p, 20, 164, 62, 164)
        return p
    }()

    // MARK: Leaves

    private struct Leaf { let x: CGFloat; let y: CGFloat; let tipX: CGFloat; let tipY: CGFloat; let width: CGFloat }

    private static let plants: [Leaf] = [
        Leaf(x: 41, y: 164, tipX: 12, tipY: 96, width: 9), Leaf(x: 41, y: 164, tipX: 28, tipY: 76, width: 9),
        Leaf(x: 41, y: 164, tipX: 46, tipY: 66, width: 10), Leaf(x: 41, y: 164, tipX: 66, tipY: 84, width: 9),
        Leaf(x: 41, y: 164, tipX: 76, tipY: 108, width: 8),
        Leaf(x: 118, y: 143, tipX: 108, tipY: 112, width: 6), Leaf(x: 124, y: 143, tipX: 122, tipY: 109, width: 7),
        Leaf(x: 130, y: 143, tipX: 138, tipY: 112, width: 6), Leaf(x: 172, y: 143, tipX: 158, tipY: 124, width: 6),
        Leaf(x: 182, y: 143, tipX: 182, tipY: 112, width: 8), Leaf(x: 192, y: 143, tipX: 206, tipY: 122, width: 6),
    ]

    private static func leaves(_ time: Double) -> Path {
        var path = Path()
        for (index, leaf) in plants.enumerated() {
            let length: CGFloat = leaf.y - leaf.tipY
            let sway: CGFloat = CGFloat(sin(time * 0.8 + Double(index) * 0.9)) * length * 0.03
            add(leaf, tip: CGPoint(x: leaf.tipX + sway, y: leaf.tipY), to: &path)
        }
        return path
    }

    /// A stem, and the leaf that opens on its upper half.
    private static func add(_ leaf: Leaf, tip: CGPoint, to path: inout Path) {
        let dx: CGFloat = tip.x - leaf.x, dy: CGFloat = tip.y - leaf.y
        let length: CGFloat = max(1, (dx * dx + dy * dy).squareRoot())
        let sideX: CGFloat = -dy / length * leaf.width, sideY: CGFloat = dx / length * leaf.width
        let start = CGPoint(x: leaf.x + dx * 0.42, y: leaf.y + dy * 0.42)
        let middle = CGPoint(x: leaf.x + dx * 0.68, y: leaf.y + dy * 0.68)
        line(&path, leaf.x, leaf.y, tip.x, tip.y)
        curve(&path, start.x, start.y, middle.x + sideX, middle.y + sideY, tip.x, tip.y)
        curve(&path, start.x, start.y, middle.x - sideX, middle.y - sideY, tip.x, tip.y)
    }
}
