import Foundation

/// The foods of the films as fine outlines, each about two units wide around (0, 0).
enum ExplainFood: String, CaseIterable, Sendable {
    case egg, fish, yoghurt, pod, wheat, apple, leaf, almond, walnut, olive, avocado, carrot, sausage, fries, soda, citrus, butter

    struct Sketch: Sendable {
        /// The edge: it hides what is behind the food.
        let outline: [CGPoint]
        let lines: [[CGPoint]]
        /// Where the food has room for what it contains, and how much.
        var room: CGPoint = .zero
    }

    private typealias M = ExplainMath
    private static func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }

    static let sketches: [ExplainFood: Sketch] = Dictionary(uniqueKeysWithValues: allCases.map { ($0, $0.draw()) })
    var sketch: Sketch { Self.sketches[self] ?? Sketch(outline: [], lines: []) }

    private func draw() -> Sketch {
        switch self {
        case .egg: Self.eggSketch
        case .fish: Self.fishSketch
        case .yoghurt: Self.yoghurtSketch
        case .pod: Self.podSketch
        case .wheat: Self.wheatSketch
        case .apple: Self.appleSketch
        case .leaf: Self.leafSketch
        case .almond: Self.almondSketch
        case .walnut: Self.walnutSketch
        case .olive: Self.oliveSketch
        case .avocado: Self.avocadoSketch
        case .carrot: Self.carrotSketch
        case .sausage: Self.sausageSketch
        case .fries: Self.friesSketch
        case .soda: Self.sodaSketch
        case .citrus: Self.citrusSketch
        case .butter: Self.butterSketch
        }
    }

    /// A boiled egg cut in half.
    private static var eggSketch: Sketch {
        let shell: [CGPoint] = (0...40).map { i in
            let a: Double = Double(i) / 40 * 2 * Double.pi
            return p(cos(a) * 0.7 * (1 + 0.16 * sin(a)), sin(a) * 0.94)
        }
        return Sketch(outline: shell, lines: [M.ellipse(0, 0.2, 0.4, 0.4), M.ellipse(0, 0.2, 0.3, 0.3, from: 3.5, to: 4.6, steps: 10)], room: p(0, 0.2))
    }

    private static var fishSketch: Sketch {
        let top = M.smooth([p(-1, 0.02), p(-0.72, -0.27), p(-0.2, -0.42), p(0.3, -0.28), p(0.66, -0.08)])
        let bottom = M.smooth([p(0.66, 0.1), p(0.3, 0.3), p(-0.2, 0.42), p(-0.72, 0.28), p(-1, 0.02)])
        let tail = [p(1.04, -0.36), p(0.9, 0), p(1.04, 0.38)]
        let fin = M.smooth([p(-0.32, -0.41), p(-0.06, -0.64), p(0.26, -0.52), p(0.2, -0.32)])
        let gill = M.smooth([p(-0.6, -0.3), p(-0.48, 0), p(-0.6, 0.31)])
        let low = M.smooth([p(-0.2, 0.42), p(-0.02, 0.58), p(0.14, 0.38)])
        return Sketch(outline: top + tail + bottom, lines: [fin, low, gill, M.ellipse(-0.78, -0.06, 0.035, 0.035, steps: 10)], room: p(0.02, 0))
    }

    private static var yoghurtSketch: Sketch {
        let rim = M.ellipse(0, -0.3, 0.92, 0.22)
        let bowl = M.smooth([p(-0.92, -0.3), p(-0.78, 0.2), p(-0.36, 0.62), p(0, 0.66), p(0.36, 0.62), p(0.78, 0.2), p(0.92, -0.3)])
        let back = M.ellipse(0, -0.3, 0.92, 0.22, from: 0, to: -Double.pi)
        let swirl = M.smooth([p(-0.62, -0.28), p(-0.1, -0.4), p(0.42, -0.34), p(0.3, -0.22), p(-0.12, -0.24), p(0.02, -0.31)])
        let foot = [p(-0.3, 0.64), p(-0.32, 0.74), p(0.32, 0.74), p(0.3, 0.64)]
        return Sketch(outline: bowl + back, lines: [rim, swirl, foot], room: p(0, 0.18))
    }

    /// A pod with its beans.
    private static var podSketch: Sketch {
        let upper = M.smooth([p(-1, -0.2), p(-0.62, 0.02), p(0, 0.12), p(0.62, 0.02), p(1, -0.24)])
        let lower = M.smooth([p(1, -0.24), p(0.72, 0.36), p(0, 0.62), p(-0.72, 0.38), p(-1, -0.2)])
        var lines: [[CGPoint]] = [M.smooth([p(1, -0.24), p(1.1, -0.34), p(1.08, -0.48)])]
        for i in 0..<5 {
            let x: Double = (Double(i) - 2) * 0.33
            let size: Double = 0.175 - abs(Double(i) - 2) * 0.018
            lines.append(M.ellipse(x, 0.35 - x * x * 0.42, size, size, steps: 20))
        }
        return Sketch(outline: upper + lower, lines: lines, room: p(0, 0.36))
    }

    private static var wheatSketch: Sketch {
        var lines: [[CGPoint]] = [M.smooth([p(-0.06, 1.05), p(0.02, 0.4), p(0, -0.6)])]
        var outline: [CGPoint] = []
        for i in 0..<5 {
            let y: Double = 0.42 - Double(i) * 0.25
            for side in [-1.0, 1.0] {
                lines.append(M.ellipse(side * 0.17, y, 0.09, 0.19, turn: side * 0.5, steps: 18))
                lines.append([p(side * 0.26, y - 0.16), p(side * 0.42, y - 0.5)])
            }
        }
        lines.append(M.ellipse(0, -0.8, 0.09, 0.2, steps: 18))
        lines.append([p(0, -1), p(0, -1.24)])
        outline = M.ellipse(0, -0.14, 0.3, 0.86)
        return Sketch(outline: outline, lines: lines, room: p(0, -0.1))
    }

    private static var appleSketch: Sketch {
        let skin = M.smooth([p(0, -0.52), p(0.36, -0.68), p(0.78, -0.44), p(0.84, 0.08), p(0.56, 0.66), p(0.2, 0.82), p(0, 0.74), p(-0.2, 0.82), p(-0.56, 0.66), p(-0.84, 0.08), p(-0.78, -0.44), p(-0.36, -0.68)], closed: true)
        let stem = M.smooth([p(0, -0.5), p(0.02, -0.76), p(0.12, -0.96)])
        let leaf = M.smooth([p(0.06, -0.78), p(0.3, -1.02), p(0.6, -0.98), p(0.4, -0.78), p(0.06, -0.78)])
        return Sketch(outline: skin, lines: [stem, leaf], room: p(0, 0.1))
    }

    private static var leafSketch: Sketch {
        let edge = M.smooth([p(-0.98, 0.1), p(-0.6, -0.36), p(0, -0.52), p(0.6, -0.34), p(1, 0)]) + M.smooth([p(1, 0), p(0.6, 0.4), p(0, 0.52), p(-0.6, 0.38), p(-0.98, 0.1)])
        var lines: [[CGPoint]] = [M.smooth([p(-1.24, 0.2), p(-0.6, 0.04), p(0.2, 0), p(1, 0)])]
        for i in 0..<5 {
            let x: Double = -0.66 + Double(i) * 0.3
            let reach: Double = 0.34 * sin((x + 1) / 2 * Double.pi)
            lines.append(M.smooth([p(x, 0.03), p(x + 0.12, -reach * 0.6), p(x + 0.28, -reach * 1.14)]))
            lines.append(M.smooth([p(x, 0.03), p(x + 0.12, reach * 0.66), p(x + 0.28, reach * 1.18)]))
        }
        return Sketch(outline: edge, lines: lines)
    }

    private static var almondSketch: Sketch {
        let shell = M.smooth([p(0, -0.92), p(0.34, -0.44), p(0.54, 0.14), p(0.4, 0.62), p(0, 0.82), p(-0.4, 0.62), p(-0.54, 0.14), p(-0.34, -0.44)], closed: true)
        let lines: [[CGPoint]] = [-0.24, 0, 0.24].map { x in M.smooth([p(x * 0.4, -0.6), p(x * 1.15, 0), p(x, 0.54)]) }
        return Sketch(outline: shell, lines: lines)
    }

    private static var walnutSketch: Sketch {
        let shell: [CGPoint] = (0...60).map { i in
            let a: Double = Double(i) / 60 * 2 * Double.pi
            let r: Double = 0.82 + 0.035 * sin(a * 9) + 0.03 * sin(a * 4 + 1)
            return p(cos(a) * r * 0.94, sin(a) * r)
        }
        var lines: [[CGPoint]] = [M.smooth([p(0, -0.8), p(0.04, -0.3), p(-0.04, 0.3), p(0, 0.8)])]
        for side in [-1.0, 1.0] {
            lines.append(M.smooth([p(side * 0.1, -0.56), p(side * 0.4, -0.6), p(side * 0.5, -0.36), p(side * 0.22, -0.3), p(side * 0.16, -0.12), p(side * 0.44, -0.1), p(side * 0.62, -0.2)]))
            lines.append(M.smooth([p(side * 0.12, 0.1), p(side * 0.36, 0.08), p(side * 0.6, 0.12), p(side * 0.5, 0.34), p(side * 0.24, 0.3), p(side * 0.16, 0.5), p(side * 0.36, 0.58)]))
        }
        return Sketch(outline: shell, lines: lines)
    }

    /// Two olives on their twig.
    private static var oliveSketch: Sketch {
        let first = M.ellipse(-0.3, 0.36, 0.3, 0.42, turn: 0.2)
        let lines: [[CGPoint]] = [
            M.ellipse(0.42, 0.28, 0.28, 0.4, turn: -0.25), M.ellipse(-0.27, 0.68, 0.05, 0.03, steps: 10),
            M.smooth([p(-0.9, -0.36), p(-0.3, -0.44), p(0.3, -0.5), p(0.96, -0.8)]),
            M.smooth([p(-0.3, -0.44), p(-0.28, -0.2), p(-0.22, -0.05)]), M.smooth([p(0.26, -0.5), p(0.34, -0.3), p(0.33, -0.11)]),
            M.smooth([p(-0.6, -0.4), p(-0.74, -0.74), p(-0.5, -1.04), p(-0.42, -0.72), p(-0.6, -0.4)]),
            M.smooth([p(0.06, -0.48), p(0, -0.84), p(0.26, -1.12), p(0.3, -0.78), p(0.06, -0.48)]),
        ]
        return Sketch(outline: first, lines: lines, room: p(-0.3, 0.36))
    }

    /// Half an avocado with its stone.
    private static var avocadoSketch: Sketch {
        func pear(_ s: Double) -> [CGPoint] {
            M.smooth([p(0, -0.98 * s), p(0.27 * s, -0.8 * s), p(0.4 * s, -0.3 * s), p(0.66 * s, 0.24 * s), p(0.5 * s, 0.78 * s), p(0, 0.96 * s), p(-0.5 * s, 0.78 * s), p(-0.66 * s, 0.24 * s), p(-0.4 * s, -0.3 * s), p(-0.27 * s, -0.8 * s)], closed: true)
        }
        return Sketch(outline: pear(1), lines: [pear(0.88), M.ellipse(0, 0.34, 0.29, 0.31), M.ellipse(0, 0.34, 0.2, 0.22, from: 3.4, to: 4.7, steps: 10)], room: p(0, -0.42))
    }

    private static var carrotSketch: Sketch {
        let root = M.smooth([p(-0.3, -0.42), p(0.02, -0.52), p(0.32, -0.42), p(0.3, 0), p(0.14, 0.6), p(0, 1.02), p(-0.14, 0.6), p(-0.3, 0)], closed: true)
        let lines: [[CGPoint]] = [
            M.smooth([p(0, -0.5), p(-0.06, -0.8), p(-0.3, -1.06)]), M.smooth([p(0, -0.5), p(0.02, -0.86), p(0.04, -1.16)]), M.smooth([p(0, -0.5), p(0.1, -0.8), p(0.36, -1.02)]),
            [p(-0.3, -0.14), p(-0.06, -0.11)], [p(0.27, 0.12), p(0.06, 0.15)], [p(-0.21, 0.36), p(-0.03, 0.38)], [p(0.13, 0.6), p(0.02, 0.61)],
        ]
        return Sketch(outline: root, lines: lines)
    }

    private static var sausageSketch: Sketch {
        let top = M.smooth([p(-0.92, -0.06), p(-0.5, -0.3), p(0, -0.36), p(0.5, -0.3), p(0.92, -0.06)])
        let end = M.smooth([p(0.92, -0.06), p(1, 0.14), p(0.84, 0.28)])
        let low = M.smooth([p(0.84, 0.28), p(0.44, 0.08), p(0, 0.04), p(-0.44, 0.08), p(-0.84, 0.28)])
        let start = M.smooth([p(-0.84, 0.28), p(-1, 0.14), p(-0.92, -0.06)])
        return Sketch(outline: top + end + low + start, lines: [[p(-0.42, -0.2), p(-0.3, 0)], [p(-0.06, -0.24), p(0.06, -0.04)], [p(0.32, -0.21), p(0.44, 0)], [p(1, 0.12), p(1.12, 0.14)], [p(-1, 0.12), p(-1.12, 0.14)]])
    }

    private static var friesSketch: Sketch {
        let box = [p(-0.6, -0.1), p(-0.44, 0.9), p(0.44, 0.9), p(0.6, -0.1)] + M.smooth([p(0.6, -0.1), p(0.3, 0.1), p(0, 0.16), p(-0.3, 0.1), p(-0.6, -0.1)])
        var lines: [[CGPoint]] = []
        for i in 0..<6 {
            let x: Double = -0.46 + Double(i) * 0.185
            let top: Double = -0.62 - 0.3 * M.chance(i, 3)
            let lean: Double = (M.chance(i, 5) - 0.5) * 0.16
            let foot: Double = 0.12 - x * x * 0.6
            lines.append([p(x - 0.07, foot), p(x - 0.07 + lean, top), p(x + 0.07 + lean, top), p(x + 0.07, foot)])
        }
        return Sketch(outline: box, lines: lines)
    }

    /// A sweet drink with its straw.
    private static var sodaSketch: Sketch {
        let glass = [p(-0.5, -0.62), p(-0.38, 0.92), p(0.38, 0.92), p(0.5, -0.62)]
        return Sketch(outline: glass, lines: [M.ellipse(0, -0.62, 0.5, 0.1), M.ellipse(0, -0.36, 0.47, 0.08, from: 0, to: Double.pi, steps: 16), [p(0.08, 0.5), p(0.26, -1.02), p(0.52, -1.12)]], room: p(0, 0.3))
    }

    private static var citrusSketch: Sketch {
        var lines: [[CGPoint]] = [M.ellipse(0, 0, 0.72, 0.72)]
        for i in 0..<8 {
            let a: Double = Double(i) * Double.pi / 4 + 0.2
            lines.append([p(cos(a) * 0.08, sin(a) * 0.08), p(cos(a) * 0.7, sin(a) * 0.7)])
        }
        return Sketch(outline: M.ellipse(0, 0, 0.86, 0.86), lines: lines)
    }

    /// A block of butter with one slice cut.
    private static var butterSketch: Sketch {
        let block = [p(-0.9, -0.1), p(-0.4, -0.42), p(0.92, -0.42), p(0.92, 0.14), p(0.42, 0.46), p(-0.9, 0.46)]
        return Sketch(outline: block, lines: [[p(-0.9, -0.1), p(0.42, -0.1), p(0.92, -0.42)], [p(0.42, -0.1), p(0.42, 0.46)], [p(-0.5, 0.46), p(-0.5, -0.1), p(0, -0.42)]])
    }
}

extension ExplainPen {
    /// A food at `x`, `y`, `size` being half its width; `drawn` lets the lines draw themselves.
    mutating func food(_ food: ExplainFood, _ x: Double, _ y: Double, _ size: Double, turn: Double = 0, drawn: Double = 1, alpha: Double = 0.95, width: Double = 1.6) {
        guard drawn > 0, alpha > 0 else { return }
        let sketch = food.sketch
        let edge = ExplainMath.place(sketch.outline, x, y, size, turn: turn)
        if drawn >= 1 {
            hole(edge)
            loop(edge, alpha, width)
        } else {
            trace(edge + edge.prefix(1), drawn, alpha, width)
        }
        for line in sketch.lines { trace(ExplainMath.place(line, x, y, size, turn: turn), drawn * 1.4 - 0.4, alpha * 0.72, width * 0.75) }
    }
}
