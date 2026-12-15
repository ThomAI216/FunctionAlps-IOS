import CoreGraphics
import Foundation
import Testing
@testable import FunctionAlps

@Suite("SVGPath — the muscle map's path data")
struct SVGPathTests {
    @Test func absoluteAndRelativeLines() {
        let s = SVGPath.parse("M10 20 L30 40 l5 5 H0 v-10 z")
        #expect(s == [.move(CGPoint(x: 10, y: 20)), .line(CGPoint(x: 30, y: 40)), .line(CGPoint(x: 35, y: 45)),
                      .line(CGPoint(x: 0, y: 45)), .line(CGPoint(x: 0, y: 35)), .close])
    }

    @Test func implicitLinetoAfterMove() {
        let s = SVGPath.parse("m1 1 2 2 3 3")
        #expect(s == [.move(CGPoint(x: 1, y: 1)), .line(CGPoint(x: 3, y: 3)), .line(CGPoint(x: 6, y: 6))])
    }

    @Test func compactNumbers() {
        // "-.5.3" is -0.5 then 0.3; "1-2" is 1 then -2; an exponent is one number.
        let s = SVGPath.parse("M0 0l-.5.3 1-2 1e1 1E-1")
        // Relative moves accumulate in floating point (-1.7 + 0.1 is -1.5999…), so points compare within a tolerance.
        let expected: [CGPoint] = [.zero, CGPoint(x: -0.5, y: 0.3), CGPoint(x: 0.5, y: -1.7), CGPoint(x: 10.5, y: -1.6)]
        let points: [CGPoint] = s.compactMap { seg in
            switch seg { case .move(let p), .line(let p): return p; default: return nil }
        }
        #expect(s.count == 4)
        #expect(points.count == expected.count)
        for (p, e) in zip(points, expected) {
            #expect(abs(p.x - e.x) < 1e-9 && abs(p.y - e.y) < 1e-9)
        }
        if case .move = s[0] {} else { Issue.record("the first segment must be a move") }
    }

    @Test func cubicAndSmoothCubic() {
        let s = SVGPath.parse("M0 0C1 1 2 1 3 0S5 -1 6 0")
        #expect(s.count == 3)
        #expect(s[2] == .cubic(control1: CGPoint(x: 4, y: -1), control2: CGPoint(x: 5, y: -1), to: CGPoint(x: 6, y: 0)))
    }

    @Test func quadAndSmoothQuad() {
        let s = SVGPath.parse("M0 0Q1 2 2 0T4 0")
        #expect(s[2] == .quad(control: CGPoint(x: 3, y: -2), to: CGPoint(x: 4, y: 0)))
    }

    @Test func relativeCurvesAreRelativeToTheCurrentPoint() {
        let s = SVGPath.parse("M10 10c1 1 2 2 3 3")
        #expect(s[1] == .cubic(control1: CGPoint(x: 11, y: 11), control2: CGPoint(x: 12, y: 12), to: CGPoint(x: 13, y: 13)))
    }

    @Test func arcFlagsWithoutSeparatorsParse() {
        // The artwork writes "a1.71 1.71 0 012.89 1.12": rotation 0, flags 0 and 1, then 2.89 and 1.12.
        let s = SVGPath.parse("M0 0a1.71 1.71 0 012.89 1.12")
        #expect(s.count >= 2)
        guard case .cubic(_, _, let end)? = s.last else { Issue.record("an arc becomes cubic curves"); return }
        #expect(abs(end.x - 2.89) < 1e-9 && abs(end.y - 1.12) < 1e-9)
    }

    @Test func halfCircleArcGoesThroughTheRightPoint() {
        // From (0,0) to (2,0), radius 1, sweep 1: a half circle below (y grows downwards in SVG, sweep=1 is clockwise).
        let s = SVGPath.parse("M0 0A1 1 0 0 1 2 0")
        let curves = s.dropFirst()
        #expect(curves.count == 2)   // two quarter turns
        guard case .cubic(_, _, let mid) = curves.first!, case .cubic(_, _, let end) = curves.last! else { Issue.record("cubics"); return }
        #expect(abs(mid.x - 1) < 1e-9 && abs(abs(mid.y) - 1) < 1e-9)
        #expect(abs(end.x - 2) < 1e-9 && abs(end.y) < 1e-9)
    }

    @Test func zeroRadiusArcIsALine() {
        #expect(SVGPath.parse("M0 0A0 5 0 0 1 4 4") == [.move(.zero), .line(CGPoint(x: 4, y: 4))])
    }

    @Test func garbageStopsWithWhatWasParsed() {
        #expect(SVGPath.parse("M1 2 L3") == [.move(CGPoint(x: 1, y: 2))])
        #expect(SVGPath.parse("").isEmpty)
        #expect(SVGPath.parse("1 2 3").isEmpty)
    }

    @Test func everyShippedBodyPathParsesAndStaysInsideItsViewBox() {
        for side in BodySide.allCases {
            let box = side.viewBox
            let regions = BodyMap.segments(for: side)
            #expect(!regions.isEmpty)
            for (slug, paths) in regions {
                for segments in paths {
                    #expect(segments.count > 1, "\(slug) parsed to nothing")
                    guard let bounds = SVGPath.bounds(of: segments) else { Issue.record("\(slug) has no bounds"); continue }
                    #expect(bounds.minX >= box.x - 60 && bounds.maxX <= box.x + box.width + 60, "\(side.rawValue)/\(slug) x outside the viewBox")
                    #expect(bounds.minY >= box.y - 60 && bounds.maxY <= box.y + box.height + 60, "\(side.rawValue)/\(slug) y outside the viewBox")
                }
            }
        }
    }
}
