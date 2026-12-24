import SwiftUI

/// The colours a model is drawn in: its bars, its carbons, its other atoms, and the letters on those.
struct NutrientInk {
    let bar: Color
    let ball: Color
    let head: Color
    let letter: Color

    /// How full the disc behind an element's symbol is.
    var core: Double = 1

    /// White on a colour; the letters take that colour.
    static func white(letter: Color) -> NutrientInk { NutrientInk(bar: .white, ball: .white, head: .white, letter: letter) }

    /// A family's own colour, on the light sheet.
    static func family(_ family: NutrientFamily) -> NutrientInk {
        let tint = family.tint
        return NutrientInk(bar: tint.deep, ball: tint.deep, head: tint.main, letter: .white)
    }

    /// One colour for all of it, where what it stands on is not known.
    static func plain(_ color: Color) -> NutrientInk { NutrientInk(bar: color, ball: color, head: color, letter: color, core: 0.16) }
}

extension NutrientInk {
    @MainActor static func white(on look: FuelGround.Look) -> NutrientInk { .white(letter: FuelGround(look).base[1].color) }
}

/// How a model is held for one picture: turned a little to one side, its atoms trembling, its electrons on their way.
struct NutrientPose {
    /// In radians, around the upright axis.
    var turn: Double = 0
    /// Seconds; the electrons and the trembling follow it.
    var time: Double = 0
    var trembles = false
    static let still = NutrientPose()
}

/// A nutrient as balls and bars: every atom but hydrogen a ball, every bond a bar, from the same atoms and bonds its formula is counted
/// from. A mineral is its element with its electron shells. Laid out once for a size, around its own centre, then only stroked.
struct NutrientModel {
    struct Word {
        let text: String
        let point: CGPoint
    }

    private(set) var bars = Path()
    private(set) var barWidth: CGFloat = 1
    private(set) var wedges = Path()
    private(set) var balls = Path()
    private(set) var heads = Path()
    /// The letters on the balls that are not carbon, where there is room for them, and the hydrogens and charges beside them.
    private(set) var letters: [Word] = []
    private(set) var letterSize: CGFloat = 0
    private(set) var signs: [Word] = []
    /// An element: one ring for each shell, its electrons, and the disc its symbol stands on.
    private(set) var rings = Path()
    private(set) var electrons: [Path] = []
    private(set) var core = Path()
    private(set) var symbol: (text: String, number: String, size: CGFloat)?

    /// `longest`: a bond is never drawn longer than this, so that ethanol is not as large as B12. `lean`: how it lies (`lean(_:in:)`).
    init(_ drawing: NutrientDrawing, in size: CGSize, longest: CGFloat = 60, lean: Double = 0, pose: NutrientPose = .still) {
        guard size.width > 2, size.height > 2 else { return }
        switch drawing {
        case .skeleton(let skeleton): lay(skeleton, in: size, longest: longest, lean: lean, pose: pose)
        case .element(let element): lay(element, side: min(size.width, size.height))
        case .mark(let mark):
            let side = min(size.width, size.height, 110)
            bars = MarkShape(mark: mark).path(in: CGRect(x: 0, y: 0, width: side, height: side)).offsetBy(dx: -side / 2, dy: -side / 2)
            barWidth = max(0.8, side * 0.045)
        }
    }

    // MARK: Molecules

    /// In the drawing's units, where a bond is 100 long.
    private static let ball: CGFloat = 14, head: CGFloat = 25, bar: CGFloat = 8

    /// Its width and height in units, balls included.
    static func extent(_ skeleton: NutrientSkeleton, lean: Double = 0) -> CGRect {
        let points = skeleton.atoms.map { spin($0.point, lean) }
        let xs = points.map(\.x), ys = points.map(\.y)
        guard let left = xs.min(), let right = xs.max(), let top = ys.min(), let bottom = ys.max() else { return .zero }
        return CGRect(x: left - head, y: top - head, width: right - left + head * 2, height: bottom - top + head * 2)
    }

    private static func spin(_ p: CGPoint, _ angle: Double) -> CGPoint {
        guard angle != 0 else { return p }
        let c = CGFloat(cos(angle)), s = CGFloat(sin(angle))
        return CGPoint(x: p.x * c - p.y * s, y: p.x * s + p.y * c)
    }

    private static func fit(_ box: CGRect, in size: CGSize) -> CGFloat { min(size.width / max(1, box.width), size.height / max(1, box.height)) }

    /// The lean that lets a molecule be largest in its frame, a long chain from corner to corner; none where that gains next to nothing.
    static func lean(_ drawing: NutrientDrawing, in size: CGSize) -> Double {
        guard case .skeleton(let skeleton) = drawing else { return 0 }
        var winner: Double = 0
        var most: CGFloat = fit(extent(skeleton), in: size) * 1.06
        for step in 1..<12 {
            let angle: Double = -Double(step) * .pi / 12
            let scale = fit(extent(skeleton, lean: angle), in: size)
            if scale > most * 1.02 { (winner, most) = (angle, scale) }
        }
        return winner
    }

