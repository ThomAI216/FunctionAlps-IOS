import SwiftUI
import UIKit

extension LivingFoot {
    /// The home indicator's room, or a little air on a phone with a button.
    @MainActor static var inset: CGFloat {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.compactMap { $0.keyWindow }.first
        return max(18, window?.safeAreaInsets.bottom ?? 34)
    }

    /// Soft at both ends.
    fileprivate static func fade() -> [Gradient.Stop] {
        (0...8).map { step in
            let t: Double = Double(step) / 8
            return Gradient.Stop(color: Color.black.opacity(t * t * (3 - 2 * t)), location: CGFloat(t))
        }
    }
}

/// Clear at its upper edge, full after `tall`: laid over what comes up at the foot of the screen.
struct LivingFootMask: View {
    let tall: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(stops: LivingFoot.fade(), startPoint: .top, endPoint: .bottom).frame(height: tall)
            Color.black
        }
    }
}

/// The page's own ground once more, over the content, at the foot of the screen only: the same colours at the same places and the same
/// moment, so all one sees is the content going out. It stands still while the page moves under it.
struct LivingFootFade: View {
    let page: LivingPage
    let mountain: Bool
    /// As in `LivingLayers`: the content's upper edge on the screen, now and at rest, and the content's size.
    let top: CGFloat
    let lead: CGFloat
    let size: CGSize

    /// Below the screen, for a quick bounce at the page's end.
    private static let spare: CGFloat = 60

    var body: some View {
        let screen: CGSize = UIScreen.main.bounds.size
        let tall: CGFloat = (LivingFoot.inset + LivingFoot.whole).rounded(.up)
        // Whole points from the ground behind: the two pictures lie dot on dot.
        let origin: CGFloat = screen.height - tall
        LivingPane(page: page, mountain: mountain, scroll: lead - top + origin, length: max(screen.height, size.height + lead),
                   size: CGSize(width: screen.width, height: tall + Self.spare), origin: origin, foot: true)
            .mask(alignment: .top) { LivingFootMask(tall: LivingFoot.whole - LivingFoot.gone) }
            .offset(x: (size.width - screen.width) / 2, y: origin - top)
    }
}
