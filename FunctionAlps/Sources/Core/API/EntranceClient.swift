import Foundation

/// Asks the server about an entrance code before there is an account: the publishable key only, no session.
struct EntranceClient: Sendable {
    let environment: AppEnvironment
    let transport: any HTTPTransport

    func check(_ code: String) async throws -> AccessCodeAnswer {
        struct Body: Encodable { let pCode: String }
        let request = try HTTPRequest.json(.post, environment.supabaseURL.appending(path: "rest/v1/rpc/app_code_check"), headers: [
            "apikey": environment.supabasePublishableKey, "Accept": "application/json", "Content-Profile": "public",
        ], body: Body(pCode: code))
        let response = try await transport.send(request)
        guard response.isSuccess else { throw AppError.fromStatus(response.status, body: response.body) }
        return try JSON.decode(AccessCodeAnswer.self, from: response.body)
    }
}