    private mutating func lay(_ skeleton: NutrientSkeleton, in size: CGSize, longest: CGFloat, lean: Double, pose: NutrientPose) {
        let box = Self.extent(skeleton, lean: lean)
        // Room at the sides for the hydrogens, once they are written.
        let bare: CGFloat = min(Self.fit(box, in: size), longest / 100)
        let written: Bool = bare * Self.head >= 6.4
        let scale: CGFloat = written ? min(Self.fit(box.insetBy(dx: -44, dy: -42), in: size), longest / 100) : bare
        let half: CGFloat = max(1, box.width / 2)
        let across = CGFloat(cos(pose.turn)), away = CGFloat(sin(pose.turn))
        var points: [CGPoint] = [], near: [CGFloat] = []
        for (index, atom) in skeleton.atoms.enumerated() {
            let p = Self.spin(atom.point, lean)
            var x: CGFloat = p.x - box.midX, y: CGFloat = p.y - box.midY
            // What comes towards the reader is a little larger.
            let depth: CGFloat = 1 + away * (x / half) * 0.22
            x *= across * depth
            y *= depth
            if pose.trembles {
                let own: Double = Double(index) * 2.4
                x += CGFloat(sin(pose.time * 1.1 + own)) * 2.6
                y += CGFloat(cos(pose.time * 0.9 + own * 1.7)) * 2.6
            }
            points.append(CGPoint(x: x * scale, y: y * scale))
            near.append(depth)
        }
        barWidth = min(5, max(0.8, Self.bar * scale))
        for bond in skeleton.bonds { join(bond, points, scale: scale, solid: written) }
        dress(skeleton, points, near, scale: scale, written: written)
    }

    private mutating func join(_ bond: NutrientSkeleton.Bond, _ points: [CGPoint], scale: CGFloat, solid: Bool) {
        let a = points[bond.from], b = points[bond.to]
        let dx: CGFloat = b.x - a.x, dy: CGFloat = b.y - a.y
        let long: CGFloat = max(0.01, (dx * dx + dy * dy).squareRoot())
        let side = CGPoint(x: -dy / long, y: dx / long)
        func bar(_ off: CGFloat) {
            bars.move(to: CGPoint(x: a.x + side.x * off, y: a.y + side.y * off))
            bars.addLine(to: CGPoint(x: b.x + side.x * off, y: b.y + side.y * off))
        }
        switch bond.kind {
        case .single, .dative: bar(0)
        case .double, .doubleLeft, .doubleRight:
            bar(-9 * scale)
            bar(9 * scale)
        case .triple:
            bar(0)
            bar(-13 * scale)
            bar(13 * scale)
        case .wedge where solid:
            let base: CGFloat = 11 * scale
            wedges.move(to: a)
            wedges.addLine(to: CGPoint(x: b.x + side.x * base, y: b.y + side.y * base))
            wedges.addLine(to: CGPoint(x: b.x - side.x * base, y: b.y - side.y * base))
            wedges.closeSubpath()
        case .hash where solid:
            for step in 1...6 {
                let part: CGFloat = CGFloat(step) / 6.5, half: CGFloat = (2 + 9 * part) * scale
                let middle = CGPoint(x: a.x + dx * part, y: a.y + dy * part)
                bars.move(to: CGPoint(x: middle.x - side.x * half, y: middle.y - side.y * half))
                bars.addLine(to: CGPoint(x: middle.x + side.x * half, y: middle.y + side.y * half))
            }
        case .wedge, .hash: bar(0)
        }
    }

