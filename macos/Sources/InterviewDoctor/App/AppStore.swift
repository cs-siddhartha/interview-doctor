import Foundation
import Observation

struct AppNotice: Identifiable {
    let id = UUID()
    var message: String
}

/// Coordinates user actions; views own presentation while services own I/O.
@MainActor @Observable
final class AppStore {
    var serverAddress = UserDefaults.standard.string(forKey: "backendAddress") ?? "http://localhost:8000"
    private(set) var credential: DesktopCredential?
    private(set) var session: InterviewSession?
    private(set) var history: [SessionReference] = []
    private(set) var isBusy = false
    private(set) var activity = ""
    var showingSetup = true
    var notice: AppNotice?
    let draft = InterviewDraft()
    let audio = InterviewAudio()
    @ObservationIgnored private var api: APIClient?
    @ObservationIgnored private let credentials = CredentialStore()
    @ObservationIgnored private var pendingTranscriptCount = 0
    @ObservationIgnored private var sessionServer: URL?

    var isConnected: Bool { credential != nil }
    var canNavigate: Bool { !isBusy && !audio.isRecording && audio.pendingAudio == nil }
    var hasActiveSession: Bool { session.map { !$0.isEnded } ?? false }

    /// Restore a valid Keychain credential without making a launch-time network call.
    init() {
        do {
            if let saved = try credentials.load(), saved.expiresAt > Date() {
                credential = saved
                serverAddress = saved.server.absoluteString
                api = APIClient(baseURL: saved.server, token: saved.accessToken)
                loadHistory()
            }
        } catch { notice = AppNotice(message: error.localizedDescription) }
    }

    /// Exchange the passphrase and persist only the resulting expiring credential.
    func connect(passphrase: String) async {
        await perform("Connecting…") {
            let url = try APIClient.validatedURL(self.serverAddress)
            let client = APIClient(baseURL: url)
            let credential = try await client.signIn(passphrase: passphrase)
            try self.credentials.save(credential)
            if self.sessionServer != nil && self.sessionServer != url {
                self.audio.reset()
                self.session = nil
                self.draft.resume = nil
                self.showingSetup = true
            }
            client.token = credential.accessToken
            self.api = client
            self.credential = credential
            self.serverAddress = url.absoluteString
            UserDefaults.standard.set(url.absoluteString, forKey: "backendAddress")
            self.loadHistory()
        }
    }

    /// Clear local access and audio without deleting the user's server-side interview.
    func signOut() {
        guard !isBusy else { return }
        do { try credentials.delete() }
        catch { notice = AppNotice(message: error.localizedDescription); return }
        audio.reset()
        credential = nil
        api = nil
        session = nil
        sessionServer = nil
        draft.resume = nil
        draft.embeddingConsent = false
        history = []
        showingSetup = true
    }

    func newInterview() {
        guard canNavigate else { return }
        audio.reset()
        showingSetup = true
    }

    /// Create one interview from the draft and play its opening question.
    func startInterview() async {
        guard draft.isValid, !hasActiveSession else { return }
        await perform("Preparing your interview…") {
            let session = try await self.client().createSession(self.draft.request())
            self.session = session
            self.sessionServer = self.credential?.server
            self.showingSetup = false
            self.remember(session)
            self.playResponse(session.openingAudioBase64, warning: session.openingAudioError)
        }
    }

    /// Reload authoritative server state, keeping a live interview from being abandoned.
    func openSession(id: String) async {
        guard canNavigate else { return }
        guard !hasActiveSession || session?.id == id else {
            notice = AppNotice(message: "Finish your current interview before opening another one.")
            return
        }
        await perform("Loading interview…") {
            let session = try await self.fetchSession(id: id)
            if session.transport != "batch_http" {
                throw APIError.server(409, "This interview uses the web streaming experience. Open it in the web app.")
            }
            self.audio.reset()
            self.session = session
            self.sessionServer = self.credential?.server
            self.showingSetup = false
        }
    }

    /// Read a user-selected PDF only after consent and within the upload size limit.
    func uploadResume(url: URL) async {
        guard draft.embeddingConsent else { return }
        await perform("Reading your resume…") {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size > 0, size <= 10 * 1024 * 1024 else {
                throw APIError.server(422, "Choose a PDF no larger than 10 MB.")
            }
            let data = try Data(contentsOf: url)
            self.draft.resume = try await self.client().uploadResume(data: data)
        }
    }

