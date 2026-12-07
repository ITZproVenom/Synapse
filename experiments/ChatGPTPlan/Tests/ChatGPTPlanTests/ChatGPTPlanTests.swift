import XCTest
@testable import ChatGPTPlan

final class ChatGPTPlanTests: XCTestCase {
    private let state = String(repeating: "s", count: 43)
    private let verifier = String(repeating: "v", count: 43)
    private let now = Date(timeIntervalSince1970: 1)

    private func attempt(returning: String? = nil) throws -> PlanAuthorization {
        try PlanAuthorization(port: 1455, state: state,
                              deadline: now.addingTimeInterval(60), returningClientID: returning)
    }

    private func callback(_ query: String, path: String = "/auth/callback") -> URL {
        URL(string: "http://127.0.0.1:1455\(path)?\(query)")!
    }

    func testDocumentedPublicClientRequest() throws {
        let url = try attempt().authorizationURL(hostID: UUID(), nonce: state, challenge: verifier)
        let parts = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
        let params = Dictionary(uniqueKeysWithValues: parts.queryItems!.map { ($0.name, $0.value!) })
        XCTAssertEqual(parts.host, "auth.openai.com")
        XCTAssertEqual(params["client_id"], "dynamic_agent_client")
        XCTAssertEqual(params["redirect_uri"], "http://127.0.0.1:1455/auth/callback")
        XCTAssertEqual(params["code_challenge_method"], "S256")
        XCTAssertNil(params["client_secret"])
    }

    func testSingleUseAndTokenFormEscaping() throws {
        var flow = try attempt()
        let url = callback("state=\(state)&code=a%2Bb%26x&client_id=oaiapp_fixture")
        let grant = try flow.accept(url, now: now)
        let request = try flow.tokenRequest(grant: grant, verifier: verifier)
        let body = String(decoding: try XCTUnwrap(request.httpBody), as: UTF8.self)
        XCTAssertTrue(body.contains("code=a%2Bb%26x"))
        XCTAssertTrue(body.contains("client_id=oaiapp_fixture"))
        XCTAssertFalse(body.contains("client_secret"))
        XCTAssertThrowsError(try flow.tokenRequest(grant: grant, verifier: verifier))
        XCTAssertThrowsError(try flow.accept(url, now: now))
    }

    func testRejectsWrongPathStateAndDuplicateFields() throws {
        var flow = try attempt()
        XCTAssertThrowsError(try flow.accept(callback("state=wrong&code=x"), now: now))
        XCTAssertThrowsError(try flow.accept(callback("state=\(state)&code=x", path: "/other"), now: now))
        XCTAssertThrowsError(try flow.accept(callback("state=\(state)&state=\(state)&code=x"), now: now))
    }

    func testRejectsMismatchedClientAndIdentityOnlyScope() throws {
        var flow = try attempt(returning: "oaiapp_original")
        XCTAssertThrowsError(try flow.accept(callback("state=\(state)&code=x&client_id=oaiapp_other"), now: now))
        XCTAssertThrowsError(try PlanAuthorization.requirePlanScope("openid profile"))
        XCTAssertNoThrow(try PlanAuthorization.requirePlanScope("openid chatgpt.tokens.use.direct"))
    }
}
