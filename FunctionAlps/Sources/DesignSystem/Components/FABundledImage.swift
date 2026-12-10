import SwiftUI
import UIKit

/// Loads brand media shipped as plain bundle files (WebP is decoded natively by
/// UIKit on iOS 14+, but asset catalogs do not accept it). Files live in
/// `Resources/Media/`; the Expo app is the source of these assets.
enum FAMedia {
    static func image(_ name: String, ext: String = "webp") -> UIImage? {
        guard let path = Bundle.main.path(forResource: name, ofType: ext) else { return nil }
        return UIImage(contentsOfFile: path)
    }
}

struct FABundledImage: View {
    let name: String
    var ext: String = "webp"
    var contentMode: ContentMode = .fit

    var body: some View {
        if let image = FAMedia.image(name, ext: ext) {
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: contentMode)
        } else {
            FABrandMark(size: 48)
        }
    }
}

/// The FunctionAlps logo: the orb above the serif wordmark and SWISS HEALTH, the lockup of the website and of
/// `Resources/Media/fa-logo.webp`, with the orb drawn live so it flows (still under Reduce Motion).
/// `height` is the whole lockup's height, as the Expo login's 200×96 logo was.
struct FALogo: View {
    var height: CGFloat = 96
    var body: some View {
        VStack(spacing: height * 0.04) {
            FAOrbMark(size: height * 0.58)
            Text(verbatim: "FunctionAlps")
                .font(FATypography.display(height * 0.21, relativeTo: .title))
                .foregroundStyle(FAColor.ink)
            Text(verbatim: "SWISS HEALTH")
                .font(.system(size: height * 0.075, weight: .regular, design: .serif))
                .tracking(height * 0.02)
                .foregroundStyle(Color(red: 0xAC / 255, green: 0x29 / 255, blue: 0x29 / 255))
        }
        .frame(height: height)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("FunctionAlps")
    }
}
