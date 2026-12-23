import Foundation

/// Proteins: a chain of amino acids, its fold, eaten and built again, the muscle it mends, the foods.
extension ExplainPen {
    private typealias M = ExplainMath

    mutating func protein(_ beat: Int, _ t: Double) {
        switch beat {
        case 0: proteinChain(t)
        case 1: proteinFold(t)
        case 2: proteinRebuild(t)
        case 3: proteinMuscle(t)
        default: proteinFoods(t)
        }
    }

    /// Single amino acids come from everywhere and link up.
    private mutating func proteinChain(_ t: Double) {
        for i in 0..<22 {
            let spot = M.scatter(i)
            let x: Double = M.wrap(spot.x * 400 + t * (4 + 6 * M.chance(i, 4)), 400) - 20
            let y: Double = 20 + spot.y * 320 + sin(t * 0.7 + Double(i)) * 8
            guard abs(y - 180) > 60 else { continue }
            amino(i + 2, x, y, 5 + 2.5 * M.chance(i, 3), 0.34)
        }
        let count = 11
        var places: [CGPoint] = [], landed: [Double] = []
        for i in 0..<count {
            let home = M.at(30 + Double(i) * 30, 180 + sin(Double(i) * 0.85 + t * 0.8) * 30)
            let start = M.at(Double(home.x) + (M.chance(i, 7) - 0.5) * 170, i % 2 == 0 ? -40 : 400)
            let q: Double = M.ease(t, 0.15 + Double(i) * 0.17, 1.1 + Double(i) * 0.17)
            places.append(M.mix(start, home, q))
            landed.append(q)
        }
        for i in 1..<count where landed[i] > 0.96 { line([places[i - 1], places[i]], 0.85, 2.2) }
        for i in 0..<count { amino(i, Double(places[i].x), Double(places[i].y), 11.5) }
    }

    /// The folded shape: a coil, two strands side by side, a second coil across. Around (0, 0, 0).
    private static let fold: [(x: Double, y: Double, z: Double)] = {
        var points: [(x: Double, y: Double, z: Double)] = []
        for i in 0..<40 {
            let q: Double = Double(i) / 39, a: Double = q * 4.5 * 2 * Double.pi
            points.append((x: -52 + cos(a) * 27 + q * 10, y: -78 + q * 142, z: 18 + sin(a) * 27))
        }
        points += [(x: -26, y: 74, z: -10), (x: -4, y: 58, z: -30)]
        for i in 0..<7 { points.append((x: 14 + (i % 2 == 0 ? 4 : -4), y: 30 - Double(i) * 16, z: -16)) }
        points += [(x: 26, y: -84, z: -10), (x: 46, y: -82, z: 0)]
        for i in 0..<7 { points.append((x: 54 + (i % 2 == 0 ? 4 : -4), y: -64 + Double(i) * 14, z: 4)) }
        points += [(x: 76, y: 32, z: 12), (x: 88, y: 48, z: 24)]
        for i in 0..<28 {
            let q: Double = Double(i) / 27, a: Double = q * 3 * 2 * Double.pi
            points.append((x: 80 - q * 92, y: 68 + q * 10 - cos(a) * 21, z: 30 + sin(a) * 21))
        }
        return points
    }()

    private mutating func proteinFold(_ t: Double) {
        let fold = Self.fold, n: Int = fold.count
        let turn: Double = -0.35 + 0.55 * sin(t * 0.55)
        let q: Double = M.ease(t, 0.4, 3)
        var places: [CGPoint] = [], depth: [Double] = []
        for (i, spot) in fold.enumerated() {
            let share: Double = Double(i) / Double(n - 1)
            // The ends of the chain are pulled in last.
            let own: Double = M.ease(q, abs(share - 0.5) * 0.7, 0.62 + abs(share - 0.5) * 0.76)
            let rx: Double = spot.x * cos(turn) + spot.z * sin(turn), rz: Double = spot.z * cos(turn) - spot.x * sin(turn)
            let line = M.at(-20 + share * 400, 180 + sin(share * 15 + t * 1.4) * 34)
            places.append(M.mix(line, M.at(172 + rx * 1.36, 176 + spot.y * 1.36), own))
            depth.append(max(-1, min(1, rz / 78)) * own)
        }
        let soft = M.smooth(places, steps: 5)
        // From the back to the front: each piece cuts its own way free, so the coils pass over each other.
        for i in depth.indices.dropLast().sorted(by: { depth[$0] < depth[$1] }) {
            let near: Double = depth[i], width: Double = 4.6 + near * 1.8
            let piece = Array(soft[(i * 5)...min(soft.count - 1, i * 5 + 5)])
            cut(piece, width + 5 * q)
            // A little longer than the cut, so a chain never cuts itself.
            line(Array(soft[max(0, i * 5 - 3)...min(soft.count - 1, i * 5 + 8)]), 1, width)
        }
        for i in stride(from: 0, to: n, by: 4) { amino(i / 4, Double(places[i].x), Double(places[i].y), 7 + depth[i] * 2) }
    }

