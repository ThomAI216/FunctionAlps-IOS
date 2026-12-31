import UIKit
import UserNotifications

/// The small picture beside a notification's words: Orbi, still, on the sky of its hour, as on the widgets.
@MainActor
enum NotificationPicture {
    private static var drawn: [OrbiGround: Data] = [:]

    static func ground(at date: Date, calendar: Calendar = .current) -> OrbiGround {
        OrbiGround.at(calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date))
    }

    /// The system takes the file away, so each notification gets its own.
    static func attachment(at date: Date) -> UNNotificationAttachment? {
        guard let data = picture(ground(at: date)) else { return nil }
        let url = FileManager.default.temporaryDirectory.appending(path: "orbi-\(UUID().uuidString).jpg")
        do {
            try data.write(to: url)
            return try UNNotificationAttachment(identifier: "orbi", url: url)
        } catch {
            try? FileManager.default.removeItem(at: url)
            return nil
        }
    }

    static func picture(_ ground: OrbiGround) -> Data? {
        if let done = drawn[ground] { return done }
        guard let sky = UIImage(named: ground.picture) else { return nil }
        let side: CGFloat = 240
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let hex = ground.orb
        let ink = UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { ctx in
            let k = max(side / sky.size.width, side / sky.size.height)
            let size = CGSize(width: sky.size.width * k, height: sky.size.height * k)
            sky.draw(in: CGRect(x: (side - size.width) / 2, y: (side - size.height) / 2, width: size.width, height: size.height))
            let scale = Double(side) * 0.92 / FAOrbMath.box
            for p in FAOrbMath.wave(t: FAOrbMath.t0) {
                let r = p.r * scale * 1.6
                ink.withAlphaComponent(min(1, p.a * (1 - 0.4 * min(1, max(0, p.w))) * 1.2)).setFill()
                ctx.cgContext.fillEllipse(in: CGRect(x: Double(side) / 2 + p.x * scale - r, y: Double(side) / 2 + p.y * scale - r, width: r * 2, height: r * 2))
            }
        }
        let data = image.jpegData(compressionQuality: 0.85)
        drawn[ground] = data
        return data
    }
}
