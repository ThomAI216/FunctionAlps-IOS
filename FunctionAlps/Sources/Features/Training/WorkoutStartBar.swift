import SwiftUI

/// Pinned above the floating tab bar: "Start workout", and a tick to mark it done where that can be logged honestly.
struct WorkoutStartBar: View {
    let onStart: () -> Void
    /// Nil hides the tick.
    let onDone: (() -> Void)?

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onStart) {
                HStack(spacing: 10) {
                    Image(systemName: "play.fill").font(.system(size: 16)).accessibilityHidden(true)
                    Text(String(localized: "training.startWorkout", defaultValue: "Start workout"))
                        .font(FATypography.sans(17, .semibold, relativeTo: .headline))
                        .multilineTextAlignment(.center)
                }
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity, minHeight: 58)
                .background(FAColor.forest, in: Capsule())
                .shadow(color: FAColor.forestDark.opacity(0.35), radius: 10, y: 6)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            if let onDone {
                Button(action: onDone) {
                    Image(systemName: "checkmark").font(.system(size: 20, weight: .semibold)).foregroundStyle(FAColor.forest)
                        .frame(width: 58, height: 58)
                        .background(Color.white, in: Circle())
                        .overlay { Circle().strokeBorder(FAColor.forestMist, lineWidth: 1.5) }
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "training.video.done", defaultValue: "I did this workout"))
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 22)
        .padding(.bottom, FASpacing.tabBarInset)
        .background {
            LinearGradient(stops: [.init(color: FAColor.warm.opacity(0), location: 0), .init(color: FAColor.warm, location: 0.25)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .bottom)
        }
    }
}
