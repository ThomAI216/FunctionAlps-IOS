import Foundation

/// The three colours of a task's orb on one ground: waiting, near its hour, done. Done is the ground's own colour, lighter.
struct TaskTones: Equatable, Sendable {
    let calm: UInt32
    let near: UInt32
    let done: UInt32

    static let green = TaskTones(calm: 0xBFE6CF, near: 0xFFE39A, done: 0x9FE0B9)
    static let orange = TaskTones(calm: 0xFFD6BD, near: 0xFFF0A6, done: 0xFFC9A3)
    static let blue = TaskTones(calm: 0xBCD2FF, near: 0xFFD394, done: 0xA6C8FF)
    static let teal = TaskTones(calm: 0xBFE6F2, near: 0xFFE0A0, done: 0x9FDDF0)
    static let violet = TaskTones(calm: 0xD8C8FF, near: 0xFFC3CF, done: 0xCDB8FF)
    static let pink = TaskTones(calm: 0xFFD3DF, near: 0xFFEAA8, done: 0xFFC0D2)
    static let gold = TaskTones(calm: 0xFFEFC4, near: 0xFFFFFF, done: 0xFFE39A)
    static let cream = TaskTones(calm: 0x6F877A, near: 0xB05F19, done: 0x34704A)
}
