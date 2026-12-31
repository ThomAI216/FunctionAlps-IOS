import SwiftUI

/// Our films by the hour (Thomas, 2026-12-29: "a dimmer and smoother for the eyes mode especially in evening"): bright by day,
/// then a shade that comes slowly from 18:00, is whole at 21:00 and leaves with the morning. What counts in the evening is
/// less light, so it dims first and only leans warm; the colours of the pictures stay theirs.
enum StoryEvening {
    static let begins = 18.0
    static let whole = 21.0
    static let morning = 5.5
    static let deepest = 0.42

    /// 0 by day, 1 in the evening and at night.
    static func amount(at hour: Double) -> Double {
        guard hour.isFinite else { return 0 }
        if hour < morning || hour >= whole { return 1 }
        guard hour > begins else { return 0 }
        let t = (hour - begins) / (whole - begins)
        return t * t * (3 - 2 * t)
    }

    static func hour(of date: Date, calendar: Calendar = .current) -> Double {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return Double(parts.hour ?? 12) + Double(parts.minute ?? 0) / 60
    }
}

/// The shade itself, over the film and under the bars.
struct StoryEveningShade: View {
    var date = Date()

    var body: some View {
        Color(red: 0.07, green: 0.035, blue: 0.01)
            .opacity(StoryEvening.amount(at: StoryEvening.hour(of: date)) * StoryEvening.deepest)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
