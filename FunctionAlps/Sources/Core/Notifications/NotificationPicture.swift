import UIKit
import UserNotifications

/// The small picture beside a notification's words: Orbi alone, still, with nothing behind him (owner, 2026-12-31).
@MainActor
enum NotificationPicture {
    /// Seen on the banner's light glass and on its dark one.
    static let green = UIColor(red: 0x3F / 255, green: 0x8F / 255, blue: 0x63 / 255, alpha: 1)
    private static var drawn: Data?

    /// The system takes the file away, so each notification gets its own.
    static func attachment() -> UNNotificationAttachment? {
        guard let data = picture() else { return nil }
        let url = FileManager.default.temporaryDirectory.appending(path: "orbi-\(UUID().uuidString).png")
        do {
            try data.write(to: url)
            return try UNNotificationAttachment(identifier: "orbi", url: url)
        } catch {
            Log.data.error("notification picture: \(String(describing: error), privacy: .public)")
            try? FileManager.default.removeItem(at: url)
            return nil
        }
    }

    /// A PNG: a JPEG has no way to be empty around him.
    static func picture() -> Data? {
        if let drawn { return drawn }
        let side = 240.0
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let data = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).pngData { ctx in
            let scale = side / FAOrbMath.box
            for p in FAOrbMath.wave(t: FAOrbMath.t0) {
                let r = p.r * scale * 1.6
                green.withAlphaComponent(min(1, p.a * (1 - 0.4 * min(1, max(0, p.w))) * 1.2)).setFill()
                ctx.cgContext.fillEllipse(in: CGRect(x: side / 2 + p.x * scale - r, y: side / 2 + p.y * scale - r, width: r * 2, height: r * 2))
            }
        }
        drawn = data
        return data
    }
}
