import CoreGraphics
import Foundation

/// A skeletal structure as a chemist would write it down: its atoms, its bonds and its formula. The lines, wedges and letters are worked
/// out from them, so what is drawn is what is counted.
struct NutrientSkeleton: Sendable, Equatable {
    struct Atom: Sendable, Equatable {
        let point: CGPoint
        /// "C", "N", "O", "S", "P", "Co", "H"; "*" where the chain goes on.
        let element: String
        /// Written for every atom but carbon, whose hydrogens follow from its bonds.
        let hydrogens: Int?
        let charge: Int
        var isCarbon: Bool { element == "C" }
    }

    struct Bond: Sendable, Equatable {
        /// `dative`: a pair of electrons one atom lends to a metal, as four of B12's nitrogens do to its cobalt.
        enum Kind: Character, Sendable { case single = "-", double = ":", doubleRight = "=", doubleLeft = "~", wedge = "w", hash = "h", triple = "#", dative = ">" }
        let from: Int
        let to: Int
        let kind: Kind
        /// What it takes of an atom's bonds; the pair lent to a metal takes nothing.
        var order: Int {
            switch kind {
            case .single, .wedge, .hash: 1
            case .double, .doubleLeft, .doubleRight: 2
            case .triple: 3
            case .dative: 0
            }
        }
    }

    /// A letter, or the small hydrogens and charge beside it.
    struct Sign: Sendable, Equatable {
        let text: String
        let point: CGPoint
        let width: CGFloat
    }

    struct Line: Sendable, Equatable {
        let from: CGPoint
        let to: CGPoint
    }

    let atoms: [Atom]
    let bonds: [Bond]
    let formula: String
    let signs: [Sign]
    /// Everything drawn, letters included.
    let box: CGRect

    /// In drawing units; a bond is 100 long.
    static let lineWidth: CGFloat = 8
    static let letterSize: CGFloat = 58
    private static let letterRoom: CGFloat = 34

    /// Reads one row of `NutrientSkeletonData`.
    init?(row: String) {
        let parts = row.split(separator: "|")
        guard parts.count == 3 else { return nil }
        let atoms = parts[0].split(separator: " ").compactMap(Self.atom)
        let bonds = parts[1].split(separator: " ").compactMap(Self.bond)
        guard !atoms.isEmpty, bonds.allSatisfy({ $0.from < atoms.count && $0.to < atoms.count && $0.from != $0.to }) else { return nil }
        self.atoms = atoms
        self.bonds = bonds
        formula = String(parts[2])
        signs = Self.signs(atoms, bonds)
        box = Self.box(atoms, signs)
    }

    // MARK: Drawing

    /// The strokes. Without letters (a very small drawing) the bonds run on to the atoms.
    func lines(letters: Bool) -> [Line] {
        bonds.flatMap { bond -> [Line] in
            guard bond.kind != .wedge else { return [] }
            let end = ends(bond, letters: letters)
            let along = end.along, across = CGPoint(x: -along.y, y: along.x)
            func line(_ side: CGFloat, _ cutFrom: CGFloat = 0, _ cutTo: CGFloat = 0) -> Line {
                Line(from: CGPoint(x: end.from.x + across.x * side + along.x * cutFrom, y: end.from.y + across.y * side + along.y * cutFrom),
                     to: CGPoint(x: end.to.x + across.x * side - along.x * cutTo, y: end.to.y + across.y * side - along.y * cutTo))
            }
            switch bond.kind {
            case .single, .wedge, .dative: return [line(0)]
            case .triple: return [line(0), line(-14), line(14)]
            case .double: return [line(-8), line(8)]
            case .doubleRight: return [line(0), line(17, end.freeFrom ? 14 : 0, end.freeTo ? 14 : 0)]
            case .doubleLeft: return [line(0), line(-17, end.freeFrom ? 14 : 0, end.freeTo ? 14 : 0)]
            case .hash:
                return (1...6).map { step in
                    let part = CGFloat(step) / 6, half: CGFloat = 2 + 8 * part
                    let middle = CGPoint(x: end.from.x + (end.to.x - end.from.x) * part, y: end.from.y + (end.to.y - end.from.y) * part)
                    return Line(from: CGPoint(x: middle.x - across.x * half, y: middle.y - across.y * half), to: CGPoint(x: middle.x + across.x * half, y: middle.y + across.y * half))
                }
            }
        }
    }

    /// The filled bonds that come towards the reader: a point and its base.
    func wedges(letters: Bool) -> [[CGPoint]] {
        bonds.filter { $0.kind == .wedge }.map { bond in
            let end = ends(bond, letters: letters)
            let across = CGPoint(x: -end.along.y * 10, y: end.along.x * 10)
            return [end.from, CGPoint(x: end.to.x + across.x, y: end.to.y + across.y), CGPoint(x: end.to.x - across.x, y: end.to.y - across.y)]
        }
    }

    private func ends(_ bond: Bond, letters: Bool) -> (from: CGPoint, to: CGPoint, along: CGPoint, freeFrom: Bool, freeTo: Bool) {
        let a = atoms[bond.from], b = atoms[bond.to]
        let dx = b.point.x - a.point.x, dy = b.point.y - a.point.y
        let long = max(1, (dx * dx + dy * dy).squareRoot())
        let along = CGPoint(x: dx / long, y: dy / long)
        let freeFrom = a.isCarbon || !letters, freeTo = b.isCarbon || !letters
        let start: CGFloat = freeFrom ? 0 : Self.letterRoom, stop: CGFloat = freeTo ? 0 : Self.letterRoom
        return (CGPoint(x: a.point.x + along.x * start, y: a.point.y + along.y * start),
                CGPoint(x: b.point.x - along.x * stop, y: b.point.y - along.y * stop), along, freeFrom, freeTo)
    }

