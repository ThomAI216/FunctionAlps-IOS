import CoreGraphics
import Foundation

/// One of our upright films made of pages (Thomas, 2026-12-29: "click and pass, like an animated carousel"). The film's
/// name ends in `-feed-<something>.mp4`; beside it a `.json` of the same name says where each page starts.
struct StoryFilm: Sendable, Equatable, Decodable {
    /// Where each page starts, in seconds. Never empty; the first is 0.
    let pages: [Double]
    /// The film's length; 0 while unknown.
    let seconds: Double
    let title: String?

    init(pages: [Double], seconds: Double, title: String? = nil) {
        let length = seconds.isFinite && seconds > 0 ? seconds : 0
        var starts = Set(pages.filter { $0.isFinite && $0 >= 0 && $0 < length })
        starts.insert(0)
        self.pages = starts.sorted()
        self.seconds = length
        self.title = title
    }

    private enum CodingKeys: String, CodingKey { case pages, seconds, title }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(pages: try c.decodeIfPresent([Double].self, forKey: .pages) ?? [],
                  seconds: try c.decodeIfPresent(Double.self, forKey: .seconds) ?? 0,
                  title: try c.decodeIfPresent(String.self, forKey: .title))
    }

    /// The whole film as one page: the sidecar did not come.
    static func single(seconds: Double) -> StoryFilm { StoryFilm(pages: [], seconds: seconds) }

    var lastPage: Int { pages.count - 1 }

    /// The page on screen at this moment. A seek may land a hair before the page's start.
    func page(at time: Double) -> Int { pages.lastIndex { $0 <= time + 0.001 } ?? 0 }

    func start(of page: Int) -> Double { pages[min(max(0, page), lastPage)] }

    func end(of page: Int) -> Double { page >= lastPage ? seconds : pages[max(0, page + 1)] }

    /// How far this page has played, 0...1.
    func progress(page: Int, at time: Double) -> Double {
        let from = start(of: page), length = end(of: page) - from
        guard length > 0 else { return 0 }
        return min(1, max(0, (time - from) / length))
    }

    static func isStory(_ url: URL) -> Bool {
        let name = url.lastPathComponent.lowercased()
        guard name.hasSuffix(".mp4"), let mark = name.dropLast(4).range(of: "-feed-", options: .backwards) else { return false }
        return mark.upperBound < name.dropLast(4).endIndex
    }

    static func sidecar(for url: URL) -> URL {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.percentEncodedPath.lowercased().hasSuffix(".mp4") else { return url }
        parts.percentEncodedPath = String(parts.percentEncodedPath.dropLast(4)) + ".json"
        return parts.url ?? url
    }

    /// An upright film fills the screen only when that cuts at most 6% off a side; otherwise the whole picture shows.
    static func fills(_ size: CGSize) -> Bool {
        guard size.width > 0, size.height > 0 else { return false }
        let ratio = (size.width / size.height) / (9.0 / 16.0)
        return (1 - min(ratio, 1 / ratio)) / 2 <= 0.06
    }
}

/// What one finger on the film asked for.
enum StoryTouch: Equatable, Sendable {
    case next, previous, close, nothing

    static func read(startX: CGFloat, width: CGFloat, moved: CGSize, held: Bool) -> StoryTouch {
        let across = abs(moved.width), down = abs(moved.height)
        if moved.height > 90, down > across { return .close }
        if held { return .nothing }
        if across > 50, across > down { return moved.width < 0 ? .next : .previous }
        if across < 12, down < 12 { return startX < width / 3 ? .previous : .next }
        return .nothing
    }
}
