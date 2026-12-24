import SwiftUI

/// A photo inside its fine corner marks: while he looks at it a line travels down.
struct OrbiPhotoFrame: View {
    let jpeg: Data
    let looking: Bool
    @State private var image: UIImage?

    var body: some View {
        Color.black.opacity(0.35)
            .overlay { if let image { Image(uiImage: image).resizable().scaledToFill() } }
            .overlay { OrbiCorners(scanning: looking).padding(26) }
            .frame(maxWidth: .infinity).frame(height: 380)
            .clipShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
            .task(id: jpeg) { image = UIImage(data: jpeg) }
            .accessibilityElement()
            .accessibilityLabel(OrbiTitles.kind(.photo))
            .accessibilityAddTraits(.isImage)
    }
}

/// Four corner marks, and the line that reads.
struct OrbiCorners: View {
    var scanning = false

    var body: some View {
        LivingClock(interval: 1.0 / 24.0, calm: !scanning, keeps: true) { time in
            let scanning = self.scanning
            Canvas { context, size in
                let brush = FineBrush(context: context, tint: .white, size: size, t: time)
                let w = brush.width - 2, h = brush.height - 2, arm: Double = min(w, h) * 0.13
                for (x, y, dx, dy) in [(1.0, 1.0, 1.0, 1.0), (w, 1.0, -1.0, 1.0), (1.0, h, 1.0, -1.0), (w, h, -1.0, -1.0)] {
                    var mark = Path()
                    mark.move(to: CGPoint(x: x + dx * arm, y: y))
                    mark.addLine(to: CGPoint(x: x, y: y))
                    mark.addLine(to: CGPoint(x: x, y: y + dy * arm))
                    brush.stroke(mark, 0.95, 1.8)
                }
                if scanning {
                    let y: Double = h * (0.5 - 0.5 * cos(time * 1.1))
                    brush.segment(CGPoint(x: 4, y: y), CGPoint(x: w - 3, y: y), 0.6, 1)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// What he sees, already chosen, changed by a tap; nothing is done with the photo before the button.
struct OrbiSeenCard: View {
    let model: OrbiModel
    let card: OrbiCard
    @Binding var chosen: OrbiSeen.Subject?
    let seen: OrbiSeen
    @Environment(\.groundInk) private var inks

    private static let subjects: [OrbiSeen.Subject] = [.menu, .meal, .supplement, .fridge, .recipe]
    private var subject: OrbiSeen.Subject { chosen ?? seen.of }

    var body: some View {
        if model.added.contains(card.ref + "|photo") {
            OrbiSlimCard(model: model, card: card, title: OrbiTitles.kind(.photo), detail: String(localized: "orbi.photo.added", defaultValue: "Added to your meal above."),
                         tone: .meal, figure: .art(.cloud))
        } else if card.state == .done, model.hasPhoto(card.ref) {
            choice
        } else if card.state == .working {
            OrbiCardFoot(model: model, card: card).foregroundStyle(inks.ink)
        } else {
            OrbiOfferError(model: model, key: card.ref).foregroundStyle(inks.ink)
        }
    }

    private var choice: some View {
        VStack(alignment: .leading, spacing: 14) {
            FuelFlow(spacing: 8) {
                ForEach(Self.subjects, id: \.self) { item in
                    OrbiPill(title: OrbiTitles.subject(item), on: subject == item) { chosen = item }
                }
            }
            OrbiOfferError(model: model, key: card.ref)
            FuelButton(title: OrbiCardWords.go(subject)) { model.confirmPhoto(card.ref, as: subject) }
                .disabled(subject == .other).opacity(subject == .other ? 0.5 : 1)
        }
        .foregroundStyle(inks.ink)
    }
}

/// A photo would say more than the words: the camera, or the words as they are.
struct OrbiPhotoAsk: View {
    let model: OrbiModel
    let card: OrbiCard
    @Environment(\.groundInk) private var inks

    var body: some View {
        if model.added.contains(card.ref + "|photo") {
            OrbiSlimCard(model: model, card: card, title: OrbiTitles.kind(.photo), detail: String(localized: "orbi.photo.added", defaultValue: "Added to your meal above."),
                         tone: .meal, figure: .art(.cloud))
        } else if card.state == .declined {
            OrbiCardFoot(model: model, card: card).foregroundStyle(inks.ink)
        } else {
            OrbiDeepCard(tone: .meal) {
                VStack(spacing: 0) {
                    OrbiCorners().frame(height: 96).overlay { OrbiFigureView(figure: figure).frame(width: 64, height: 64) }
                    FuelButton(title: String(localized: "orbi.photo.take", defaultValue: "Take a photo")) {
                        model.aim = OrbiAim(of: card.act.of ?? "meal", ref: card.ref)
                    }
                    .padding(.top, 16)
                    OrbiLink(title: String(localized: "orbi.photo.keep", defaultValue: "Keep my words"), wide: true) { model.leaveIt(card.ref) }
                }
            }
        }
    }

    private var figure: OrbiFigure {
        switch card.act.of {
        case "menu", "recipe": .sketch(.lines)
        case "supplement": .sketch(.pill)
        case "fridge": .art(.hob)
        default: .art(.cloud)
        }
    }
}

struct OrbiOpenCard: View {
    let page: String
    @Environment(AppRouter.self) private var router

    var body: some View {
        OrbiLink(title: String(localized: "orbi.open", defaultValue: "Open the page"), wide: true) { router.openOrbiPage(page) }
    }
}
