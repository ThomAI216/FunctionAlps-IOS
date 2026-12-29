import CoreGraphics
import ImageIO
import UIKit

/// One small moving thing cut out of the atlas: its picture and, in atlas pixels, its size and centre.
struct LivingBit: Sendable {
    let image: CGImage
    let width, height, cx, cy: Double
}

/// A scene ready to draw: the drawing composed once, and the bits.
struct LivingPicture: Sendable {
    let base: CGImage
    let bits: [String: LivingBit]
    /// The pictures of the parts that light up, by the name the scene uses.
    let tints: [String: CGImage]
    /// Atlas pixels per unit of the drawing.
    let bitScale: Double
}

/// Composes a scene's drawing: each part placed, then the words. Called off the main thread.
enum LivingComposer {
    /// The longest side of the composed picture, in pixels.
    static let longest = 3000.0

    /// `files`: the bytes by the names the scene uses (`image`, each part's `src`). Nil when a picture is missing or unreadable.
    static func compose(_ scene: LivingScene, files: [String: Data], atlas: Data?, language: AppLanguage) -> LivingPicture? {
        let base: CGImage?
        if scene.parts.isEmpty {
            base = scene.image.flatMap { files[$0] }.flatMap { downsample($0, maxPixel: Int(longest)) }
        } else {
            base = draw(scene, files: files, language: language)
        }
        guard let base else { return nil }
        var bits: [String: LivingBit] = [:]
        if let meta = scene.bits {
            guard let atlas, let sheet = UIImage(data: atlas)?.cgImage else { return nil }
            for (name, a) in meta.at where a.count == 6 {
                guard let cut = sheet.cropping(to: CGRect(x: a[0], y: a[1], width: a[2], height: a[3])) else { continue }
                bits[name] = LivingBit(image: cut, width: a[2], height: a[3], cx: a[4], cy: a[5])
            }
        }
        var tints: [String: CGImage] = [:]
        for case .area(let l) in scene.life where tints[l.src] == nil {
            tints[l.src] = files[l.src].flatMap { downsample($0, maxPixel: 1400) }
        }
        return LivingPicture(base: base, bits: bits, tints: tints, bitScale: max(0.1, scene.bits?.scale ?? 1))
    }

    private static func downsample(_ data: Data, maxPixel: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    private static func draw(_ scene: LivingScene, files: [String: Data], language: AppLanguage) -> CGImage? {
        var pictures: [String: UIImage] = [:]
        for part in scene.parts where pictures[part.src] == nil {
            guard let data = files[part.src], let image = UIImage(data: data), image.size.width > 0 else { return nil }
            pictures[part.src] = image
        }
        let w = Double(scene.size.width), h = Double(scene.size.height)
        let k = min(2.5, longest / max(w, h))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: (w * k).rounded(), height: (h * k).rounded()), format: format)
        let image = renderer.image { context in
            let g = context.cgContext
            color("#fefefd").setFill()
            g.fill(CGRect(x: 0, y: 0, width: w * k + 1, height: h * k + 1))
            g.scaleBy(x: k, y: k)
            g.interpolationQuality = .high
            for part in scene.parts {
                guard let picture = pictures[part.src] else { continue }
                let width = part.w
                let height = part.h ?? width * Double(picture.size.height / picture.size.width)
                g.saveGState()
                g.translateBy(x: part.at.x, y: part.at.y)
                g.rotate(by: part.turn ?? 0)
                g.scaleBy(x: part.flip?.on == true ? -1 : 1, y: 1)
                picture.draw(in: CGRect(x: -width / 2, y: -height / 2, width: width, height: height), blendMode: .normal, alpha: part.alpha ?? 1)
                g.restoreGState()
            }
            for word in scene.words { write(word, language: language) }
        }
        return image.cgImage
    }

    /// As the web canvas writes it: `at` is the top of the letters, left, centre or right.
    private static func write(_ word: LivingScene.Word, language: AppLanguage) {
        let px = word.px ?? 16
        let bold = word.bold?.on == true
        let font = UIFont(name: bold ? FATypography.sansSemiboldFace : FATypography.sansFace, size: px)
            ?? UIFont.systemFont(ofSize: px, weight: bold ? .semibold : .regular)
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color(word.col ?? "#142050")]
        // The canvas' "top" is the top of the em square, a little under the top of the line.
        let lift = Double(font.ascender) - px * Double(font.ascender / (font.ascender - font.descender))
        for (i, line) in word.say.value(language).components(separatedBy: "\n").enumerated() {
            let text = line as NSString
            let width = Double(text.size(withAttributes: attributes).width)
            let shift: Double = word.align == "center" ? width / 2 : word.align == "right" ? width : 0
            text.draw(at: CGPoint(x: Double(word.at.x) - shift, y: Double(word.at.y) + Double(i) * px * 1.3 - lift), withAttributes: attributes)
        }
    }

    /// `#rrggbb` from the scene's files.
    static func hex(_ string: String) -> UInt32 {
        UInt32(string.dropFirst().prefix(6), radix: 16) ?? 0x142050
    }

    private static func color(_ string: String) -> UIColor {
        let v = hex(string)
        return UIColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }
}
