import ImageIO
import SwiftUI

/// All that one moment of the opening is drawn from.
struct OpeningPicture {
    let script: OpeningScript
    let since: Double
    let clock: Double
    /// Seconds since Home is being uncovered, nil before.
    let landed: Double?
    let centre: OpeningOrb
    let landing: OpeningDots.Landing?
    let cards: CGRect?
    let dark: Bool
    let grains: MountainGrains?
}

enum OpeningPainter {
    /// When the grains leave the orb, how long they take, and when the picture has taken their place.
    private static let mosaic = OpeningScript.Span(start: 0, length: 1.7)
    private static let mosaicGone = OpeningScript.Span(start: 1.55, length: 0.55)
    private static let outline = OpeningScript.Span(start: 1.25, length: 0.8)
    private static let outlineGone = OpeningScript.Span(start: 2.2, length: 0.45)

    static func paint(_ picture: OpeningPicture, in context: inout GraphicsContext, size: CGSize) {
        ground(picture, in: &context, size: size)
        if picture.script.style == .dots, let landed = picture.landed {
            mountain(picture, landed: landed, in: &context)
            if let cards = picture.cards {
                let share: Double = 1 - FineMath.smooth(outlineGone.part(landed))
                let from = OpeningOrb(x: 120 * Double(size.width) / 402, y: picture.landing?.orbi.y ?? picture.centre.y, side: 1)
                let tone: SignalRGB = picture.dark ? OpeningDots.white : SignalRGB(hex: 0x285A42)
                if share > 0 {
                    for mark in OpeningDots.outline(cards, floor: Double(size.height), from: from, time: landed, start: outline.start, length: outline.length) {
                        dot(mark.x, mark.y, mark.radius, tone, mark.alpha * share, in: &context)
                    }
                }
            }
        }
        orb(picture, in: &context, size: size)
    }

    /// The green, which opens around the orb and shows Home's own ground behind it.
    private static func ground(_ picture: OpeningPicture, in context: inout GraphicsContext, size: CGSize) {
        guard picture.script.style != .crossing else { return }
        let u: Double = picture.landed.map { picture.script.uncover.part($0) } ?? 0
        guard u < 1 else { return }
        let all = Path(CGRect(origin: .zero, size: size))
        let reach: Double = Double(size.height) * 0.78, spread: Double = FineMath.smooth(FineMath.clamp(picture.since / 0.8))
        let opens = picture.script.style == .dots
        let edge: Double = 420, radius: Double = opens ? 1.3 * (reach + edge) * OpeningDots.travel(u) + 60 * FineMath.clamp(u * 6) : 0
        let stops: [Gradient.Stop] = (0...16).map { i in
            let r: Double = Double(i) / 16 * reach
            // The glow comes up out of the flat green the system showed.
            let t: Double = FineMath.clamp(r / (reach * 0.62)), deep: SignalRGB = OpeningGround.flat.mixed(with: OpeningGround.rim, FineMath.clamp((r / reach - 0.62) / 0.38))
            let lit: SignalRGB = OpeningGround.flat.mixed(with: r < reach * 0.62 ? OpeningGround.glow.mixed(with: OpeningGround.flat, t) : deep, spread)
            let cover: Double = opens ? (u > 0 ? FineMath.smooth(FineMath.clamp((r - radius + edge) / edge)) : 1) : 1 - FineMath.smooth(u)
            return Gradient.Stop(color: Color(lit).opacity(cover), location: CGFloat(Double(i) / 16))
        }
        let middle = CGPoint(x: size.width * OpeningGround.middle.x, y: size.height * OpeningGround.middle.y)
        context.fill(all, with: .radialGradient(Gradient(stops: stops), center: middle, startRadius: 0, endRadius: CGFloat(reach)))
    }

    /// Grains of one tone and nearly one strength are one path: a hundred fills in place of two thousand.
    private static func mountain(_ picture: OpeningPicture, landed: Double, in context: inout GraphicsContext) {
        let share: Double = 1 - FineMath.smooth(mosaicGone.part(landed))
        guard share > 0, let grains = picture.grains else { return }
        let steps = 6
        var paths = [Path](repeating: Path(), count: grains.tones.count * (steps + 1))
        for grain in grains.grains {
            guard let seen = MountainGrains.seen(grain, from: picture.centre, time: landed - mosaic.start, length: mosaic.length) else { continue }
            let strength = Int((seen.alpha * Double(steps)).rounded())
            guard strength > 0 else { continue }
            paths[grain.tone * (steps + 1) + strength].addEllipse(in: box(seen.x, seen.y, seen.radius))
        }
        for (index, path) in paths.enumerated() where !path.isEmpty {
            let strength: Double = Double(index % (steps + 1)) / Double(steps)
            context.fill(path, with: .color(Color(grains.tones[index / (steps + 1)]).opacity(strength * share)))
        }
    }

    private static func orb(_ picture: OpeningPicture, in context: inout GraphicsContext, size: CGSize) {
        // Reduce Motion: one still orb that goes with the ground.
        let still = picture.script.style == .fade
        let share: Double = still ? 1 - (picture.landed.map { picture.script.uncover.part($0) } ?? 0) : 1
        let marks = OpeningDots.marks(since: still ? 1 : picture.since, clock: still ? 0 : picture.clock, gather: picture.script.gather, centre: picture.centre,
                                      landing: still ? nil : picture.landing, size: size)
        self.marks(marks, share: share, in: &context)
    }

    static func marks(_ marks: [OpeningMark], share: Double, in context: inout GraphicsContext) {
        for mark in marks {
            guard mark.soft else {
                dot(mark.x, mark.y, mark.radius, mark.tone, mark.alpha * share, in: &context)
                continue
            }
            for ring in 1...4 { dot(mark.x, mark.y, mark.radius * (0.55 + 0.22 * Double(ring)), mark.tone, mark.alpha * 0.27 * share, in: &context) }
        }
    }

    private static func dot(_ x: Double, _ y: Double, _ radius: Double, _ tone: SignalRGB, _ alpha: Double, in context: inout GraphicsContext) {
        guard alpha > 0.015, radius > 0 else { return }
        context.fill(Path(ellipseIn: box(x, y, radius)), with: .color(Color(tone).opacity(min(1, alpha))))
    }

    private static func box(_ x: Double, _ y: Double, _ radius: Double) -> CGRect { CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2) }
}

/// Reads Home's picture into its grains, away from the main thread.
enum MountainPicture {
    static func read(_ place: MountainGrains.Place) async -> MountainGrains? {
        await Task.detached(priority: .userInitiated) { grains(place) }.value
    }

    private nonisolated static func grains(_ place: MountainGrains.Place) -> MountainGrains? {
        guard let url = Bundle.main.url(forResource: place.mountain.photo, withExtension: "jpg"), let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let scale: CGFloat = place.mountain.scale(width: CGFloat(place.width), extra: CGFloat(place.extra)), frame = place.mountain.frame
        let width = Int(place.width), height = Int(place.mountain.melt.upperBound + place.extra)
        guard width > 0, height > 0 else { return nil }
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn: Bool = pixels.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            // This context counts from the foot of the picture.
            let tall: CGFloat = frame.height * scale
            context.draw(image, in: CGRect(x: frame.minX * scale, y: CGFloat(height) - frame.minY * scale - tall, width: frame.width * scale, height: tall))
            return true
        }
        return drawn ? MountainGrains.make(place, pixels: pixels, width: width, height: height) : nil
    }
}
