import SwiftUI
import UIKit

/// What stands at the head of one food's row on a meal page (owner's sheet, direction E, 2026-12-23):
/// the food **cut out of his own photo along its own edge**, lying on the cream page with a soft
/// shadow. When that cannot be had the view falls back by itself, and never moves: every level fills
/// the same square, so a row keeps its height and its indent while the phone works.
///
///   cut-out      the lifted food, its own edge, a light shadow under it
///   round crop   the box, round, with a hairline rim — the photo is right, the edge is not
///   drawn mark   a small drawing in the app's hand, for a food the photo never showed
///
/// A meal with NO photo does not come here at all: its rows take `FoodGroupBar` and larger words.
struct FoodMarkView: View {
    let name: String
    let box: FoodBox?
    /// `nb_food_items.category` when the food resolved to a reference row; only tints the mark.
    var category: String?
    /// The meal's photo, already loaded by the page. Nil means the cut-out cannot be attempted.
    let photo: UIImage?
    /// Stable per food within a meal (meal id + the food's place), so a cut is made once.
    let cacheKey: String
    /// The row already says the food's name, so the mark is decoration by default and VoiceOver skips it.
    var decorative: Bool = true

    @ScaledMetric(relativeTo: .body) private var side: CGFloat = FoodCutout.side
    @State private var cut: FoodCut?

    var body: some View {
        frame
            .task(id: cacheKey) { await load() }
    }

    @ViewBuilder
    private var frame: some View {
        let square = mark.frame(width: side, height: side).allowsHitTesting(false)
        if decorative {
            square.accessibilityHidden(true)
        } else {
            square.accessibilityLabel(name)
        }
    }

    @ViewBuilder
    private var mark: some View {
        if let cut, cut.level == .cutout {
            Image(uiImage: cut.image)
                .resizable()
                .scaledToFit()
                .padding(1)
                .shadow(color: Color(hex: 0x1A1A16, opacity: 0.26), radius: 2.6, x: 0, y: 2)
        } else if let cut {
            roundCrop(cut.image)
        } else {
            FoodDrawnMark(kind: FoodMarkKind.forName(name), tint: tint)
        }
    }

    private var tint: Color { FoodGroupTint.color(name: name, category: category) }

    private func roundCrop(_ image: UIImage) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFill()
            .frame(width: side, height: side)
            .clipShape(Circle())
            .overlay { Circle().strokeBorder(Color(hex: 0x1A1A16, opacity: 0.12), lineWidth: 1) }
            .shadow(color: Color(hex: 0x1A1A16, opacity: 0.14), radius: 2, x: 0, y: 1.5)
    }

    /// The round crop first — it costs one crop and holds the place in the right shape — then the lift,
    /// which may replace it with the cut-out. Both are the same square, so nothing moves either way.
    private func load() async {
        guard let photo, let box else { cut = nil; return }
        cut = await FoodCutoutStore.shared.preview(key: cacheKey, box: box, photo: photo)
        guard !Task.isCancelled else { return }
        let made = await FoodCutoutStore.shared.cut(key: cacheKey, box: box) { photo }
        guard !Task.isCancelled, let made else { return }
        withAnimation(.easeOut(duration: 0.18)) { cut = made }
    }
}

/// The head of a row on a meal with no photo at all — one typed or spoken (direction D): a thin bar in
/// the food group's colour. The words beside it are a size larger, since there is no picture to carry
/// the row. Decorative: the row says the food's name.
struct FoodGroupBar: View {
    let name: String
    var category: String?