    /// The eaten chain comes apart, and the same pieces make two other chains.
    private mutating func proteinRebuild(_ t: Double) {
        let count = 16
        let order: [Int] = [5, 11, 2, 14, 8, 0, 12, 6, 3, 15, 9, 1, 13, 4, 10, 7]
        var places: [CGPoint] = []
        for i in 0..<count {
            let first = M.at(40 + Double(i) * 18.6, 120 + sin(Double(i) * 0.9 + t) * 24)
            let loose = M.at(34 + M.scatter(i, 3).x * 292, 108 + M.scatter(i, 3).y * 150 + sin(t * 1.3 + Double(i) * 2) * 6)
            let slot: Int = order[i]
            let second = slot < 8
                ? M.at(30 + Double(slot) * 24, 186 + sin(Double(slot) * 1.5 + t * 0.9) * 15)
                : M.at(284 + cos(Double(slot - 8) * 0.785 + t * 0.35) * 47, 186 + sin(Double(slot - 8) * 0.785 + t * 0.35) * 47)
            let apart: Double = M.ease(t, 0.7 + Double(i) * 0.05, 1.7 + Double(i) * 0.05)
            let built: Double = M.ease(t, 2.3 + Double(slot) * 0.08, 3.2 + Double(slot) * 0.08)
            places.append(M.mix(M.mix(first, loose, apart), second, built))
        }
        let whole: Double = 1 - M.ease(t, 0.5, 0.9)
        if whole > 0 { line(places, 0.85 * whole, 2) }
        let bySlot: [CGPoint] = (0..<count).map { slot in places[order.firstIndex(of: slot) ?? 0] }
        line(Array(bySlot[0..<8]), 0.85 * M.ease(t, 3.4, 3.9), 2)
        loop(Array(bySlot[8..<16]), 0.85 * M.ease(t, 4, 4.5), 2)
        for i in 0..<count { amino(i, Double(places[i].x), Double(places[i].y), 9) }
    }

    /// Muscle: long threads side by side. A tear closes with new pieces, then it pulls together.
    private mutating func proteinMuscle(_ t: Double) {
        let pull: Double = M.ease(t, 3.5, 4.1) * (0.5 + 0.5 * sin((t - 3.5) * 2.2))
        for k in 0..<9 {
            let lane: Double = Double(k) - 4
            let mend: Double = M.ease(t, 0.8 + Double(k) * 0.2, 1.9 + Double(k) * 0.2)
            let gapAt: Double = 180 + (M.chance(k, 31) - 0.5) * 46
            let half: Double = 26 + 26 * M.chance(k, 32) + (4 - abs(lane)) * 5
            let y: (Double) -> Double = { x in 180 + lane * (15 + 9 * sin(x / 360 * Double.pi)) * (1 + 0.16 * pull * sin(x / 360 * Double.pi)) }
            let left: [CGPoint] = stride(from: -10.0, through: gapAt - half, by: 6).map { M.at($0, y($0)) }
            let right: [CGPoint] = stride(from: gapAt + half, through: 370, by: 6).map { M.at($0, y($0)) }
            line(left, 0.85, 2)
            line(right, 0.85, 2)
            let pieces: Int = max(3, Int(half * 2 / 12))
            for i in 0..<pieces {
                let x: Double = gapAt - half + (Double(i) + 0.5) * half * 2 / Double(pieces)
                let come: Double = M.ease(mend, Double(i) / Double(pieces) * 0.6, 0.4 + Double(i) / Double(pieces) * 0.6)
                guard come > 0 else { continue }
                let from = M.at(x + (M.chance(k * 9 + i, 33) - 0.5) * 120, lane < 0 ? -20 : 380)
                let spot = M.mix(from, M.at(x, y(x)), come)
                amino(k + i, Double(spot.x), Double(spot.y), 5.2)
            }
        }
        // The cross stripes of muscle, closer together when it pulls.
        let step: Double = 24 - 6 * pull
        for i in -8...8 {
            let x: Double = 180 + Double(i) * step
            guard x > 0, x < 360, abs(x - 180) > 84 || t > 3.2 else { continue }
            let reach: Double = 4 * (15 + 9 * sin(x / 360 * Double.pi)) + 6
            let shown: Double = abs(x - 180) > 84 ? 0.34 : 0.34 * M.ease(t, 3.2, 3.8)
            line([M.at(x, 180 - reach), M.at(x, 180 + reach)], shown, 1.2)
        }
    }

    private mutating func proteinFoods(_ t: Double) {
        let spots: [(food: ExplainFood, x: Double, y: Double, size: Double, turn: Double)] = [
            (.egg, 92, 104, 62, -0.2), (.fish, 246, 96, 86, -0.12), (.yoghurt, 98, 264, 68, 0), (.pod, 262, 250, 74, -0.2),
        ]
        for (i, spot) in spots.enumerated() {
            let come: Double = M.ease(t, Double(i) * 0.35, 1.5 + Double(i) * 0.35)
            let y: Double = spot.y + sin(t * 0.9 + Double(i) * 1.7) * 3
            food(spot.food, spot.x, y, spot.size, turn: spot.turn, drawn: come)
            // The same chain in each of them.
            guard spot.food != .pod else { continue }
            let room = M.place([spot.food.sketch.room], spot.x, y, spot.size, turn: spot.turn)[0]
            let inside: Double = M.ease(t, 1.5 + Double(i) * 0.3, 2.3 + Double(i) * 0.3)
            let beads: [CGPoint] = (0..<5).map { b in M.at(Double(room.x) + (Double(b) - 2) * 10.5, Double(room.y) + sin(Double(b) * 1.4 + t * 1.4) * 5) }
            line(beads, inside * 0.9, 1.2)
            for (b, bead) in beads.enumerated() where inside > 0.05 { amino(b + i, Double(bead.x), Double(bead.y), 4.4 * inside, inside) }
        }
    }
}
