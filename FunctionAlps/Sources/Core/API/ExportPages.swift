import Foundation

/// Reads a table page by page and joins the pages into one JSON array, rows untouched.
enum ExportPages {
    static let size = 1000

    static func joined(size: Int = size, page: (_ offset: Int, _ limit: Int) async throws -> Data) async throws -> Data {
        var parts: [String] = []
        var offset = 0
        while true {
            let data = try await page(offset, size)
            guard let rows = try JSONSerialization.jsonObject(with: data) as? [Any] else { throw AppError.server(status: 200) }
            let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            if !rows.isEmpty { parts.append(String(text.dropFirst().dropLast())) }
            guard rows.count == size else { break }
            offset += size
        }
        return Data("[\(parts.joined(separator: ","))]".utf8)
    }
}
