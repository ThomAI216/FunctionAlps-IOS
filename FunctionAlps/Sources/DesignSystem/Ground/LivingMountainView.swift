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
                .colorEffect(melt(sky, time: time))
        }
        .frame(width: width, height: height)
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
            .overlay(alignment: .topLeading) { shade }
            .clipped()
    }

    /// The picture stays clear (owner, 2026-12-24: a veil over all of it made the top of Home black): a breath of shade under the clock, and a soft patch behind the
    /// words and behind the ring, nowhere else.
    private var shade: some View {
        let ink = Color(hex: mountain.shade)
        let middle: CGFloat = 186 + extra / 2
        return ZStack(alignment: .topLeading) {
            LinearGradient(colors: [ink.opacity(0.22), ink.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 110)
            patch(ink.opacity(0.52)).frame(width: 520, height: 250 + extra).offset(x: 95 - 260, y: middle - 125 - extra / 2)
            patch(ink.opacity(0.4)).frame(width: 290, height: 290).offset(x: width - 78 - 145, y: middle - 145)
        }
        .frame(width: width, alignment: .topLeading)
    }

    private func patch(_ color: Color) -> some View {
        EllipticalGradient(stops: Self.soft.map { Gradient.Stop(color: color.opacity($0.1), location: $0.0) }, center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
    }

    /// Falls like a breath on glass: no edge to be seen.
    private static let soft: [(CGFloat, Double)] = [(0, 1), (0.2, 0.92), (0.4, 0.68), (0.6, 0.36), (0.8, 0.11), (1, 0)]

    private func melt(_ sky: LivingSky, time: Double) -> Shader {
        let unit: Double = LivingPlan.width / Double(width)
        let start: Double = (mountain.melt.lowerBound + Double(extra)) * unit, end: Double = (mountain.melt.upperBound + Double(extra)) * unit
        return ShaderLibrary.livingMelt(
            .float(Float(unit)), .float(Float(time)), .float2(Float(start), Float(end)), .float(Float(sky.clouds)),
            .float3(Float(sky.tint.r), Float(sky.tint.g), Float(sky.tint.b)), .float3(Float(sky.middle.r), Float(sky.middle.g), Float(sky.middle.b))
        )
    }
}
