import SwiftUI

/// The day's circle, and in its middle the orb of the day: it weaves as the day's actions are done (owner, 2026-12-28; the drawing of the
/// moment that stood there is gone).
struct YourDayCircle: View {
    let day: YourDaySnapshot
    let minute: Int

    var body: some View {
        GeometryReader { proxy in
            let side: CGFloat = min(proxy.size.width, proxy.size.height)
            KeptColours(size: CGSize(width: side, height: side)) {
                ZStack {
                    YourDayDial(day: day, minute: minute).frame(width: side, height: side)
                    WidgetDayOrb(share: day.share, size: side * 0.55)
                }
                .frame(width: side, height: side)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}
