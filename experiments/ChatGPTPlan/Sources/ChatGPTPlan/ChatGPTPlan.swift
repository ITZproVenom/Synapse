import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Pure protocol core for the separately authorized ChatGPT plan provider.
/// The host must create cryptographically random state, nonce and PKCE verifier,
/// and validate the signed ID token and granted scopes before enabling inference.
public struct PlanAuthorization {
    public enum Failure: Error, Equatable {
        case configuration, expired, consumed, callback, denied, missingPlanScope
    }

    public struct Grant {
        fileprivate let code: String
        fileprivate let attemptID: UUID
        public let issuedClientID: String
    }

    private static let resource = "https://api.openai.com/v1"
    private static let initialClientID = "dynamic_agent_client"
    private static let planScope = "chatgpt.tokens.use.direct"
    private static let scopes = "openid profile email offline_access resource.invoke chatgpt.tokens.use.direct"
    private let attemptID = UUID()
    private let port: UInt16
    private let state: String
    private let deadline: Date
    private let savedClientID: String?
    private var used = false
    private var exchanged = false

    public init(port: UInt16, state: String, deadline: Date, returningClientID: String? = nil) throws {
        guard port > 0, state.utf8.count >= 32,
              returningClientID.map(Self.validClientID) ?? true else { throw Failure.configuration }
        self.port = port
        self.state = state
        self.deadline = deadline
        self.savedClientID = returningClientID
    }

    private var redirect: String { "http://127.0.0.1:\(port)/auth/callback" }

    public func authorizationURL(hostID: UUID, nonce: String, challenge: String) throws -> URL {
        guard nonce.utf8.count >= 32, challenge.utf8.count == 43,
              challenge.utf8.allSatisfy(Self.isBase64URL) else { throw Failure.configuration }
        var parts = URLComponents()
        parts.scheme = "https"
        parts.host = "auth.openai.com"
        parts.path = "/api/accounts/authorize"
        var pairs = [
            ("client_id", savedClientID ?? Self.initialClientID),
            ("ext_agent_host_id", "urn:uuid:\(hostID.uuidString.lowercased())"),
            ("response_type", "code"), ("redirect_uri", redirect),
            ("resource", Self.resource), ("scope", Self.scopes), ("state", state),
            ("nonce", nonce), ("code_challenge", challenge), ("code_challenge_method", "S256")
        ]
        if savedClientID == nil { pairs.append(("agent_name_hint", "Synapse")) }
        parts.queryItems = pairs.map { URLQueryItem(name: $0.0, value: $0.1) }
        guard let url = parts.url else { throw Failure.configuration }
        return url
    }

    public mutating func accept(_ callback: URL, now: Date = Date()) throws -> Grant {
        guard !used else { throw Failure.consumed }
        guard now < deadline else { throw Failure.expired }
        guard callback.absoluteString.utf8.count <= 8192,
              let parts = URLComponents(url: callback, resolvingAgainstBaseURL: false),
              parts.scheme == "http", parts.host == "127.0.0.1", parts.port == Int(port),
              parts.percentEncodedPath == "/auth/callback",
              parts.fragment == nil, parts.user == nil, parts.password == nil else {
            throw Failure.callback
        }
        var fields = [String: String]()
        for item in parts.queryItems ?? [] {
            guard fields[item.name] == nil, let value = item.value else { throw Failure.callback }
            fields[item.name] = value
        }
        guard fields["state"] == state else { throw Failure.callback }
        used = true
        if fields["error"] != nil { throw Failure.denied }
        guard let code = fields["code"], !code.isEmpty,
              let issued = fields["client_id"] ?? savedClientID, Self.validClientID(issued),
              savedClientID.map({ $0 == issued }) ?? true else { throw Failure.callback }
        return Grant(code: code, attemptID: attemptID, issuedClientID: issued)
    }

    public mutating func tokenRequest(grant: Grant, verifier: String) throws -> URLRequest {
        guard used, !exchanged, grant.attemptID == attemptID, (43...128).contains(verifier.utf8.count),
              verifier.utf8.allSatisfy(Self.isBase64URL) else { throw Failure.configuration }
        exchanged = true
        let form = [
            ("grant_type", "authorization_code"), ("client_id", grant.issuedClientID),
            ("code", grant.code), ("code_verifier", verifier),
            ("redirect_uri", redirect), ("resource", Self.resource)
        ].map { Self.formEncode($0.0) + "=" + Self.formEncode($0.1) }.joined(separator: "&")
        var request = URLRequest(url: URL(string: "https://auth.openai.com/api/accounts/oauth/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(form.utf8)
        request.timeoutInterval = 20
        return request
    }

    public static func requirePlanScope(_ granted: String) throws {
        guard granted.split(whereSeparator: \.isWhitespace).contains(Substring(planScope)) else {
            throw Failure.missingPlanScope
        }
    }

    private static func validClientID(_ value: String) -> Bool {
        value != initialClientID && !value.isEmpty && value.utf8.count <= 256 &&
        value.utf8.allSatisfy(isBase64URL)
    }

    private static func isBase64URL(_ byte: UInt8) -> Bool {
        (65...90).contains(byte) || (97...122).contains(byte) || (48...57).contains(byte) ||
        byte == 45 || byte == 95
    }

    private static func formEncode(_ value: String) -> String {
        value.utf8.map { byte in
            isBase64URL(byte) || byte == 46 || byte == 126
                ? String(UnicodeScalar(byte)) : String(format: "%%%02X", Int(byte))
        }.joined()
    }
}
