import Foundation
import Testing
@testable import FunctionAlps

/// The kitchen's wire format: what leaves the phone with a photo, the refusals, the basket and the own recipes.
@Suite("SupabaseBackend — kitchen")
struct KitchenBackendTests {
    private func make(_ transport: MockTransport) -> SupabaseBackend {
        let store = InMemorySessionStore(session: Fixtures.session(expiresAt: .distantFuture))
        let sessions = SessionManager(auth: SupabaseAuthClient(environment: Fixtures.environment, transport: transport), store: store)
        let requester = AuthorizedRequester(sessions: sessions, transport: transport)
        return SupabaseBackend(
            rest: PostgRESTClient(environment: Fixtures.environment, requester: requester),
            functions: EdgeFunctionClient(environment: Fixtures.environment, requester: requester),
            storage: StorageClient(environment: Fixtures.environment, requester: requester)
        )
    }

    private func body(_ request: HTTPRequest) throws -> [String: Any] {
        let data = try #require(request.body)
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test func aPhotoTravelsWithTheLanguageAndNothingElse() async throws {
        let transport = MockTransport()
        transport.enqueue(status: 200, json: #"{"items":[{"name":"milk","place":"fridge","sure":true}]}"#)
        let read = try await make(transport).readFridge(imagesBase64: ["QUJD"], locale: "fr")
        #expect(read.items.first?.name == "milk")
        let request = try #require(transport.requests.first)
        #expect(request.url.path.hasSuffix("/functions/v1/kitchen-photo"))
        let sent = try body(request)
        #expect(Set(sent.keys) == ["kind", "images_base64", "locale"])
        #expect(sent["kind"] as? String == "fridge")
        #expect(sent["images_base64"] as? [String] == ["QUJD"])
    }

    @Test(arguments: [true, false])
    func theSwitchIsAskedWithoutAPhoto(on: Bool) async throws {
        let transport = MockTransport()
        transport.enqueue(status: 200, json: #"{"on":\#(on)}"#)
        let answer = try await make(transport).kitchenPhotosOn()
        #expect(answer == on)
        let request = try #require(transport.requests.first)
        #expect(request.url.path.hasSuffix("/functions/v1/kitchen-photo"))
        #expect(try Set(body(request).keys) == ["kind"])
        #expect(try body(request)["kind"] as? String == "status")
    }

    @Test func aServerWithoutTheFunctionIsNotAYes() async throws {
        let transport = MockTransport()
        transport.enqueue(status: 404, json: #"{"message":"not found"}"#)
        let service = await FoodLifeService(backend: make(transport))
        await service.learnPhotos()
        #expect(await service.photosOn == nil)
        // It is asked again by the next page, and once it answered never again.
        transport.enqueue(status: 200, json: #"{"on":false}"#)
        await service.learnPhotos()
        await service.learnPhotos()
        #expect(await service.photosOn == false)
        #expect(transport.requests.count == 2)
    }

    private static func row(accepted: Bool) -> String {
        #"[{"consent_key":"kitchen_photo_ai","version":"v1","locale":"fr","title":"Photos","summary":null,"body_md":"x","content_hash":null,"accepted":\#(accepted),"decided":\#(accepted)}]"#
    }

    @Test func aTextThatIsNotPublishedKeepsTheButtonsAway() async throws {
        let transport = MockTransport()
        transport.enqueue(status: 200, json: #"{"on":true}"#)
        transport.enqueue(status: 200, json: "[]")
        let service = await FoodLifeService(backend: make(transport))
        await service.learnPhotos()
        #expect(await service.photosOn == false)
        #expect(transport.requests.last?.url.path.hasSuffix("/rest/v1/rpc/member_kitchen_photo_consent") == true)
    }

    @Test func onlyTheRecordedYesOpensThePhotos() async throws {
        let transport = MockTransport()
        transport.enqueue(status: 200, json: #"{"on":true}"#)
        transport.enqueue(status: 200, json: Self.row(accepted: false))
        let service = await FoodLifeService(backend: make(transport))
        await service.learnPhotos()
        #expect(await service.photosOn == true)
        await #expect(throws: KitchenPhotoError.choiceRequired) { try await service.readFridge([Data()]) }
        #expect(transport.requests.count == 2)
        // The privacy notice, the record, then the server's own word on it.
        transport.enqueue(status: 200, json: "[]")
        transport.enqueue(status: 200, json: "[]")
        transport.enqueue(status: 200, json: Self.row(accepted: true))
        try await service.choosePhotos(true)
        #expect(await service.photoAgreed)
        let recorded = try #require(transport.requests.first { $0.url.path.contains("record_consent") })
        #expect(String(decoding: try #require(recorded.body), as: UTF8.self).contains("kitchen_photo_ai"))
    }

    @Test(arguments: [
        (403, #"{"error":"consent_required"}"#, KitchenPhotoError.consentRequired), (403, #"{"error":"ai_off"}"#, .aiOff), (403, #"{"error":"choice_required"}"#, .choiceRequired),
        (422, #"{"error":"unreadable"}"#, .unreadable), (429, #"{"error":"daily_limit"}"#, .dailyLimit), (503, #"{"error":"unavailable"}"#, .closed),
    ])
    func refusalsAreNamed(status: Int, json: String, expected: KitchenPhotoError) async throws {
        let transport = MockTransport()
        transport.enqueue(status: status, json: json)
        await #expect(throws: expected) { try await make(transport).readRecipePhoto(imagesBase64: ["QUJD"], locale: "en") }
    }

    @Test func lookingAtTheBasketSendsNoPortions() async throws {
        let transport = MockTransport()
        transport.enqueue(status: 200, json: #"{"in_list":false}"#)
        transport.enqueue(status: 200, json: #"{"in_list":true,"portions":4,"at_home":3,"to_buy":2,"chf":8.4}"#)
        let backend = make(transport)
        #expect(try await backend.recipeBasket(id: "r1", portions: nil) == RecipeBasket(inList: false))
        #expect(try await backend.recipeBasket(id: "r1", portions: 4).chf == 8.4)
        #expect(transport.requests[0].url.path.hasSuffix("/rest/v1/rpc/member_grocery_recipe"))
        #expect(try Set(body(transport.requests[0]).keys) == ["p_recipe"])
        #expect(try body(transport.requests[1])["p_portions"] as? Double == 4)
    }

    @Test func onlyOwnRecipesAreListedAndDeleted() async throws {
        let transport = MockTransport()
        transport.enqueue(status: 200, json: #"[{"id":"r1","title":"Tart","servings":4,"cook_minutes":50}]"#)
        transport.enqueue(status: 204, json: "")
        let backend = make(transport)
        #expect(try await backend.ownRecipes().first?.cookMinutes == 50)
        try await backend.deleteOwnRecipe(id: "r1")
        for request in transport.requests { #expect(request.url.query?.contains("source_kind=eq.member") == true) }
        #expect(transport.requests.last?.method == .delete)
    }
}