    var body: some View {
        RoundedRectangle(cornerRadius: 1.5, style: .continuous)
            .fill(FoodGroupTint.color(name: name, category: category))
            .frame(width: 3)
            .frame(maxHeight: .infinity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// The small drawing that stands for a food the picture never showed: salt, the spices, an oil, a
/// dressing, the sugar in a coffee. Three or four strokes in the app's thin hand, in the food group's
/// own colour — never a photograph or a cut-out of some other food.
struct FoodDrawnMark: View {
    let kind: FoodMarkKind
    let tint: Color

    var body: some View {
        Canvas { context, size in
            FoodMarkPainter(size: size, tint: tint).draw(kind, in: &context)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The drawings. A 24-unit square, centred in whatever frame it is given, so one set serves every size.
struct FoodMarkPainter {
    let scale: Double
    let originX: Double
    let originY: Double
    let tint: Color

    init(size: CGSize, tint: Color) {
        let unit = min(Double(size.width), Double(size.height)) / 24
        scale = unit
        originX = (Double(size.width) - unit * 24) / 2
        originY = (Double(size.height) - unit * 24) / 2
        self.tint = tint
    }

    private func point(_ x: Double, _ y: Double) -> CGPoint {
        CGPoint(x: originX + x * scale, y: originY + y * scale)
    }

    private func dot(_ x: Double, _ y: Double, _ radius: Double) -> CGRect {
        CGRect(x: originX + (x - radius) * scale, y: originY + (y - radius) * scale,
               width: radius * 2 * scale, height: radius * 2 * scale)
    }

    private var pen: StrokeStyle { StrokeStyle(lineWidth: 1.45 * scale, lineCap: .round, lineJoin: .round) }
    private var ink: GraphicsContext.Shading { .color(tint.opacity(0.85)) }
    private var soft: GraphicsContext.Shading { .color(tint.opacity(0.5)) }

    func draw(_ kind: FoodMarkKind, in context: inout GraphicsContext) {
        guard scale > 0 else { return }
        switch kind {
        case .salt: salt(&context)
        case .spice: spice(&context)
        case .herb: herb(&context)
        case .oil: oil(&context)
        case .dressing: dressing(&context)
        case .sugar: sugar(&context)
        case .other: other(&context)
        }
    }

    /// A pinch: four grains, falling.
    private func salt(_ context: inout GraphicsContext) {
        let grains: [(Double, Double, Double)] = [(9, 7.5, 1.5), (15, 10, 1.2), (8.5, 14.5, 1.1), (14, 17, 1.6)]
        for (x, y, r) in grains {
            context.fill(Path(ellipseIn: dot(x, y, r)), with: r > 1.3 ? ink : soft)
        }
    }

    /// Ground spice: three short strokes at different angles, and one speck.
    private func spice(_ context: inout GraphicsContext) {
        var path = Path()
        path.move(to: point(7, 9)); path.addLine(to: point(11.5, 7))
        path.move(to: point(12.5, 12)); path.addLine(to: point(17, 13.5))
        path.move(to: point(8, 16)); path.addLine(to: point(12, 17.5))
        context.stroke(path, with: ink, style: pen)
        context.fill(Path(ellipseIn: dot(16, 8, 1.2)), with: soft)
    }

    /// A sprig: a stem and three leaves.
    private func herb(_ context: inout GraphicsContext) {
        var stem = Path()
        stem.move(to: point(12, 19)); stem.addQuadCurve(to: point(13, 6), control: point(10.5, 12))
        context.stroke(stem, with: ink, style: pen)
        var leaves = Path()
        leaves.move(to: point(11.5, 14)); leaves.addQuadCurve(to: point(6, 11), control: point(7.5, 15))
        leaves.move(to: point(12.2, 11)); leaves.addQuadCurve(to: point(18, 8.5), control: point(16.5, 12.5))
        leaves.move(to: point(12.8, 8)); leaves.addQuadCurve(to: point(8.5, 5.5), control: point(9, 9))
        context.stroke(leaves, with: soft, style: pen)
    }

    /// A drop, and the film it leaves.
    private func oil(_ context: inout GraphicsContext) {
        var drop = Path()
        drop.move(to: point(12, 5))
        drop.addQuadCurve(to: point(16.5, 12.5), control: point(16.5, 8.5))
        drop.addQuadCurve(to: point(7.5, 12.5), control: point(12, 17.5))
        drop.addQuadCurve(to: point(12, 5), control: point(7.5, 8.5))
        context.stroke(drop, with: ink, style: pen)
        var film = Path()
        film.move(to: point(6.5, 17.5)); film.addLine(to: point(17.5, 17.5))
        film.move(to: point(9, 20)); film.addLine(to: point(15, 20))
        context.stroke(film, with: soft, style: pen)
    }

    /// A spoon, tipped, with one drop leaving it.
    private func dressing(_ context: inout GraphicsContext) {
        context.stroke(Path(ellipseIn: CGRect(x: originX + 5.5 * scale, y: originY + 6 * scale, width: 9 * scale, height: 7 * scale)), with: ink, style: pen)
        var handle = Path()
        handle.move(to: point(14, 10)); handle.addQuadCurve(to: point(19.5, 5.5), control: point(18.5, 9))
        context.stroke(handle, with: ink, style: pen)
        var drip = Path()
        drip.move(to: point(10, 13.5)); drip.addLine(to: point(10, 16.5))
        context.stroke(drip, with: soft, style: pen)
        context.fill(Path(ellipseIn: dot(10, 19, 1.3)), with: soft)
    }

    /// A cube, and the sparkle a sugar gets.
    private func sugar(_ context: inout GraphicsContext) {
        let cube = CGRect(x: originX + 6.5 * scale, y: originY + 8.5 * scale, width: 9 * scale, height: 9 * scale)
        context.stroke(Path(roundedRect: cube, cornerRadius: 1.4 * scale), with: ink, style: pen)
        var depth = Path()
        depth.move(to: point(6.5, 8.5)); depth.addLine(to: point(9.5, 5.5)); depth.addLine(to: point(18.5, 5.5)); depth.addLine(to: point(15.5, 8.5))
        depth.move(to: point(15.5, 17.5)); depth.addLine(to: point(18.5, 14.5)); depth.addLine(to: point(18.5, 5.5))
        context.stroke(depth, with: soft, style: pen)
    }

    /// Something we cannot picture: a small open ring and two quiet strokes.
    private func other(_ context: inout GraphicsContext) {
        context.stroke(Path(ellipseIn: CGRect(x: originX + 6 * scale, y: originY + 6 * scale, width: 12 * scale, height: 12 * scale)), with: soft, style: pen)
        var strokes = Path()
        strokes.move(to: point(9.5, 13)); strokes.addLine(to: point(14.5, 13))
        strokes.move(to: point(10.5, 10)); strokes.addLine(to: point(13.5, 10))
        context.stroke(strokes, with: ink, style: pen)
    }
}
