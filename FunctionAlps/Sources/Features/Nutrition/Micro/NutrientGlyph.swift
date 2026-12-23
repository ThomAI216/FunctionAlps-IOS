import SwiftUI

// The one drawing every nutrient has, in the same thin white hand as the molecule pages: its structure, its element, or an
// honest mark when the number is not one molecule. It fits whatever frame it is given and is decoration: the line beside it
// says the name and the amount out loud.

struct NutrientGlyph: View {
    let nutrientKey: String
    var color: Color = .white
    var lineScale: CGFloat = 1
    /// 0…1, so the bonds can draw themselves in.
    var drawn: CGFloat = 1

    var body: some View {
        Group {
            switch NutrientStructures.drawing(for: nutrientKey) {
            case .molecule(let name):
                MoleculeView(nutrientKey: name, color: color, lineScale: lineScale, drawn: drawn)
            case .skeleton(let skeleton):
                NutrientSkeletonView(skeleton: skeleton, color: color, lineScale: lineScale, drawn: drawn)
            case .element(let symbol, let number):
                NutrientElementMark(symbol: symbol, number: number, color: color)
            case .mark(let mark):
                NutrientMarkView(mark: mark, color: color, drawn: drawn)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The same drawing, drawing itself in once when it appears.
struct NutrientGlyphDrawn: View {
    let nutrientKey: String
    var color: Color = .white
    var lineScale: CGFloat = 1
    var delay: Double = 0.1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn: CGFloat = 0

    var body: some View {
        NutrientGlyph(nutrientKey: nutrientKey, color: color, lineScale: lineScale, drawn: reduceMotion ? 1 : drawn)
            .task {
                guard drawn == 0 else { return }
                try? await Task.sleep(for: .milliseconds(Int(delay * 1000)))
                withAnimation(.easeInOut(duration: 1.1)) { drawn = 1 }
            }
    }
}

/// A skeletal structure: bonds, wedge bonds, and the atom letters placed on them.
struct NutrientSkeletonView: View {
    let skeleton: NutrientSkeleton
    var color: Color = .white
    var lineScale: CGFloat = 1
    var drawn: CGFloat = 1

    var body: some View {
        GeometryReader { geo in
            let scale = MoleculeView.scale(skeleton.box, in: geo.size)
            ZStack {
                MoleculeShape(d: skeleton.bonds, bounds: skeleton.box)
                    .trim(from: 0, to: drawn)
                    .stroke(color, style: StrokeStyle(lineWidth: width(scale), lineCap: .round, lineJoin: .round))
                if !skeleton.wedges.isEmpty {
                    MoleculeShape(d: skeleton.wedges, bounds: skeleton.box)
                        .fill(color)
                        .opacity(Double(max(0, drawn * 2 - 1)))
                }
                letters(scale: scale, size: geo.size)
            }
        }
    }

    private func width(_ scale: CGFloat) -> CGFloat {
        max(0.7, skeleton.lineWidth * scale * lineScale)
    }

    /// The letters are set in the drawing's own units; below a few points they would only smudge the bonds, so they go.
    @ViewBuilder private func letters(scale: CGFloat, size: CGSize) -> some View {
        let letterPoints = skeleton.letterSize * scale
        if letterPoints >= 5.5 {
            let dx = size.width / 2 - skeleton.box.midX * scale
            let dy = size.height / 2 - skeleton.box.midY * scale
            ForEach(Array(skeleton.letters.enumerated()), id: \.offset) { _, letter in
                Text(letter.text)
                    .font(.system(size: letterPoints, weight: .regular))
                    .foregroundStyle(color)
                    .opacity(Double(max(0, drawn * 2 - 1)))
                    .position(x: letter.point.x * scale + dx, y: letter.point.y * scale + dy)
            }
        }
    }
}

/// A mineral is an element, not a molecule: its symbol in a thin rounded square, with its atomic number when there is room.
struct NutrientElementMark: View {
    let symbol: String
    let number: Int
    var color: Color = .white

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let shape = RoundedRectangle(cornerRadius: side * 0.26, style: .continuous)
            ZStack {
                shape.stroke(color.opacity(0.65), lineWidth: max(0.8, side * 0.045))
                Text(symbol)
                    .font(.custom("DMSerifDisplay-Regular", fixedSize: side * 0.46))
                    .foregroundStyle(color)
                if side >= 34 {
                    Text(verbatim: "\(number)")
                        .font(.system(size: side * 0.17, weight: .semibold))
                        .foregroundStyle(color.opacity(0.7))
                        .frame(width: side * 0.84, height: side * 0.84, alignment: .topTrailing)
                }
            }
            .frame(width: side, height: side)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
    }
}

/// What we draw when the number is not one molecule. Each mark says what the thing is, and none of them pretends to be a
/// structure: a family of molecules is three chains, a ratio is one amount against another, energy is what food gives off,
/// and a molecule we have not drawn yet is left plainly unfinished.
struct NutrientMarkView: View {
    let mark: NutrientMark
    var color: Color = .white
    var drawn: CGFloat = 1

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let line = max(0.8, side * 0.055)
            ZStack {
                MarkShape(mark: mark)
                    .trim(from: 0, to: drawn)
                    .stroke(color, style: StrokeStyle(lineWidth: line, lineCap: .round, lineJoin: .round))
            }
            .frame(width: side, height: side)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
    }
}

struct MarkShape: Shape {
    let mark: NutrientMark

    func path(in rect: CGRect) -> Path {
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
                    path.addLine(to: CGPoint(x: x, y: y + (k % 2 == 0 ? h * 0.07 : -h * 0.07)))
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
                let radians = angle * .pi / 180
                let from = CGPoint(x: w * 0.5 + cos(radians) * w * 0.34, y: h * 0.5 + sin(radians) * h * 0.34)
                let to = CGPoint(x: w * 0.5 + cos(radians) * w * 0.46, y: h * 0.5 + sin(radians) * h * 0.46)
                path.move(to: from)
                path.addLine(to: to)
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
