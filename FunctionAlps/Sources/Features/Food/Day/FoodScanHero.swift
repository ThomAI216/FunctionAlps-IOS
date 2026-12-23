import SwiftUI

/// "Scan your lunch", the top of Food: real food edge to edge, or the day as a living drawing (`FoodScanTop`). The same words and the same
/// camera on both; they open the camera, and so does the picture. The drawing opens the member's day.
struct FoodScanHero: View {
    /// Today's day of the meal plan, when there is one.
    let plan: PlanDay?
    /// The meals read so far, and today's.
    let meals: [MealLog]
    let today: [MealLog]
    var extras = FoodDayPicture.Extras()
    let onScan: () -> Void
    /// A picture that can't be read gives way to the drawing.
    @State private var unreadable: String?
    @Environment(AppRouter.self) private var router

    private static let drawing: CGFloat = 242
    private static let veil = Color(hex: 0x14120E)

    private var hour: Int { HomeClock.hour() }

    private var title: String {
        switch FoodScanTop.meal(at: hour) {
        case .breakfast: String(localized: "food.scan.breakfast", defaultValue: "Scan your breakfast")
        case .lunch: String(localized: "food.scan.lunch", defaultValue: "Scan your lunch")
        case .snack: String(localized: "food.scan.snack", defaultValue: "Scan your snack")
        case .dinner, .other: String(localized: "food.scan.dinner", defaultValue: "Scan your dinner")
        }
    }

    private var picture: FoodScanTop.Picture {
        FoodScanTop.picture(plan: plan, meals: meals, hour: hour) { RecipePhoto.canShow($0) }
    }

    var body: some View {
        ZStack {
            switch picture {
            case .planned(let path, let title) where path != unreadable:
                photo(path, own: false, line: String(localized: "food.scan.onPlan", defaultValue: "On your plan: \(title)"))
            case .own(let path) where path != unreadable:
                photo(path, own: true, line: fills)
            default:
                day
            }
        }
        .foregroundStyle(Color.white)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private var fills: String { String(localized: "food.scan.fills", defaultValue: "One picture, and your day fills in") }

    // MARK: The photo

    private func photo(_ path: String, own: Bool, line: String) -> some View {
        Button(action: onScan) {
            words(line)
                .padding(.top, 120).padding(.bottom, 56)
                .frame(maxWidth: .infinity, minHeight: Self.height, alignment: .bottom)
                .background {
                    FoodPhotoGround(path: path, own: own) { unreadable = path }
                        .overlay {
                            LinearGradient(stops: [
                                .init(color: Self.veil.opacity(0.36), location: 0),
                                .init(color: Self.veil.opacity(0), location: 0.24),
                                .init(color: Self.veil.opacity(0), location: 0.44),
                                .init(color: Self.veil.opacity(0.82), location: 0.88),
                            ], startPoint: .top, endPoint: .bottom)
                        }
                        .allowsHitTesting(false)
                }
                .clipped()
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(line)
        .accessibilityAddTraits(.isButton)
    }

    // MARK: The drawing

    private var day: some View {
        FoodDayReader(meals: today, extras: extras) { picture in
            VStack(spacing: 0) {
                FoodDayLegend(picture).padding(.horizontal, 20).padding(.bottom, 4)
                Button { router.push(.foodLife(.hub)) } label: {
                    FoodDayDrawing(picture: picture)
                        .frame(height: Self.drawing)
                        .overlay { FoodDayHours(picture: picture, height: Self.drawing) }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(FoodDayWords.spoken(picture))
                .accessibilityHint(String(localized: "food.day.openHint", defaultValue: "Opens your day"))
                .accessibilityAddTraits(.isButton)
                Button(action: onScan) { words(fills).padding(.top, 16) }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(title)
                    .accessibilityAddTraits(.isButton)
            }
            .padding(.top, 68).padding(.bottom, 56)
        }
        .frame(maxWidth: .infinity, minHeight: Self.height, alignment: .bottom)
        .background { FuelGround(.foodDay) }
        .clipped()
    }

    private static var height: CGFloat { FoodHero<EmptyView, EmptyView>.height }

    // MARK: The words and the camera

    private func words(_ line: String) -> some View {
        HStack(alignment: .bottom, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(FATypography.display(34, relativeTo: .largeTitle)).fixedSize(horizontal: false, vertical: true)
                Text(line).font(FATypography.sans(15, relativeTo: .subheadline)).lineLimit(2)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "camera").font(.system(size: 25, weight: .regular)).foregroundStyle(HomeTheme.day.ink)
                .frame(width: 64, height: 64)
                .background(Color.white, in: Circle())
        }
        .padding(.horizontal, 20)
        .contentShape(Rectangle())
    }
}

/// A picture of food from edge to edge: a recipe's address, or the member's own photo, whose address is asked for first. The moving ground
/// stands in while it loads.
private struct FoodPhotoGround: View {
    let path: String
    let own: Bool
    let onUnreadable: () -> Void
    @State private var address: URL?
    @Environment(AppDependencies.self) private var dependencies

    var body: some View {
        FuelGround(.foodDay)
            .overlay { image }
            .clipped()
            .accessibilityHidden(true)
            .task(id: path) {
                guard own else { return }
                do { address = try await dependencies.meals.photoURL(path: path) } catch {
                    // Leaving the page cancels the read: that says nothing about the photo.
                    if !Task.isCancelled { onUnreadable() }
                }
            }
    }

    @ViewBuilder
    private var image: some View {
        if !own, !path.hasPrefix("https://") {
            RecipePhoto(path: path)
        } else if let url = own ? address : URL(string: path) {
            AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.3))) { phase in
                switch phase {
                case .success(let image): image.resizable().scaledToFill()
                case .failure(let error): Color.clear.onAppear { if (error as? URLError)?.code != .cancelled { onUnreadable() } }
                default: Color.clear
                }
            }
        }
    }
}
