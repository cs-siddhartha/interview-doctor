import Foundation

enum APIError: LocalizedError {
    case invalidAddress, unauthorized, server(Int, String), invalidResponse

    var errorDescription: String? {
        switch self {
        case .invalidAddress: "Enter an HTTPS backend URL, or use HTTP with localhost for development."
        case .unauthorized: "Your access has expired. Sign in again to continue."
        case let .server(_, message): message
        case .invalidResponse: "The backend returned an unexpected response."
        }
    }
}

struct DesktopCredential: Codable, Sendable {
    var server: URL
    var accessToken: String
    var expiresAt: Date
}

/// URLSession owns network scheduling; the UI never contains a provider or server secret.
@MainActor
final class APIClient {
    let baseURL: URL
    var token: String?
    private let session: URLSession

    init(baseURL: URL, token: String? = nil, session: URLSession? = nil) {
        self.baseURL = baseURL
        self.token = token
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 180
        configuration.timeoutIntervalForResource = 240
        self.session = session ?? URLSession(configuration: configuration)
    }

    /// Allow cleartext only on loopback; credentials must be encrypted elsewhere.
    static func validatedURL(_ address: String) throws -> URL {
        guard let url = URL(string: address.trimmingCharacters(in: .whitespacesAndNewlines)),
              let host = url.host, !host.isEmpty, url.user == nil, url.password == nil,
              url.query == nil, url.fragment == nil,
              url.scheme == "https" || (url.scheme == "http" && ["localhost", "127.0.0.1", "[::1]", "::1"].contains(host))
        else { throw APIError.invalidAddress }
        return url
    }

    func signIn(passphrase: String) async throws -> DesktopCredential {
        struct Response: Decodable { var accessToken: String; var expiresAt: Double }
        let response: Response = try await json("desktop/auth", method: "POST", body: ["passphrase": passphrase])
        return DesktopCredential(server: baseURL, accessToken: response.accessToken,
                                 expiresAt: Date(timeIntervalSince1970: response.expiresAt))
    }

    func createSession(_ request: CreateSessionRequest) async throws -> InterviewSession {
        let response: Envelope<InterviewSession> = try await json("sessions", method: "POST", body: request)
        return response.data
    }

    func session(id: String) async throws -> InterviewSession {
        let response: Envelope<InterviewSession> = try await send(path: "sessions/\(id)")
        return response.data
    }

    func endSession(id: String) async throws -> InterviewSession {
        let response: Envelope<InterviewSession> = try await json("sessions/\(id)", method: "PATCH", body: ["state": "session_end"])
        return response.data
    }

    func deleteSession(id: String) async throws {
        _ = try await response(path: "sessions/\(id)", method: "DELETE")
    }

    func submitTurn(id: String, audio: Data) async throws -> TurnResult {
        let body = ["audio_base64": audio.base64EncodedString(), "mime_type": "audio/mp4"]
        let response: Envelope<TurnResult> = try await json("sessions/\(id)/turns", method: "POST", body: body)
        return response.data
    }

    /// Build multipart data with an inert filename, preserving the backend's consent contract.
    func uploadResume(data: Data) async throws -> ResumeDocument {
        let boundary = UUID().uuidString
        var body = Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"allow_openai_embedding\"\r\n\r\ntrue\r\n".utf8)
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"resume\"; filename=\"resume.pdf\"\r\nContent-Type: application/pdf\r\n\r\n".utf8))
        body.append(data)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        let response: Envelope<ResumeDocument> = try await send(path: "resumes", method: "POST", body: body,
                                                              contentType: "multipart/form-data; boundary=\(boundary)")
        return response.data
    }

    private func json<T: Decodable, Body: Encodable>(_ path: String, method: String, body: Body) async throws -> T {
        try await send(path: path, method: method, body: JSONEncoder().encode(body), contentType: "application/json")
    }

    private func send<T: Decodable>(path: String, method: String = "GET", body: Data? = nil,
                                   contentType: String? = nil) async throws -> T {
        let data = try await response(path: path, method: method, body: body, contentType: contentType)
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(T.self, from: data)
    }

    /// Reject redirects so bearer tokens and passphrases cannot be forwarded to another host.
    private func response(path: String, method: String, body: Data? = nil, contentType: String? = nil) async throws -> Data {
        var request = URLRequest(url: baseURL.appendingPathComponent("api/v1").appendingPathComponent(path))
        request.httpMethod = method
        request.httpBody = body
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        let (data, response) = try await session.data(for: request, delegate: RejectRedirects())
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            if http.statusCode == 401 && token != nil { throw APIError.unauthorized }
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            let detail = object?["detail"] as? String ?? "Request failed (\(http.statusCode)). Check your setup and try again."
            throw APIError.server(http.statusCode, detail)
        }
        return data
    }
}

private struct Envelope<T: Decodable>: Decodable { var data: T }

/// A remote endpoint cannot redirect a credential-bearing request out of its origin.
private final class RejectRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
