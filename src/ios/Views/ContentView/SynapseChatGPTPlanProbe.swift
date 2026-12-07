import SwiftUI
import SafariServices
import Network
import CryptoKit
import Security
import ChatGPTPlan

struct SynapseChatGPTPlanProbe: View {
    @StateObject private var flow = PlanProbeController()
    @AppStorage("synapse.chatGPTPlan.hostID") private var hostID = ""
    @State private var creditsOff = false

    var body: some View {
        Form {
            Section("ChatGPT subscription") {
                Text("Separate from the OpenAI API-key provider. This preview holds the sign-in in memory only.")
                Button("Continue with ChatGPT") {
                    let id = UUID(uuidString: hostID) ?? UUID()
                    hostID = id.uuidString
                    flow.start(host: id)
                }
                .disabled(flow.busy)
                if flow.signedIn {
                    Button("Disconnect", role: .destructive) {
                        flow.reset()
                        creditsOff = false
                    }
                    .disabled(flow.busy)
                }
                Text(flow.status)
            }
            if flow.signedIn {
                Section("Connection test") {
                    Toggle("I’ve disabled credits for apps in ChatGPT Settings → Usage", isOn: $creditsOff)
                    Button("Send one test message") { flow.testReply() }
                        .disabled(!creditsOff || flow.busy)
                    if !flow.reply.isEmpty { Text(flow.reply).textSelection(.enabled) }
                }
            }
        }
        .navigationTitle("ChatGPT Plan")
        .sheet(item: $flow.browser, onDismiss: { flow.browserDismissed() }) { target in
            PlanProbeBrowser(url: target.url).ignoresSafeArea()
        }
        .onDisappear { flow.reset() }
    }
}

private struct PlanProbeBrowser: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController { SFSafariViewController(url: url) }
    func updateUIViewController(_ view: SFSafariViewController, context: Context) {}
}

@MainActor private final class PlanProbeController: ObservableObject {
    struct Page: Identifiable { let id = UUID(); let url: URL }
    @Published var browser: Page?
    @Published private(set) var status = "Not connected"
    @Published private(set) var busy = false
    @Published private(set) var signedIn = false
    @Published private(set) var reply = ""
    private var id = UUID()
    private var listener: PlanLoopback?
    private var pending: PlanAuthorization?
    private var nonce = ""
    private var verifier = ""
    private var accessToken: String?
    private var expiresAt: Date?
    private var work: Task<Void, Never>?
    private var deadline: Task<Void, Never>?
    private let transport = URLSession(configuration: .ephemeral,
                                       delegate: PlanNoRedirect(), delegateQueue: nil)

