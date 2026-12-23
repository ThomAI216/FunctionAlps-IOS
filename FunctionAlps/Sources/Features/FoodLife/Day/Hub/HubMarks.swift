import Foundation

extension DialSupplements {
    /// Logged coffees as beans outside the ring. They are signs only, never among the supplements counted as taken, and a coffee within a
    /// quarter of an hour of a ticked caffeine supplement is that same one.
    init(_ base: DialSupplements, coffees: [CaffeineMark]) {
        let ticked = base.marks.filter { $0.sign == .bean && $0.ticked }
        let extra: [Mark] = coffees.filter { coffee in !ticked.contains { DialClock.distance($0.minute, coffee.minute) <= Self.together } }
            .map { Mark(minute: $0.minute, ticked: true, sign: .bean, ids: []) }
        items = base.items
        marks = base.marks + extra
    }
}
