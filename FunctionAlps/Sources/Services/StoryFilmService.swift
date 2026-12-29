import Foundation

/// The page list of a page film: a small public file beside it. Fails soft: without it the film plays as one page.
struct StoryFilmService: Sendable {
    var fetch: @Sendable (URLRequest) async throws -> (Data, URLResponse) = { try await URLSession.shared.data(for: $0) }

    func pages(for film: URL) async -> StoryFilm? {
        var request = URLRequest(url: StoryFilm.sidecar(for: film))
        request.timeoutInterval = 6
        guard let (data, response) = try? await fetch(request),
              let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return nil }
        return try? JSONDecoder().decode(StoryFilm.self, from: data)
    }
}
