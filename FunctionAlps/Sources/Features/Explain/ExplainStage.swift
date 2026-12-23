import SwiftUI

/// Paints one frame of a film, white on whatever colour stands behind it. Data in, no clock of its own.
struct ExplainStage: View {
    let film: ExplainFilm
    let beat: Int
    let time: Double
    var fade: Double = 1
    /// A wide card shows the full width and only the middle of the drawing.
    var wide = false

    var body: some View {
        Canvas(rendersAsynchronously: false) { context, size in
            let side: CGFloat = CGFloat(ExplainPen.side)
            let scale: CGFloat = wide ? size.width / side : min(size.width, size.height) / side
            let middle: CGFloat = wide ? CGFloat(film.posterMiddle) : side / 2
            let marks = ExplainFrame.marks(film, beat: beat, time: time, fade: fade)
            // In a layer, so what is wiped shows the moving colour behind.
            context.drawLayer { layer in
                layer.translateBy(x: size.width / 2, y: size.height / 2)
                layer.scaleBy(x: scale, y: scale)
                layer.translateBy(x: -side / 2, y: -middle)
                Self.paint(marks, in: &layer)
            }
        }
        // Letters inside a drawing grow with the drawing, not with the text size.
        .dynamicTypeSize(.large)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Neighbours with the same ink and strength go down as one path.
    private static func paint(_ marks: [ExplainMark], in context: inout GraphicsContext) {
        var path = Path()
        var last: ExplainMark?
        for mark in marks {
            if case .word(let text, let centre, let size, let serif) = mark.shape {
                if let last { put(path, like: last, in: &context) }
                path = Path()
                last = nil
                let font: Font = serif ? .custom(FATypography.displayFace, fixedSize: size) : .custom(FATypography.sansMediumFace, fixedSize: size)
                context.draw(Text(verbatim: text).font(font).foregroundColor(.white.opacity(mark.alpha)), at: centre)
                continue
            }
            if let before = last, before.alpha != mark.alpha || before.ink != mark.ink || before.paint != mark.paint {
                put(path, like: before, in: &context)
                path = Path()
            }
            add(mark.shape, to: &path)
            last = mark
        }
        if let last { put(path, like: last, in: &context) }
    }

    private static func add(_ shape: ExplainMark.Shape, to path: inout Path) {
        switch shape {
        case .line(let points, let closed):
            path.addLines(points)
            if closed { path.closeSubpath() }
        case .circle(let centre, let radius):
            path.addEllipse(in: CGRect(x: Double(centre.x) - radius, y: Double(centre.y) - radius, width: radius * 2, height: radius * 2))
        case .word: break
        }
    }

    private static func put(_ path: Path, like mark: ExplainMark, in context: inout GraphicsContext) {
        let ink: Color = mark.ink.color.opacity(mark.alpha)
        switch mark.paint {
        case .fill: context.fill(path, with: .color(ink))
        case .stroke(let width): context.stroke(path, with: .color(ink), style: style(width))
        case .hole:
            context.blendMode = .destinationOut
            context.fill(path, with: .color(.black))
            context.blendMode = .normal
        case .cut(let width):
            context.blendMode = .destinationOut
            context.stroke(path, with: .color(.black), style: style(width))
            context.blendMode = .normal
        }
    }

    private static func style(_ width: Double) -> StrokeStyle { StrokeStyle(lineWidth: CGFloat(width), lineCap: .round, lineJoin: .round) }
}

private extension ExplainInk {
    var color: Color {
        switch self {
        case .white: .white
        case .protein: FuelTint.protein.onColour
        case .carbs: FuelTint.carbs.onColour
        case .fat: FuelTint.fat.onColour
        case .fibre: FuelTint.fibre.onColour
        case .meal: Color(hex: 0xFFA04A)
        case .digestion: Color(hex: 0xCDE36A)
        }
    }
}
