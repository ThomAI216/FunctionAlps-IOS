import SwiftUI
import UIKit

/// The menu as a sheet of cream paper, slightly turned: blank lines, then the photo being read, then its dishes with the
/// fitting ones ringed. The rows under it say the same in words, so VoiceOver skips it.
struct MenuPaper: View {
    let dishes: [MenuScan.Dish]
    let photo: UIImage?
    let reading: Bool
    @State private var low = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        paper
            .frame(maxWidth: .infinity)
            .rotationEffect(.degrees(-2))
            .padding(.horizontal, 14)
            .dynamicTypeSize(...DynamicTypeSize.large)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 10, style: .continuous) }

    @ViewBuilder
    private var paper: some View {
        if let photo {
            Color.clear
                .frame(height: 260)
                .overlay { Image(uiImage: photo).resizable().scaledToFill() }
                .overlay { if reading { sweep } }
                .clipShape(shape)
        } else {
            VStack(spacing: 14) {
                if dishes.isEmpty { blank } else { ForEach(Array(dishes.prefix(7).enumerated()), id: \.offset) { _, dish in line(dish) } }
            }
            .padding(.horizontal, 20).padding(.vertical, 24)
            .frame(maxWidth: .infinity)
            .background(Color(hex: 0xF6F0E2), in: shape)
        }
    }

    private var blank: some View {
        ForEach([0.62, 0.8, 0.54, 0.74, 0.66], id: \.self) { width in
            GeometryReader { geo in
                Capsule().fill(Color(hex: 0x1A1A16, opacity: 0.14)).frame(width: geo.size.width * CGFloat(width)).frame(maxWidth: .infinity)
            }
            .frame(height: 7)
        }
    }

    private func line(_ dish: MenuScan.Dish) -> some View {
        let fits = dish.fit != .other && !dish.avoid
        return HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(dish.name).font(FATypography.display(16, relativeTo: .body)).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
            if let price = dish.price { Text(price).font(FATypography.sans(13, relativeTo: .footnote)) }
        }
        .foregroundStyle(Color(hex: 0x1A1A16, opacity: fits ? 1 : 0.6))
        .padding(.horizontal, 12).padding(.vertical, 7)
        .overlay { if fits { Capsule().strokeBorder(HomeTheme.day.button, lineWidth: 1.8) } }
    }

    private var sweep: some View {
        let glow = Color(hex: 0x9BE0B0)
        return LinearGradient(colors: [glow.opacity(0), glow.opacity(0.35), Color.white.opacity(0.7), glow.opacity(0.35), glow.opacity(0)], startPoint: .top, endPoint: .bottom)
            .frame(height: 60)
            .frame(maxHeight: .infinity, alignment: .top)
            .offset(y: low ? 210 : -20)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) { low = true }
            }
    }
}