    private mutating func dress(_ skeleton: NutrientSkeleton, _ points: [CGPoint], _ near: [CGFloat], scale: CGFloat, written: Bool) {
        letterSize = Self.head * scale * 1.3
        for (index, atom) in skeleton.atoms.enumerated() where atom.element != "*" {
            let point = points[index]
            let radius: CGFloat = (atom.isCarbon ? max(1.05, Self.ball * scale) : max(1.75, Self.head * scale)) * near[index]
            let spot = CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)
            if atom.isCarbon {
                balls.addEllipse(in: spot)
            } else {
                heads.addEllipse(in: spot)
                if written {
                    letters.append(Word(text: atom.element, point: point))
                    if let sign = sign(atom, at: index, in: skeleton, points, radius: radius) { signs.append(sign) }
                }
            }
        }
    }

    /// "H", "H₂", "+": on the side its bonds leave free.
    private func sign(_ atom: NutrientSkeleton.Atom, at index: Int, in skeleton: NutrientSkeleton, _ points: [CGPoint], radius: CGFloat) -> Word? {
        let hydrogens = atom.hydrogens ?? 0
        let text = (hydrogens == 0 ? "" : hydrogens == 1 ? "H" : "H₂") + (atom.charge > 0 ? "⁺" : atom.charge < 0 ? "⁻" : "")
        guard !text.isEmpty else { return nil }
        let here = points[index]
        var free = CGPoint.zero
        for bond in skeleton.bonds where bond.from == index || bond.to == index {
            let other = points[bond.from == index ? bond.to : bond.from]
            free = CGPoint(x: free.x + here.x - other.x, y: free.y + here.y - other.y)
        }
        let width: CGFloat = letterSize * (hydrogens > 1 ? 0.62 : 0.4)
        let sideways: CGFloat = abs(free.x) * 1.2 >= abs(free.y) || abs(free.y) < 1 ? (free.x < 0 ? -1 : 1) : 0
        let point = sideways != 0
            ? CGPoint(x: here.x + sideways * (radius + 1 + width), y: here.y)
            : CGPoint(x: here.x, y: here.y + (free.y < 0 ? -1 : 1) * (radius + letterSize * 0.56))
        return Word(text: text, point: point)
    }

    // MARK: Elements

    private mutating func lay(_ element: NutrientElement, side: CGFloat) {
        let count = element.shells.count
        let dot: CGFloat = min(3.4, max(0.9, side * 0.017))
        let outer: CGFloat = side / 2 - dot - 0.5
        // On a small line of a list the symbol needs the room: only the outer shell stands around it.
        let small = side < 31
        let disc: CGFloat = side * (small ? 0.34 : 0.2)
        let inner: CGFloat = side * 0.25
        core.addEllipse(in: CGRect(x: -disc, y: -disc, width: disc * 2, height: disc * 2))
        for (index, number) in element.shells.enumerated() where !small || index == count - 1 {
            let part: CGFloat = count > 1 ? CGFloat(index) / CGFloat(count - 1) : 1
            let radius: CGFloat = inner + (outer - inner) * part
            rings.addEllipse(in: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2))
            // Too small to be told apart, the inner electrons are left to their rings.
            guard side >= 74 || index == count - 1 else { continue }
            var shell = Path()
            for electron in 0..<number {
                let angle: Double = Double(electron) / Double(number) * 2 * .pi + Double(index) * 0.7
                let x: CGFloat = CGFloat(cos(angle)) * radius, y: CGFloat = CGFloat(sin(angle)) * radius
                shell.addEllipse(in: CGRect(x: x - dot, y: y - dot, width: dot * 2, height: dot * 2))
            }
            electrons.append(shell)
        }
        barWidth = min(1.4, max(0.55, side * 0.008))
        symbol = (element.symbol, side >= 110 ? "\(element.number)" : "", side * (small ? 0.4 : 0.23))
    }

    // MARK: Drawing

    /// `drawn` 0 to 1: the bars first, then the balls and letters.
    func draw(_ ink: NutrientInk, time: Double = 0, drawn: Double = 1, in context: GraphicsContext) {
        guard drawn > 0 else { return }
        let late: Double = min(1, max(0, drawn * 2 - 1))
        let round = StrokeStyle(lineWidth: barWidth, lineCap: .round, lineJoin: .round)
        if symbol != nil {
            drawElement(ink, time: time, drawn: drawn, late: late, in: context)
            return
        }
        context.stroke(drawn < 1 ? bars.trimmedPath(from: 0, to: CGFloat(drawn)) : bars, with: .color(ink.bar), style: round)
        guard late > 0 else { return }
        var over = context
        over.opacity *= late
        over.fill(wedges, with: .color(ink.bar))
        over.fill(balls, with: .color(ink.ball))
        over.fill(heads, with: .color(ink.head))
        for word in letters {
            over.draw(Text(verbatim: word.text).font(.system(size: letterSize, weight: .semibold)).foregroundStyle(ink.letter), at: word.point, anchor: .center)
        }
        for word in signs {
            over.draw(Text(verbatim: word.text).font(.system(size: letterSize)).foregroundStyle(ink.bar), at: word.point, anchor: .center)
        }
    }

    private func drawElement(_ ink: NutrientInk, time: Double, drawn: Double, late: Double, in context: GraphicsContext) {
        guard let symbol else { return }
        let rings = drawn < 1 ? self.rings.trimmedPath(from: 0, to: CGFloat(drawn)) : self.rings
        context.stroke(rings, with: .color(ink.bar.opacity(0.5)), style: StrokeStyle(lineWidth: barWidth))
        guard late > 0 else { return }
        var over = context
        over.opacity *= late
        for (index, shell) in electrons.enumerated() {
            var turned = over
            // Each shell its own way round, the outer ones slower.
            let way: Double = index % 2 == 0 ? 1 : -1
            turned.rotate(by: .radians(way * time * 0.34 / Double(index + 1)))
            turned.fill(shell, with: .color(ink.ball))
        }
        over.fill(core, with: .color(ink.ball.opacity(ink.core)))
        over.draw(Text(verbatim: symbol.text).font(.custom("DMSerifDisplay-Regular", fixedSize: symbol.size)).foregroundStyle(ink.letter),
                  at: CGPoint(x: 0, y: symbol.number.isEmpty ? 0 : symbol.size * 0.1), anchor: .center)
        if !symbol.number.isEmpty {
            over.draw(Text(verbatim: symbol.number).font(.system(size: symbol.size * 0.36, weight: .semibold)).foregroundStyle(ink.letter),
                      at: CGPoint(x: 0, y: -symbol.size * 0.6), anchor: .center)
        }
    }
}
