import Foundation

/// Where the living scenes' files are: public and read-only, under the library's folder of the project's public storage.
/// No sign-in and no key: `bank.json`, `topics.json`, `s/<id>-<fingerprint>.json` (a story with its pictures inside; the bank names it), `img/<id>-s.webp`.
struct LivingFiles: Sendable {
    let root: URL

    init(supabaseURL: URL) {
        var base = supabaseURL.absoluteString
        while base.hasSuffix("/") { base.removeLast() }
        root = URL(string: base + "/storage/v1/object/public/content-public/library/living/")!
    }

    /// A file from the bank's own folder. Nil when the name leads outside the living scenes.
    func url(_ path: String) -> URL? { resolve(path, from: root) }

    /// A file a scene names, relative to its folder ("bits.png", "../kit/x.webp").
    func url(_ path: String, scene id: String) -> URL? {
        guard let folder = resolve(id + "/", from: root) else { return nil }
        return resolve(path, from: folder)
    }

    private func resolve(_ path: String, from folder: URL) -> URL? {
        guard let url = URL(string: path, relativeTo: folder)?.absoluteURL.standardized,
              url.absoluteString.hasPrefix(root.absoluteString) else { return nil }
        return url
    }
}
