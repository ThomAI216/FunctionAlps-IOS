import SwiftUI

/// The one drawing every nutrient has, in one colour: its structure, its element, or an honest mark when the number is no substance. It
/// fits whatever frame it is given and is decoration: the line beside it says the name and the amount out loud.
struct NutrientGlyph: View {
    let nutrientKey: String
    var color: Color = .white

    var body: some View { NutrientModelView(nutrientKey: nutrientKey, ink: .plain(color)) }
}

/// A structure fitted and centred in a frame.
struct NutrientSkeletonFit {
    let lines: Path
    let wedges: Path
    let letters: Bool
    let letterSize: CGFloat
    let lineWidth: CGFloat
    private let scale: CGFloat
    private let shift: CGPoint

    init(_ skeleton: NutrientSkeleton, in rect: CGRect) {
        let scale = MoleculeView.scale(skeleton.box, in: rect.size)
        let shift = CGPoint(x: rect.midX - skeleton.box.midX * scale, y: rect.midY - skeleton.box.midY * scale)
        self.scale = scale
        self.shift = shift
        letterSize = NutrientSkeleton.letterSize * scale
        letters = letterSize >= 6
        lineWidth = min(2.2, max(0.8, NutrientSkeleton.lineWidth * scale))
        func at(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x * scale + shift.x, y: p.y * scale + shift.y) }
        var lines = Path(), wedges = Path()
        for line in skeleton.lines(letters: letters) {
            lines.move(to: at(line.from))
            lines.addLine(to: at(line.to))
        }
        for wedge in skeleton.wedges(letters: letters) {
            wedges.addLines(wedge.map(at))
            wedges.closeSubpath()
        }
        self.lines = lines
        self.wedges = wedges
    }

    func at(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x * scale + shift.x, y: point.y * scale + shift.y) }
}

/// What we draw when the number is no substance. Each mark says what the thing is, and none of them pretends to be a structure: a whole
/// macro is three chains, a ratio is one amount against another, energy is what food gives off, and a molecule we have not drawn yet is
/// left plainly unfinished.
struct MarkShape: Shape {
    let mark: NutrientMark

    nonisolated func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        var path = Path()
        switch mark {
        case .family:
            // Three chains of different lengths, one above the other: several molecules counted as one number.
            for (index, length) in [0.84, 0.62, 0.74].enumerated() {
                let y = h * (0.3 + 0.2 * Double(index))
                let start = w * (0.5 - length / 2)
                path.move(to: CGPoint(x: start, y: y))
                var x = start
                let step = w * length / 4
                for k in 0..<4 {
                    x += step
                    let rise: CGFloat = k % 2 == 0 ? h * 0.07 : h * -0.07
                    path.addLine(to: CGPoint(x: x, y: y + rise))
                }
            }
        case .ratio:
            // One amount against another.
            path.move(to: CGPoint(x: w * 0.72, y: h * 0.22))
            path.addLine(to: CGPoint(x: w * 0.28, y: h * 0.78))
            path.addEllipse(in: CGRect(x: w * 0.18, y: h * 0.2, width: w * 0.14, height: w * 0.14))
            path.addEllipse(in: CGRect(x: w * 0.68, y: h * 0.66, width: w * 0.14, height: w * 0.14))
        case .energy:
            // What the food gives off: a centre and its rays.
            path.addEllipse(in: CGRect(x: w * 0.38, y: h * 0.38, width: w * 0.24, height: h * 0.24))
            for angle in stride(from: 0.0, to: 360.0, by: 45.0) {
                let radians: Double = angle * .pi / 180
                let across: CGFloat = w * CGFloat(cos(radians)), up: CGFloat = h * CGFloat(sin(radians))
                path.move(to: CGPoint(x: rect.width / 2 + across * 0.34, y: rect.height / 2 + up * 0.34))
                path.addLine(to: CGPoint(x: rect.width / 2 + across * 0.46, y: rect.height / 2 + up * 0.46))
            }
        case .notDrawn:
            // We have not drawn this one yet, and we do not invent it: three dots, nothing more.
            for index in 0..<3 {
                let x = w * (0.28 + 0.22 * Double(index))
                path.addEllipse(in: CGRect(x: x - w * 0.05, y: h * 0.45, width: w * 0.1, height: w * 0.1))
            }
        }
        return path
    }
}
