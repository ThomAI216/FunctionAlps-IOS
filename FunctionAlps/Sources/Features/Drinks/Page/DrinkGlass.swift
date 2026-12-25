import SwiftUI
import UIKit

/// The small glasses of the drinks page and the food card, made small once and kept: the pictures of the drinks screen are ten times as large.
@MainActor
@Observable
final class DrinkThumbs {
    static let shared = DrinkThumbs()
    private(set) var images: [String: UIImage] = [:]
    @ObservationIgnored private var reading: Set<String> = []
    /// Three days of glasses; then it starts again with what is on the screen.
    private static let most = 60

    func want(_ file: String) {
        guard images[file] == nil, reading.insert(file).inserted else { return }
        Task {
            let image = await Self.read(file)
            reading.remove(file)
            if images.count >= Self.most { images = [:] }
            if let image { images[file] = image }
        }
    }

    private nonisolated static func read(_ file: String) async -> UIImage? {
        guard let path = Bundle.main.path(forResource: file, ofType: "webp"), let image = UIImage(contentsOfFile: path), image.size.height > 0 else { return nil }
        let height: CGFloat = 400
        return await image.byPreparingThumbnail(ofSize: CGSize(width: image.size.width * height / image.size.height, height: height)) ?? image
    }
}

/// How large a drink's glass is drawn: all in one measure, so an espresso stays smaller than a beer.
struct DrinkGlassSize {
    let look: DrinkLooks.Look
    /// Points here for one point on the drinks screen. 0.172 is a glass of water of 40 points.
    let unit: CGFloat

    static let shelf: CGFloat = 0.172

    /// The tallest one may be, straw and all: a row on the shelf holds it.
    static let most: CGFloat = 262

    var vessel: CGFloat { min(CGFloat(look.height), Self.most / CGFloat(look.reach)) * unit }
    var picture: CGFloat { vessel / CGFloat(max(0.05, look.base - look.top)) }
    /// Straw and all.
    var height: CGFloat { vessel * CGFloat(look.reach) }
    var width: CGFloat { picture * CGFloat(look.half) * 2 * (look.handled ? 1.22 : 1) }
    /// A cup's handle stands out on the right: the middle of the two is not the middle of the cup.
    var aside: CGFloat { look.handled ? picture * CGFloat(look.half) * 0.22 : 0 }
}

/// One small glass, filled as it was drunk, its foot on the bottom edge.
struct DrinkGlass: View {
    let look: DrinkLooks.Look
    let place: Double
    var unit: CGFloat = DrinkGlassSize.shelf

    var body: some View {
        let size = DrinkGlassSize(look: look, unit: unit)
        let file = look.nearest(place)?.file ?? "", thumbs = DrinkThumbs.shared
        ZStack {
            if let image = thumbs.images[file] {
                Image(uiImage: image).resizable()
                    .frame(width: size.picture * CGFloat(look.aspect), height: size.picture)
                    .offset(x: -size.aside, y: size.picture * CGFloat(1 - look.base) + (size.height - size.picture) / 2)
                    .transition(.opacity)
            }
        }
        .frame(width: size.width, height: size.height)
        .animation(.easeOut(duration: 0.2), value: thumbs.images[file] != nil)
        .task(id: file) { if !file.isEmpty { thumbs.want(file) } }
        .accessibilityHidden(true)
    }
}

extension DrinksService {
    /// The look of a drink they had, and how full it stood.
    func glass(_ drink: Drink) -> (look: DrinkLooks.Look, place: Double)? {
        let looks = DrinkLooks.bundled
        guard let look = looks.look(key: drink.key.map { DrinkNaming.lookKey($0, name: drink.label) }, group: drink.key == nil ? nil : drink.kind) else { return nil }
        guard let kind = kind(drink.key) else { return (look, 0.55) }
        return (look, DrinkLevel(sizes: kind.sizes, ml: drink.ml).place(of: drink.ml))
    }

    func glass(_ button: DrinkButton) -> (look: DrinkLooks.Look, place: Double)? {
        DrinkLooks.bundled.look(key: DrinkNaming.lookKey(button.kind.key, name: button.label), group: button.kind.group).map { ($0, DrinkLevel(sizes: button.kind.sizes, ml: button.ml).place(of: button.ml)) }
    }

    /// The glass of a counter, as it usually stands.
    func glass(key: String?) -> (look: DrinkLooks.Look, place: Double)? {
        guard let look = DrinkLooks.bundled.look(key: key, group: kind(key)?.group) else { return nil }
        guard let kind = kind(key) else { return (look, 0.55) }
        return (look, DrinkLevel(sizes: kind.sizes).place(of: kind.usualMl))
    }
}

/// The inks of the two courses and of the water, and lighter ones where they are words: read on the deep ground of the page.
enum DrinkInk {
    static let water = Color(hex: 0xA9E6FF)
    static let caffeine = Color(hex: 0xFFC477)
    static let alcohol = Color(hex: 0xFF9DB0)
    static let waterWord = Color(hex: 0xDCF5FF)
    static let caffeineWord = Color(hex: 0xFFE6C2)
    static let alcoholWord = Color(hex: 0xFFDDE3)

    static func line(_ kind: DrinkTimeline.Kind) -> Color {
        switch kind {
        case .plain: water
        case .caffeine: caffeine
        case .alcohol: alcohol
        }
    }

    static func word(_ effect: DrinkTimeline.Effect) -> Color {
        switch effect {
        case .until: alcoholWord
        case .half: caffeineWord
        case .water: waterWord
        }
    }
}
