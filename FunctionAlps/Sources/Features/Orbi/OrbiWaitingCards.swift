import SwiftUI

// The cards that wait for the member: a message to send, a photo to take, a page to open.

/// A message Orbi prepared. It is never sent from here: it opens in Messages, in the composer.
struct OrbiDraft: View {
    let words: String
    let theme: HomeTheme
    @Environment(AppRouter.self) private var router

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(OrbiTitles.kind(.message)).font(FATypography.sans(15, .semibold, relativeTo: .headline)).foregroundStyle(theme.muted)
            Text(words).font(FATypography.display(21, relativeTo: .title3)).foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            TalkButton(title: String(localized: "orbi.message.send", defaultValue: "Read and send"), theme: theme, main: true) {
                router.pendingMessageDraft = words
                router.push(.messages)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .modifier(HomeGlass(theme: theme, radius: 26))
    }
}

struct OrbiPhotoCard: View {
    let model: OrbiModel
    let card: OrbiCard
    let theme: HomeTheme
    @Environment(AppRouter.self) private var router
    @State private var camera = false

    private var of: String { card.act.of ?? "meal" }

    var body: some View {
        if model.added.contains(card.ref + "|photo") {
            OrbiPlainCard(title: OrbiTitles.kind(.photo), detail: String(localized: "orbi.photo.added", defaultValue: "Added to your meal above."), theme: theme)
        } else {
            VStack(spacing: 10) {
                TalkButton(title: String(localized: "orbi.photo.take", defaultValue: "Take a photo"), theme: theme, main: true, action: take)
                TalkButton(title: String(localized: "orbi.photo.keep", defaultValue: "Keep my words"), theme: theme, main: false) { model.leaveIt(card.ref) }
            }
            .padding(16)
            .modifier(HomeGlass(theme: theme, radius: 26))
            .fullScreenCover(isPresented: $camera) {
                CameraPicker(onImage: { image in
                    guard let jpeg = MealImage.jpeg(image) else { return }
                    // A kitchen or a recipe: Orbi says what he sees first, as with any photo.
                    if of == "meal" { model.took(jpeg, ref: card.ref) } else { Task { await model.show(jpeg) } }
                }, onCancel: {})
                .ignoresSafeArea()
            }
        }
    }

    private func take() {
        switch of {
        case "menu": router.push(.foodLife(.menu))
        case "supplement": router.push(.supplementScan)
        case "fridge", "recipe":
            if CameraPicker.isAvailable { camera = true } else { router.openOrbiPage(of == "recipe" ? "recipes" : "pantry") }
        default:
            if CameraPicker.isAvailable { camera = true } else { router.openOrbiPage("food") }
        }
    }
}

struct OrbiOpenCard: View {
    let page: String
    let theme: HomeTheme
    @Environment(AppRouter.self) private var router

    var body: some View {
        TalkButton(title: String(localized: "orbi.open", defaultValue: "Open the page"), theme: theme, main: false) { router.openOrbiPage(page) }
    }
}
