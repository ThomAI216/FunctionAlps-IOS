import SwiftUI

/// The plate across the top of a meal's page: the member's photo, or the meal drawn (`MealArt`). Its name stands on the sheet below.
struct MealPlateTop: View {
    /// The photo just taken.
    var photo: UIImage? = nil
    /// The stored photo's path, for a meal logged earlier.
    var path: String? = nil
    let meal: MealLog?
    var onBack: (() -> Void)? = nil

    private var drawn: Bool { photo == nil && path == nil }

    var body: some View {
        Color.clear
            .frame(height: 470)
            .frame(maxWidth: .infinity)
            .background {
                // The picture fills more than its place: it is cut to it here, then grows with a pull.
                Color.clear
                    .overlay { MealPlatePicture(photo: photo, path: path, input: MealArtInput(meal: meal)) }
                    .overlay {
                        LinearGradient(colors: [.black.opacity(drawn ? 0.16 : 0.3), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.3))
                            .allowsHitTesting(false)
                    }
                    .clipped()
                    .stretchesOnPull()
            }
            .overlay(alignment: .topLeading) { back }
    }

    @ViewBuilder private var back: some View {
        if let onBack {
            Button(action: onBack) {
                Image(systemName: "chevron.left").font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.white)
                    .frame(width: 44, height: 44)
                    .background(Color.black.opacity(drawn ? 0 : 0.28), in: Circle())
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.leading, 12).padding(.top, 56)
            .accessibilityLabel(String(localized: "action.back", defaultValue: "Go back"))
        }
    }
}

/// The photo always wins; the drawing stands in its place until it arrives, and when it cannot be read.
private struct MealPlatePicture: View {
    let photo: UIImage?
    let path: String?
    let input: MealArtInput
    @Environment(AppDependencies.self) private var dependencies
    @State private var url: URL?
    @State private var arrived = false

    var body: some View {
        if let photo {
            Image(uiImage: photo).resizable().scaledToFill().allowsHitTesting(false).accessibilityHidden(true)
        } else {
            ZStack {
                if !arrived { MealArt(input: input).transition(.opacity) }
                if let url { stored(url) }
            }
            .animation(.easeInOut(duration: 0.4), value: arrived)
            .task(id: path) {
                arrived = false
                url = nil
                guard let path else { return }
                url = try? await dependencies.meals.photoURL(path: path)
            }
        }
    }

    private func stored(_ url: URL) -> some View {
        Color.clear
            .overlay {
                AsyncImage(url: url) { phase in
                    if case .success(let image) = phase {
                        image.resizable().scaledToFill().onAppear { arrived = true }
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
