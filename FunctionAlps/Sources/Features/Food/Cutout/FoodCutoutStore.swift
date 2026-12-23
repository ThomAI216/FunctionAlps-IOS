import CoreImage
import CryptoKit
import UIKit
import Vision

/// One food, cut out of the member's own photo — or the round crop we settle for.
struct FoodCut: Sendable {
    let image: UIImage
    /// `.cutout` when the food came out along its own edge, `.roundCrop` when it did not.
    let level: FoodMarkLevel
}

/// The cut-outs of a meal, made once and kept.
///
/// Apple's subject lifting (Vision, iOS 17) does the cutting, on the phone: the photo, the crops and
/// the masks never leave it, and no network call is made. The work is real — one model pass per food —
/// so every result is written to Caches under a name built from the meal, the food and its box, and a
/// meal opened again shows its cut-outs at once.
///
/// No third-party package (CLAUDE.md rule 8): Vision + CoreImage + a folder in Caches.
actor FoodCutoutStore {
    static let shared = FoodCutoutStore()

    private let memory = NSCache<NSString, UIImage>()
    private let directory: URL
    private var running: [String: Task<FoodCut?, Never>] = [:]
    /// Building a CIContext is expensive and it is safe to share; one per store.
    private let ciContext = CIContext(options: nil)

    init() {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        directory = caches.appendingPathComponent("food-cutouts", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        memory.countLimit = 120
    }

    /// The cut-out for one food, from the cache when it is there, otherwise lifted now.
    ///
    /// `photo` is asked for ONLY on a miss, and only once per meal if the caller holds its own photo:
    /// the signed URL and the download belong to whoever owns the page, never to this store.
    func cut(key: String, box: FoodBox, photo: @Sendable () async -> UIImage?) async -> FoodCut? {
        let name = Self.fileStem(key: key, box: box)
        if let hit = cached(name) { return hit }
        if let shared = running[name] { return await shared.value }
        let context = ciContext
        let task = Task<FoodCut?, Never> {
            guard let image = await photo() else { return nil }
            return await Self.lift(photo: image, box: box, context: context)
        }
        running[name] = task
        let cut = await task.value
        running[name] = nil
        if let cut { store(cut, as: name) }
        return cut
    }

    /// What to show while the lift runs: the cut this meal already has, or the plain crop of the box.
    /// Cheap (one crop, no model), never written to the cache, and the same round shape as the answer,
    /// so the row is right from the first frame and never moves.
    func preview(key: String, box: FoodBox, photo: UIImage) -> FoodCut? {
        if let hit = cached(Self.fileStem(key: key, box: box)) { return hit }
        guard let whole = Self.upright(photo) else { return nil }
        let rect = box.rect(in: CGSize(width: whole.width, height: whole.height)).integral
        guard let crop = whole.cropping(to: rect) else { return nil }
        return FoodCut(image: UIImage(cgImage: crop), level: .roundCrop)
    }

    // MARK: The cache

    private func cached(_ name: String) -> FoodCut? {
        for level in [FoodMarkLevel.cutout, .roundCrop] {
            let memoryKey = "\(level.rawValue)|\(name)" as NSString
            if let hit = memory.object(forKey: memoryKey) { return FoodCut(image: hit, level: level) }
            let file = directory.appendingPathComponent("\(name).\(level.rawValue).png")
            guard let data = try? Data(contentsOf: file), let image = UIImage(data: data) else { continue }
            memory.setObject(image, forKey: memoryKey)
            return FoodCut(image: image, level: level)
        }
        return nil
    }

    private func store(_ cut: FoodCut, as name: String) {
        memory.setObject(cut.image, forKey: "\(cut.level.rawValue)|\(name)" as NSString)
        // PNG, because a cut-out is mostly transparent and JPEG has no alpha to keep.
        guard let data = cut.image.pngData() else { return }
        try? data.write(to: directory.appendingPathComponent("\(name).\(cut.level.rawValue).png"), options: .atomic)
    }

    /// The box is part of the name: a member who corrects a food gets a new box and a new cut, and the
    /// old file simply falls out of use.
    private static func fileStem(key: String, box: FoodBox) -> String {
        let seed = "\(key)|\(box.photoIndex)|\(box.x)|\(box.y)|\(box.width)|\(box.height)"
        return SHA256.hash(data: Data(seed.utf8)).prefix(10).map { String(format: "%02x", $0) }.joined()
    }

    // MARK: The lift

    /// Crop to the box, ask Vision for the subjects inside it, keep the one that looks like THIS food.
    /// Off the main actor and off any network. Never throws: every failure is a round crop.
    nonisolated static func lift(photo: UIImage, box: FoodBox, context: CIContext) async -> FoodCut? {
        await Task.detached(priority: .utility) { () -> FoodCut? in
            guard let whole = upright(photo) else { return nil }
            let size = CGSize(width: whole.width, height: whole.height)
            guard let plain = whole.cropping(to: box.rect(in: size).integral) else { return nil }
            let fallback = FoodCut(image: UIImage(cgImage: plain), level: .roundCrop)
            // The photo already cut this food: there is no edge of its own to follow.
            guard !box.touchesFrame() else { return fallback }
            guard let room = whole.cropping(to: box.padded(by: FoodCutout.padding).rect(in: size).integral) else { return fallback }
            guard let cut = subject(in: room, context: context) else { return fallback }
            return cut
        }.value
    }

    /// The stored photo is upright (it is re-encoded on the way out, `MealImage.jpeg`), but a photo
    /// that arrived another way may not be: redraw rather than cut the wrong rectangle out of it.
    private nonisolated static func upright(_ photo: UIImage) -> CGImage? {
        if photo.imageOrientation == .up, let cg = photo.cgImage { return cg }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let drawn = UIGraphicsImageRenderer(size: photo.size, format: format).image { _ in
            photo.draw(in: CGRect(origin: .zero, size: photo.size))
        }
        return drawn.cgImage
    }

    private nonisolated static func subject(in crop: CGImage, context: CIContext) -> FoodCut? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: crop, options: [:])
        guard (try? handler.perform([request])) != nil else { return nil }
        guard let observation = request.results?.first, !observation.allInstances.isEmpty else { return nil }

        let cropSize = CGSize(width: crop.width, height: crop.height)
        // Everything at once first — one food usually comes back as one subject. Then each subject on
        // its own, for the plate where two foods touch and Vision sees both.
        var sets: [IndexSet] = [observation.allInstances]
        if observation.allInstances.count > 1 {
            sets.append(contentsOf: observation.allInstances.prefix(FoodCutout.maxInstances).map { IndexSet(integer: $0) })
        }
        var images: [CGImage] = []
        var lifts: [FoodLift] = []
        for set in sets {
            guard let image = masked(set, observation: observation, handler: handler, context: context) else { continue }
            images.append(image)
            lifts.append(FoodLift(instances: set.count, subject: CGSize(width: image.width, height: image.height), crop: cropSize))
        }
        guard let pick = FoodCutout.best(of: lifts) else { return nil }
        return FoodCut(image: UIImage(cgImage: images[pick]), level: .cutout)
    }

    private nonisolated static func masked(
        _ set: IndexSet,
        observation: VNInstanceMaskObservation,
        handler: VNImageRequestHandler,
        context: CIContext
    ) -> CGImage? {
        guard let buffer = try? observation.generateMaskedImage(ofInstances: set, from: handler, croppedToInstancesExtent: true) else { return nil }
        let image = CIImage(cvPixelBuffer: buffer)
        return context.createCGImage(image, from: image.extent)
    }
}
