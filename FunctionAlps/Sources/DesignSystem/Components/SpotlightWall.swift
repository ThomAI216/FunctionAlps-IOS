import SwiftUI

/// The app's wall, the page background of the screens that sit on it: Sage Fog, a light grey-green to grey-blue
/// gradient (owner, 2026-11-06: "a basic light background"). There is no choice to make (owner, 2026-12-23): a
/// wall stored by an earlier build is not read.
struct SpotlightWallView: View {
    var body: some View {
        LinearGradient(colors: [FAColor.sageFogTop, FAColor.sageFogBottom], startPoint: .top, endPoint: .bottom)
            .accessibilityHidden(true)
    }
}

/// Every content screen sits on the wall; the floating tab bar floats over it.
extension View {
    func faWall() -> some View {
        ZStack {
            SpotlightWallView().ignoresSafeArea()
            self
        }
    }
}
