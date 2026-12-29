import Foundation

/// The living scenes' reads. Public files, kept by the system's own HTTP cache (the atlas and its scene change together, so
/// nothing is kept past what the server allows). The shelf fails soft: until the files are published, it stays hidden.
struct LivingService: Sendable {
    let files: LivingFiles
    var fetch: @Sendable (URLRequest) async throws -> (Data, URLResponse) = { try await URLSession.shared.data(for: $0) }

    /// The live drawings, in the bank's order.
    func bank() async throws -> [LivingBankEntry] {
        let rows = try await json([LivingLossy<LivingBankEntry>].self, at: files.url("bank.json"))
        return rows.compactMap(\.value).filter(\.isLive)
    }

    /// For the Library home: nothing when the bank cannot be read.
    func shelf() async -> [LivingBankEntry] { (try? await bank()) ?? [] }

    func topics() async throws -> LivingTopics { try await json(LivingTopics.self, at: files.url("topics.json")) }

    /// One file a story: its pictures travel inside it (`pack.py`). The bank says which; a story it does not name is not there.
    func scene(_ id: String, in bank: [LivingBankEntry]) async throws -> LivingScene {
        guard let pack = bank.first(where: { $0.id == id })?.pack else { throw AppError.notFound }
        return try await json(LivingScene.self, at: files.url(pack))
    }

    /// A scene's pictures by the names it uses, and its atlas.
    func pictures(of scene: LivingScene) async throws -> (files: [String: Data], atlas: Data?) {
        var names = Set(scene.parts.isEmpty ? [scene.image].compactMap { $0 } : scene.parts.map(\.src))
        for case .area(let l) in scene.life { names.insert(l.src) }
        let loaded = try await withThrowingTaskGroup(of: (String, Data).self) { group in
            for name in names {
                group.addTask {
                    let bytes = try await picture(name, scene: scene.id)
                    return (name, bytes)
                }
            }
            var all: [String: Data] = [:]
            for try await (name, bytes) in group { all[name] = bytes }
            return all
        }
        var atlas: Data?
        if let bits = scene.bits { atlas = try await picture(bits.src, scene: scene.id) }
        return (loaded, atlas)
    }

    /// A picture written into the scene's file (`data:image/…;base64,…`), or a file of its own.
    private func picture(_ name: String, scene id: String) async throws -> Data {
        guard name.hasPrefix("data:") else { return try await data(files.url(name, scene: id)) }
        guard let comma = name.firstIndex(of: ","), let bytes = Data(base64Encoded: String(name[name.index(after: comma)...])) else {
            throw AppError.decoding(detail: "a picture inside \(id)")
        }
        return bytes
    }

    func thumbURL(_ entry: LivingBankEntry) -> URL? { entry.thumb.flatMap { files.url($0) } }

    private func json<T: Decodable>(_ type: T.Type, at url: URL?) async throws -> T {
        let bytes = try await data(url)
        do {
            return try JSONDecoder().decode(type, from: bytes)
        } catch {
            throw AppError.decoding(detail: String(describing: error))
        }
    }

    private func data(_ url: URL?) async throws -> Data {
        guard let url else { throw AppError.notFound }
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        let answer: (Data, URLResponse)
        do {
            answer = try await fetch(request)
        } catch let error as URLError where error.code == .notConnectedToInternet {
            throw AppError.offline
        } catch {
            throw AppError.network(detail: error.localizedDescription)
        }
        guard let http = answer.1 as? HTTPURLResponse else { throw AppError.network(detail: "no response") }
        // Public storage answers 400 for a file that is not there.
        guard (200..<300).contains(http.statusCode) else {
            throw http.statusCode == 400 || http.statusCode == 404 ? AppError.notFound : AppError.fromStatus(http.statusCode, body: answer.0)
        }
        return answer.0
    }
}
