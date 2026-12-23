import SwiftUI

/// The kitchen on the Food page: the open fridge, what is at home, and a photo of it. The card opens the kitchen.
struct KitchenCard: View {
    let line: String

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 36, style: .continuous) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            NavigationLink(value: Route.foodLife(.pantry)) { kitchen }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
            KitchenPhotoLink(title: String(localized: "kitchen.photo.fridge", defaultValue: "Photograph your fridge"), page: .fridge)
        }
        .foregroundStyle(Color.white)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { KitchenGround() }
        .clipShape(shape)
        .contentShape(shape)
    }

    private var kitchen: some View {
        VStack(alignment: .leading, spacing: 4) {
            FridgeScene().frame(maxWidth: .infinity).padding(.bottom, 12)
            Text(String(localized: "pantry.title", defaultValue: "At home")).font(FATypography.display(30, relativeTo: .title))
            Text(line).font(FATypography.sans(16, relativeTo: .body))
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// A white capsule on the kitchen's green: a photo is one tap away. Not there unless the server reads photos; the page that
/// shows it asks (`learnPhotos`).
struct KitchenPhotoLink: View {
    let title: String
    let page: FoodLifePage
    @Environment(AppDependencies.self) private var dependencies

    var body: some View {
        if dependencies.foodLife.photosOn == true { link }
    }

    private var link: some View {
        NavigationLink(value: Route.foodLife(page)) {
            HStack(spacing: 9) {
                Image(systemName: "camera").font(.system(size: 15, weight: .medium)).accessibilityHidden(true)
                Text(title).font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).multilineTextAlignment(.leading)
            }
            .foregroundStyle(HomeTheme.day.ink)
            .padding(.horizontal, 18).padding(.vertical, 8)
            .frame(minHeight: 48)
            .background(Color.white.opacity(0.94), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