    /// Bind the next answer to the transcript version visible when recording begins.
    func startRecording() async {
        guard !isBusy, let session, !session.isEnded else { return }
        await perform("Opening microphone…") {
            self.pendingTranscriptCount = session.transcript.count
            try await self.audio.startRecording()
        }
    }

    /// Reconcile before retrying so a lost response cannot silently submit an answer twice.
    func sendAnswer() async {
        guard let session, let data = audio.pendingAudio else { return }
        await perform("Listening to your answer…") {
            let client = try self.client()
            let latest = try await self.fetchSession(id: session.id)
            guard !latest.isEnded else {
                self.session = latest
                self.audio.reset()
                return
            }
            guard latest.transcript.count == self.pendingTranscriptCount else {
                self.session = latest
                self.audio.discardRecording()
                self.notice = AppNotice(message: "The server already has a newer answer. Your transcript has been refreshed.")
                return
            }
            let result = try await client.submitTurn(id: session.id, audio: data)
            var updated = latest
            updated.transcript += [result.candidateTurn, result.aiTurn]
            updated.state = result.state
            self.session = updated
            self.audio.discardRecording()
            self.playResponse(result.audioBase64, warning: result.audioError)
        }
    }

    /// Ask the backend to end and evaluate the session, then display its report.
    func endInterview() async {
        guard let session else { return }
        await perform("Preparing your feedback…") {
            self.audio.reset()
            _ = try await self.fetchSession(id: session.id)
            self.session = try await self.client().endSession(id: session.id)
            self.showingSetup = false
        }
    }

    /// Remove server data and its local reference only after a successful deletion.
    func deleteInterview() async {
        guard let session else { return }
        await perform("Deleting interview…") {
            try await self.client().deleteSession(id: session.id)
            self.audio.reset()
            self.history.removeAll { $0.id == session.id }
            self.saveHistory()
            self.session = nil
            if self.draft.resume?.id == session.setup["resumeDocumentId"] { self.draft.resume = nil }
            self.showingSetup = true
        }
    }

    func replay() {
        do { try audio.replay() }
        catch { notice = AppNotice(message: error.localizedDescription) }
    }

    /// Audio failures must not hide a successfully received interviewer response.
    private func playResponse(_ base64: String, warning: String?) {
        do { try audio.play(base64: base64) }
        catch { notice = AppNotice(message: "The response is available as text. " + error.localizedDescription) }
        if let warning { notice = AppNotice(message: "The response is available as text. Audio: \(warning)") }
    }

    private func client() throws -> APIClient {
        guard let api else { throw APIError.unauthorized }
        return api
    }

    /// Expired server records must not leave the workspace stuck in an active interview.
    private func fetchSession(id: String) async throws -> InterviewSession {
        do { return try await client().session(id: id) }
        catch APIError.server(404, _) {
            history.removeAll { $0.id == id }
            saveHistory()
            if session?.id == id {
                audio.reset()
                session = nil
                sessionServer = nil
                showingSetup = true
            }
            throw APIError.server(404, "This interview has expired or was deleted. Start a new interview to continue.")
        }
    }

    /// Serialize user mutations and surface failures without discarding a pending answer.
    private func perform(_ activity: String, operation: () async throws -> Void) async {
        guard !isBusy else { return }
        isBusy = true
        self.activity = activity
        defer { isBusy = false; self.activity = "" }
        do { try await operation() }
        catch APIError.unauthorized {
            credential = nil
            api = nil
            audio.stopPlayback()
            notice = AppNotice(message: APIError.unauthorized.localizedDescription)
        } catch { notice = AppNotice(message: error.localizedDescription) }
    }

    /// Match local references to the backend's fixed creation-time expiry window.
    private func remember(_ session: InterviewSession) {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let createdAt = formatter.date(from: session.createdAt) ?? Date()
        history.insert(SessionReference(id: session.id, title: session.title, mode: session.mode,
                                        expiresAt: createdAt.addingTimeInterval(3600), server: serverAddress), at: 0)
        saveHistory()
    }

    /// Prevent stale references and references from another backend appearing together.
    private func loadHistory() {
        let data = UserDefaults.standard.data(forKey: "sessionReferences") ?? Data()
        let references = (try? JSONDecoder().decode([SessionReference].self, from: data)) ?? []
        history = references.filter { $0.expiresAt > Date() && $0.server == serverAddress }
    }

    private func saveHistory() {
        if let data = try? JSONEncoder().encode(history) { UserDefaults.standard.set(data, forKey: "sessionReferences") }
    }
}
