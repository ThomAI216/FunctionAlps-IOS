import Foundation

/// The nutrition coach's launch switch. Off until its server function is deployed and the owner says so: the app then offers no
/// way in. This hides the feature; what protects it is the function itself (signed-in members only, its own limits).
enum CoachFeature {
    static let launched = false

    static var isOn: Bool {
        #if DEBUG
        return launched || Showcase.isOn
        #else
        return launched
        #endif
    }
}
