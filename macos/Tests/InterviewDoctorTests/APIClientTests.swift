import Foundation
import Testing
@testable import InterviewDoctor

/// Exercise real URLRequest construction through URLSession without a live server.
@Suite @MainActor
struct APIClientTests {
    private func client(token: String? = "native-token") throws -> APIClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ContractURLProtocol.self]
        return APIClient(baseURL: try APIClient.validatedURL("https://api.example.com"),
                         token: token, session: URLSession(configuration: configuration))
    }

    @Test func signInUsesDedicatedEndpointAndDecodesExpiry() async throws {
        let credential = try await client(token: nil).signIn(passphrase: "desktop-passphrase")
        #expect(credential.accessToken == "native-token")
        #expect(credential.expiresAt.timeIntervalSince1970 == 2_000_000_000)
    }

    @Test func uploadIncludesConsentAndPDFPart() async throws {
        let resume = try await client().uploadResume(data: Data("%PDF-1.7".utf8))
        #expect(resume.id == "resume-123")
        #expect(resume.pageCount == 2)
    }

    @Test func bearerExpiryIsAnActionableError() async throws {
        do {
            _ = try await client(token: "expired-token").uploadResume(data: Data("%PDF-1.7".utf8))
            Issue.record("Expected an expired-access error")
        } catch APIError.unauthorized {
            // The store uses this specific case to return to native sign-in.
        }
    }

    @Test func deletionAcceptsAnEmpty204Response() async throws {
        try await client().deleteSession(id: "session-123")
    }

    @Test func providerFailurePreservesTheBackendMessage() async throws {
        do {
            _ = try await client().session(id: "provider-failure")
            Issue.record("Expected backend failure")
        } catch let APIError.server(code, message) {
            #expect(code == 503)
            #expect(message == "OPENAI_API_KEY is required")
        }
    }
}

/// Validate requests at the transport boundary rather than duplicating the client implementation.
private final class ContractURLProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url else { return }
        var status = 200
        var payload = "{}"
        if url.path == "/api/v1/desktop/auth" {
            let body = readBody()
            if request.httpMethod != "POST" || !body.contains("desktop-passphrase")
                || request.value(forHTTPHeaderField: "Authorization") != nil {
                status = 400
            }
            payload = #"{"access_token":"native-token","expires_at":2000000000,"token_type":"bearer"}"#
        } else if request.value(forHTTPHeaderField: "Authorization") != "Bearer native-token" {
            status = 401
        } else if url.path == "/api/v1/resumes" {
            let body = readBody()
            if request.httpMethod != "POST" || !body.contains("name=\"allow_openai_embedding\"\r\n\r\ntrue")
                || !body.contains("name=\"resume\"; filename=\"resume.pdf\"") || !body.contains("%PDF-1.7")
                || !(request.value(forHTTPHeaderField: "Content-Type")?.hasPrefix("multipart/form-data; boundary=") ?? false) {
                status = 422
            }
            payload = #"{"data":{"id":"resume-123","filename":"resume.pdf","page_count":2}}"#
        } else if url.path == "/api/v1/sessions/session-123", request.httpMethod == "DELETE" {
            status = 204
            payload = ""
        } else if url.path == "/api/v1/sessions/provider-failure" {
            status = 503
            payload = #"{"detail":"OPENAI_API_KEY is required"}"#
        } else { status = 404 }
        guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil,
                                             headerFields: ["Content-Type": "application/json"]) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(payload.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    private func readBody() -> String {
        if let data = request.httpBody { return String(decoding: data, as: UTF8.self) }
        guard let stream = request.httpBodyStream else { return "" }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count <= 0 { break }
            data.append(contentsOf: buffer.prefix(count))
        }
        return String(decoding: data, as: UTF8.self)
    }
}
