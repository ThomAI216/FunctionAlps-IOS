import Foundation

extension LivingPage {
    /// Home's ground at a moment: the check-in opens on the same one (owner, 2026-12-23).
    static func home(at date: Date, calendar: Calendar = .current) -> LivingPage {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return .home(hour: Double(parts.hour ?? 12) + Double(parts.minute ?? 0) / 60)
    }
}