    // MARK: Reading

    private static func atom(_ text: Substring) -> Atom? {
        let bits = text.split(separator: ",")
        guard bits.count >= 2, let x = Double(bits[0]), let y = Double(bits[1]) else { return nil }
        let point = CGPoint(x: x, y: y)
        guard bits.count == 3 else { return Atom(point: point, element: "C", hydrogens: nil, charge: 0) }
        let charge = bits[2].hasSuffix("+") ? 1 : bits[2].hasSuffix("-") ? -1 : 0
        let element = bits[2] == "*" ? "*" : String(bits[2].prefix { $0.isLetter })
        return Atom(point: point, element: element, hydrogens: bits[2].first { $0.isNumber }?.wholeNumberValue ?? 0, charge: charge)
    }

    private static func bond(_ text: Substring) -> Bond? {
        guard let mark = text.firstIndex(where: { !$0.isNumber }), let kind = Bond.Kind(rawValue: text[mark]),
              let from = Int(text[..<mark]), let to = Int(text[text.index(after: mark)...]) else { return nil }
        return Bond(from: from, to: to, kind: kind)
    }

    /// The letters, with their hydrogens on the side the bonds leave free.
    private static func signs(_ atoms: [Atom], _ bonds: [Bond]) -> [Sign] {
        atoms.enumerated().flatMap { index, atom -> [Sign] in
            if atom.isCarbon { return [] }
            if atom.element == "*" { return [Sign(text: "…", point: atom.point, width: 50)] }
            var signs = [Sign(text: atom.element, point: atom.point, width: 44)]
            let hydrogens = atom.hydrogens ?? 0
            let text = (hydrogens == 0 ? "" : hydrogens == 1 ? "H" : "H₂") + (atom.charge > 0 ? "⁺" : atom.charge < 0 ? "⁻" : "")
            guard !text.isEmpty else { return signs }
            let others = bonds.compactMap { $0.from == index ? atoms[$0.to].point : $0.to == index ? atoms[$0.from].point : nil }
            let free = others.reduce(CGPoint.zero) { CGPoint(x: $0.x + atom.point.x - $1.x, y: $0.y + atom.point.y - $1.y) }
            let width: CGFloat = hydrogens == 0 ? 30 : hydrogens == 1 ? 42 : 62
            let place: CGPoint
            if others.count > 1, hydrogens > 0, abs(free.y) > abs(free.x) {
                place = CGPoint(x: atom.point.x, y: atom.point.y + (free.y > 0 ? 50 : -50))
            } else {
                let side: CGFloat = hydrogens > 0 && free.x < -20 ? -1 : 1
                place = CGPoint(x: atom.point.x + side * (22 + width / 2), y: atom.point.y)
            }
            signs.append(Sign(text: text, point: place, width: width))
            return signs
        }
    }

    /// Never tighter than a few bonds, so ethanol is not drawn as large as B12.
    private static func box(_ atoms: [Atom], _ signs: [Sign]) -> CGRect {
        let xs = atoms.map(\.point.x) + signs.flatMap { [$0.point.x - $0.width / 2, $0.point.x + $0.width / 2] }
        let ys = atoms.map(\.point.y) + signs.flatMap { [$0.point.y - 24, $0.point.y + 24] }
        guard let left = xs.min(), let right = xs.max(), let top = ys.min(), let bottom = ys.max() else { return .zero }
        let width = max(right - left + 20, 380), height = max(bottom - top + 20, 220)
        return CGRect(x: (left + right - width) / 2, y: (top + bottom - height) / 2, width: width, height: height)
    }
}

// MARK: - Counting

extension NutrientSkeleton {
    /// The atoms of the drawing: a carbon's hydrogens are the bonds it has left out of four. Nil when an atom has too many bonds.
    var counted: [String: Int]? {
        var counts: [String: Int] = [:]
        for (index, atom) in atoms.enumerated() where atom.element != "*" {
            let used = bonds.filter { $0.from == index || $0.to == index }.reduce(0) { $0 + $1.order }
            let hydrogens = atom.hydrogens ?? 4 - used
            // A metal has no fixed number of bonds.
            guard hydrogens >= 0, atom.element == "Co" || used + hydrogens == Self.bondsOf(atom) else { return nil }
            counts[atom.element, default: 0] += 1
            if hydrogens > 0 { counts["H", default: 0] += hydrogens }
        }
        return counts
    }

    private static func bondsOf(_ atom: Atom) -> Int? {
        switch atom.element {
        case "C": 4
        case "N": 3 + atom.charge
        case "O": 2 + atom.charge
        case "S": 2
        case "P": 5
        case "H": 1
        default: nil
        }
    }

    /// "C8H10N4O2" as numbers of atoms.
    static func atoms(in formula: String) -> [String: Int] {
        var counts: [String: Int] = [:]
        var element = "", number = ""
        func close() { if !element.isEmpty { counts[element, default: 0] += Int(number) ?? 1 } }
        for letter in formula {
            if letter.isNumber { number.append(letter) } else if letter.isLowercase { element.append(letter) } else if letter.isUppercase { close(); element = String(letter); number = "" }
        }
        close()
        return counts
    }
}