    func start(host: UUID) {
        reset()
        let attemptID = id
        do {
            verifier = try Self.randomString()
            nonce = try Self.randomString()
            let state = try Self.randomString()
            let challenge = Self.base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
            let expiry = Date().addingTimeInterval(240)
            busy = true
            status = "Preparing the sign-in browser…"
            let server = try PlanLoopback()
            listener = server
            server.start(onReady: { [weak self] port in
                Task { @MainActor [weak self] in
                    guard let self, self.id == attemptID else { return }
                    do {
                        let attempt = try PlanAuthorization(port: port, state: state, deadline: expiry)
                        self.pending = attempt
                        self.browser = Page(url: try attempt.authorizationURL(hostID: host, nonce: self.nonce, challenge: challenge))
                        self.status = "Waiting for ChatGPT approval…"
                    } catch { self.fail("Couldn’t prepare ChatGPT sign-in.") }
                }
            }, onRequest: { [weak self] path, port in
                Task { @MainActor [weak self] in self?.receive(path: path, port: port, attemptID: attemptID) }
            }, onFailure: { [weak self] in
                Task { @MainActor [weak self] in
                    guard self?.id == attemptID, self?.busy == true else { return }
                    self?.fail("Couldn’t start an iPhone loopback listener.")
                }
            })
            deadline = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 240_000_000_000)
                guard !Task.isCancelled, self?.id == attemptID else { return }
                self?.fail("Sign-in timed out. Start a fresh attempt.")
            }
        } catch { fail("Couldn’t start a secure sign-in attempt.") }
    }

    func browserDismissed() {
        if pending != nil { fail("Sign-in cancelled.") }
    }

    private func receive(path: String, port: UInt16, attemptID: UUID) {
        guard id == attemptID, var attempt = pending,
              let url = URL(string: "http://127.0.0.1:\(port)\(path)") else { return }
        let grant: PlanAuthorization.Grant
        do { grant = try attempt.accept(url) }
        catch PlanAuthorization.Failure.denied {
            fail("ChatGPT plan access wasn’t approved.")
            return
        } catch { return }
        pending = nil
        listener?.stop()
        listener = nil
        browser = nil
        status = "Verifying sign-in…"
        let expectedNonce = nonce
        do {
            let request = try attempt.tokenRequest(grant: grant, verifier: verifier)
            nonce = ""
            verifier = ""
            work = Task { [weak self] in
                guard let self else { return }
                do {
                    let started = Date()
                    let token = try JSONDecoder().decode(PlanTokens.self, from: await self.fetch(request))
                    try PlanAuthorization.requirePlanScope(token.scope)
                    guard token.token_type.lowercased() == "bearer",
                          token.expires_in > 0 && token.expires_in <= 86_400,
                          !token.access_token.isEmpty else { throw PlanProbeError.invalid }
                    let keys = try await self.fetch(URLRequest(url: URL(string: "https://auth.openai.com/.well-known/jwks.json")!))
                    try PlanIDToken.verify(token.id_token, keys: keys, client: grant.issuedClientID, nonce: expectedNonce)
                    guard self.id == attemptID, !Task.isCancelled else { return }
                    self.deadline?.cancel()
                    self.accessToken = token.access_token
                    self.expiresAt = started.addingTimeInterval(TimeInterval(token.expires_in))
                    self.signedIn = true
                    self.busy = false
                    self.status = "Signed in. No model request sent."
                } catch {
                    guard self.id == attemptID, !Task.isCancelled else { return }
                    self.fail("Couldn’t verify an eligible ChatGPT plan session.")
                }
            }
        } catch { fail("The authorization callback couldn’t be exchanged.") }
    }

    func testReply() {
        guard !busy, let accessToken, let expiresAt, expiresAt > Date() else {
            fail("ChatGPT session expired. Sign in again.")
            return
        }
        let attemptID = id
        busy = true
        reply = ""
        status = "Looking up models on this plan…"
        work = Task { [weak self] in
            guard let self else { return }
            do {
                var modelRequest = URLRequest(url: URL(string: "https://api.openai.com/v1/models")!)
                modelRequest.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
                let models = try JSONDecoder().decode(PlanModels.self, from: await self.fetch(modelRequest))
                guard let model = models.models.first(where: { $0.visibility == "list" && !$0.slug.isEmpty }) else {
                    throw PlanProbeError.invalid
                }
                try Task.checkCancellation()
                var req = URLRequest(url: URL(string: "https://api.openai.com/v1/responses")!)
                req.httpMethod = "POST"
                req.timeoutInterval = 60
                req.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
                req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                req.httpBody = try JSONSerialization.data(withJSONObject: [
                    "model": model.slug, "store": false, "stream": true,
                    "input": [["role": "user", "content": "Reply with exactly: Synapse connected."]]
                ])
                let (bytes, response) = try await self.transport.bytes(for: req)
                try Self.requireSuccess(response)
                var output = ""
                var done = false
                for try await line in bytes.lines {
                    try Task.checkCancellation()
                    guard line.hasPrefix("data: ") else { continue }
                    guard let event = try JSONSerialization.jsonObject(with: Data(line.dropFirst(6).utf8)) as? [String: Any] else { continue }
                    switch event["type"] as? String {
                    case "response.output_text.delta":
                        if let delta = event["delta"] as? String, output.utf8.count + delta.utf8.count <= 2048 { output += delta }
                    case "response.completed": done = true
                    case "response.failed", "response.incomplete", "error": throw PlanProbeError.invalid
                    default: break
                    }
                    if done { break }
                }
                guard done, !output.isEmpty else { throw PlanProbeError.invalid }
                guard self.id == attemptID, !Task.isCancelled else { return }
                self.reply = output
                self.status = "Verified a reply from \(model.slug)."
                self.busy = false
            } catch {
                guard self.id == attemptID, !Task.isCancelled else { return }
                self.status = (error as? PlanProbeError) == .limited
                    ? "ChatGPT plan usage unavailable or rate-limited. No fallback was used."
                    : "The test reply didn’t complete. No fallback was used."
                self.busy = false
            }
        }
    }

    func reset() {
        id = UUID()
        deadline?.cancel()
        work?.cancel()
        listener?.stop()
        listener = nil
        pending = nil
        browser = nil
        accessToken = nil
        expiresAt = nil
        verifier = ""
        nonce = ""
        reply = ""
        signedIn = false
        busy = false
        status = "Not connected"
    }

    private func fail(_ message: String) {
        reset()
        status = message
    }

    private func fetch(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await transport.data(for: request)
        try Self.requireSuccess(response)
        guard data.count <= 1_048_576 else { throw PlanProbeError.invalid }
        return data
    }

    private static func requireSuccess(_ response: URLResponse) throws {
        guard let response = response as? HTTPURLResponse else { throw PlanProbeError.invalid }
        if [402, 429].contains(response.statusCode) { throw PlanProbeError.limited }
        guard (200..<300).contains(response.statusCode) else { throw PlanProbeError.invalid }
    }

    private static func randomString() throws -> String {
        var data = Data(count: 32)
        let result = data.withUnsafeMutableBytes { bytes in
            SecRandomCopyBytes(kSecRandomDefault, bytes.count, bytes.baseAddress!)
        }
        guard result == errSecSuccess else { throw PlanProbeError.invalid }
        return base64URL(data)
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}

