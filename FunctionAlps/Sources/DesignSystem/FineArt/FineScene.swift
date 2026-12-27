import SwiftUI

/// What can be drawn. This file and the drawings know nothing of the app: the widgets are built with them too.
enum FineArtKind: Hashable, Sendable {
    case contour, ridge, sleep, breath, molecule, move, mind, sun
    case range(Double)
    /// A lab line: how far from the range the light circles (`LabLook.out`).
    case standing(Double)
    case heart, sheets, bloom, talk, meet, linked, cube, voice
    /// The moments of a day: a meal, a walk, deep work, digestion; then the kitchen's ring of fire and the line of energy.
    case cloud, deep, gut, hob, charge
    /// The night of the 14-day trial: a crescent of dots among a few stars.
    case moon

    /// Seconds between two frames: the two full fields are the heaviest to draw.
    var frameInterval: Double {
        switch self {
        case .contour, .meet: return 1.0 / 20.0
        default: return 1.0 / 24.0
        }
    }
}

enum FineScene {
    static func draw(_ kind: FineArtKind, with brush: inout FineBrush) {
        switch kind {
        case .contour: contour(brush)
        case .ridge: ridge(brush)
        case .meet: meet(brush)
        case .sleep: sleep(brush)
        case .breath: breath(brush)
        case .move: move(brush)
        case .heart: heart(brush)
        case .mind: mind(brush)
        case .sun: sun(brush)
        case .range(let value): range(brush, value: value)
        case .standing(let out): standing(brush, out: out)
        case .talk: talk(brush)
        case .voice: voice(brush)
        case .bloom: bloom(brush)
        case .molecule: molecule(&brush)
        case .sheets: sheets(&brush)
        case .linked: linked(brush)
        case .cube: cube(brush)
        case .cloud: cloud(brush)
        case .deep: deep(brush)
        case .gut: gut(brush)
        case .hob: hob(brush)
        case .charge: charge(brush)
        case .moon: moon(brush)
        }
    }
}
