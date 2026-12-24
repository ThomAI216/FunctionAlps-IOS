import SwiftUI

/// The picture of the hour at the top of Home: it has no lower edge, it goes out into the ground along the shape of its clouds
/// (shader `livingMelt`). `extra`: how much taller than usual the words make the top.
struct LivingMountainView: View {
    let hour: Double
    let mountain: LivingMountain
    let width: CGFloat
    var extra: CGFloat = 0

    var body: some View {
        let sky = LivingSky.at(hour)
        let scale: CGFloat = mountain.scale(width: width, extra: extra)
        let height: CGFloat = mountain.frame.maxY * scale
        let image = FAMedia.image(mountain.photo, ext: "jpg")
        // Only clouds move here; the soft edge of the day stands still.
        LivingClock(interval: 1.0 / 8.0, calm: sky.clouds < 0.02, keeps: true) { time in
            picture(image, scale: scale, height: height)
                // One picture before the effect: it is given whatever is drawn, layer by layer, and makes each of them opaque.
                .compositingGroup()
                .colorEffect(melt(sky, time: time))
        }
        .frame(width: width, height: height)
        // Over the finished picture, never under the effect (24 December 2026: there it turned black).
        .overlay(alignment: .top) { shade }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func picture(_ image: UIImage?, scale: CGFloat, height: CGFloat) -> some View {
        Color(LivingSky.at(hour).middle)
            .frame(width: width, height: height)
            .overlay(alignment: .topLeading) {
                if let image {
                    Image(uiImage: image).resizable()
                        .frame(width: mountain.frame.width * scale, height: mountain.frame.height * scale)
                        .offset(x: mountain.frame.minX * scale, y: mountain.frame.minY * scale)
                }
            }
            .clipped()
    }

    /// One light shade behind the words, gone before the picture melts.
    private var shade: some View {
        let ink = Color(hex: mountain.shade)
        return LinearGradient(stops: [.init(color: ink.opacity(0.28), location: 0), .init(color: ink.opacity(0.28), location: 0.68), .init(color: ink.opacity(0), location: 1)],
                              startPoint: .top, endPoint: .bottom)
            .frame(width: width, height: 290 + extra)
    }

    private func melt(_ sky: LivingSky, time: Double) -> Shader {
        let unit: Double = LivingPlan.width / Double(width)
        let start: Double = (mountain.melt.lowerBound + Double(extra)) * unit, end: Double = (mountain.melt.upperBound + Double(extra)) * unit
        return ShaderLibrary.livingMelt(
            .float(Float(unit)), .float(Float(time)), .float2(Float(start), Float(end)), .float(Float(sky.clouds)),
            .float3(Float(sky.tint.r), Float(sky.tint.g), Float(sky.tint.b)), .float3(Float(sky.middle.r), Float(sky.middle.g), Float(sky.middle.b))
        )
    }
}