private enum PlanProbeError: Error, Equatable { case invalid, limited }

private struct PlanTokens: Decodable {
    let access_token, token_type, id_token, scope: String
    let expires_in: Int
}

private struct PlanModels: Decodable {
    struct Model: Decodable { let slug, visibility: String }
    let models: [Model]
}

private final class PlanNoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

private final class PlanLoopback {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "synapse.siwc.loopback")
    init() throws {
        let params = NWParameters.tcp
        params.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: params)
    }

    func start(onReady: @escaping (UInt16) -> Void,
               onRequest: @escaping (String, UInt16) -> Void, onFailure: @escaping () -> Void) {
        listener.stateUpdateHandler = { [weak self] state in
            if case .ready = state, let port = self?.listener.port?.rawValue { onReady(port) }
            if case .failed = state { onFailure() }
        }
        listener.newConnectionHandler = { [weak self] connection in
            guard let self, let port = self.listener.port?.rawValue else { connection.cancel(); return }
            connection.start(queue: self.queue)
            self.queue.asyncAfter(deadline: .now() + 4) { connection.cancel() }
            self.read(connection, buffer: Data(), port: port, onRequest: onRequest)
        }
        listener.start(queue: queue)
    }

    private func read(_ connection: NWConnection, buffer: Data, port: UInt16,
                      onRequest: @escaping (String, UInt16) -> Void) {
        let remaining = 8192 - buffer.count
        guard remaining > 0 else { connection.cancel(); return }
        connection.receive(minimumIncompleteLength: 1, maximumLength: remaining) { [weak self] data, _, ended, error in
            guard let self, error == nil, let data else { connection.cancel(); return }
            var combined = buffer
            combined.append(data)
            let raw = String(decoding: combined, as: UTF8.self)
            guard let end = raw.range(of: "\r\n\r\n"), let line = String(raw[..<end.lowerBound]).components(separatedBy: "\r\n").first else {
                if ended { connection.cancel() }
                else { self.read(connection, buffer: combined, port: port, onRequest: onRequest) }
                return
            }
            let components = line.split(separator: " ")
            guard components.count == 3, components[0] == "GET",
                  components[1].hasPrefix("/auth/callback?") else { connection.cancel(); return }
            let body = "Return to Synapse to see whether sign-in succeeded."
            let reply = "HTTP/1.1 200 OK\r\nContent-Type: text/plain; charset=utf-8\r\nCache-Control: no-store\r\nReferrer-Policy: no-referrer\r\nConnection: close\r\nContent-Length: \(body.utf8.count)\r\n\r\n\(body)"
            connection.send(content: Data(reply.utf8), completion: .contentProcessed { _ in
                onRequest(String(components[1]), port)
                connection.cancel()
            })
        }
    }

    func stop() { listener.cancel() }
}

private enum PlanIDToken {
    struct Header: Decodable { let alg, kid: String }
    struct Claims: Decodable {
        let iss, sub, nonce: String
        let exp: Double
        let aud: String
        init(from decoder: Decoder) throws {
            let parts = try decoder.container(keyedBy: CodingKeys.self)
            iss = try parts.decode(String.self, forKey: .iss)
            sub = try parts.decode(String.self, forKey: .sub)
            nonce = try parts.decode(String.self, forKey: .nonce)
            exp = try parts.decode(Double.self, forKey: .exp)
            if let single = try? parts.decode(String.self, forKey: .aud) { aud = single }
            else {
                let list = try parts.decode([String].self, forKey: .aud)
                guard list.count == 1 else { throw PlanProbeError.invalid }
                aud = list[0]
            }
        }
        enum CodingKeys: String, CodingKey { case iss, sub, nonce, exp, aud }
    }
    struct JWK: Decodable { let kty, kid, n, e: String; let alg, use: String? }
    struct JWKS: Decodable { let keys: [JWK] }

    static func verify(_ token: String, keys: Data, client: String, nonce: String) throws {
        guard token.utf8.count <= 32768 else { throw PlanProbeError.invalid }
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3, let headerBytes = decode(parts[0]), let payload = decode(parts[1]),
              let sig = decode(parts[2]) else { throw PlanProbeError.invalid }
        let decoder = JSONDecoder()
        let header = try decoder.decode(Header.self, from: headerBytes)
        let set = try decoder.decode(JWKS.self, from: keys)
        guard header.alg == "RS256", !header.kid.isEmpty,
              let jwk = set.keys.first(where: { $0.kid == header.kid && $0.kty == "RSA" &&
                    ($0.alg == nil || $0.alg == "RS256") && ($0.use == nil || $0.use == "sig") }),
              let modulus = decode(Substring(jwk.n)), (256...1024).contains(modulus.count),
              let exponent = decode(Substring(jwk.e)), (1...8).contains(exponent.count) else {
            throw PlanProbeError.invalid
        }
        let der = tagged(0x30, integer(modulus) + integer(exponent))
        let attrs = [kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
                     kSecAttrKeyClass as String: kSecAttrKeyClassPublic] as CFDictionary
        let message = Data("\(parts[0]).\(parts[1])".utf8)
        guard let key = SecKeyCreateWithData(der as CFData, attrs, nil),
              SecKeyVerifySignature(key, .rsaSignatureMessagePKCS1v15SHA256, message as CFData, sig as CFData, nil)
        else { throw PlanProbeError.invalid }
        let claims = try decoder.decode(Claims.self, from: payload)
        guard claims.iss == "https://auth.openai.com", claims.aud == client, claims.nonce == nonce,
              !claims.sub.isEmpty, claims.exp > Date().timeIntervalSince1970 else { throw PlanProbeError.invalid }
    }

    private static func decode(_ input: Substring) -> Data? {
        var text = input.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        text += String(repeating: "=", count: (4 - text.utf8.count % 4) % 4)
        return Data(base64Encoded: text)
    }

    private static func integer(_ value: Data) -> Data {
        var bytes = Data(value.drop(while: { $0 == 0 }))
        if bytes.isEmpty || bytes[bytes.startIndex] >= 0x80 { bytes.insert(0, at: 0) }
        return tagged(0x02, bytes)
    }

    private static func tagged(_ tag: UInt8, _ bytes: Data) -> Data {
        let n = bytes.count
        let length: [UInt8] = n < 128 ? [UInt8(n)] : n <= 255 ? [0x81, UInt8(n)] : [0x82, UInt8(n >> 8), UInt8(n & 255)]
        return Data([tag] + length) + bytes
    }
}
