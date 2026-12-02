import Foundation
import Testing
@testable import InterviewDoctor

/// Pin mixed-case API keys and server validation rules independently of the UI.
@Suite @MainActor
struct ContractTests {
    @Test func allInterviewModesEncodeTheBackendSetup() throws {
        let draft = InterviewDraft()
        for mode in InterviewMode.allCases {
            draft.mode = mode
            if mode == .resume {
                draft.resume = ResumeDocument(id: "resume-123", filename: "resume.pdf", pageCount: 2)
            }
            #expect(draft.isValid)
            let data = try JSONEncoder().encode(draft.request())
            let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
            #expect(json["mode"] as? String == mode.rawValue)
            #expect(json["transport"] as? String == "batch_http")
            let setup = try #require(json["setup"] as? [String: String])
            switch mode {
            case .resume:
                #expect(setup["resumeDocumentId"] == "resume-123")
                #expect(setup["targetRole"] == "Software engineer")
            case .domain: #expect(setup["domain"] == "Frontend engineering")
            case .algorithms: #expect(setup["difficulty"] == "Medium")
            case .systemDesign: #expect(setup["seniority"] == "Senior")
            }
        }
    }

    @Test func invalidDraftsCannotStart() {
        let draft = InterviewDraft()
        draft.mode = .resume
        #expect(!draft.isValid)
        draft.mode = .domain
        draft.domain = " \n "
        #expect(!draft.isValid)
        draft.mode = .algorithms
        draft.language = ""
        #expect(!draft.isValid)
        draft.language = String(repeating: "x", count: 101)
        #expect(!draft.isValid)
        draft.mode = .systemDesign
        draft.problem = String(repeating: "x", count: 501)
        #expect(!draft.isValid)
    }

    @Test func cleartextIsRestrictedToLoopback() throws {
        #expect(throws: APIError.self) { try APIClient.validatedURL("http://example.com") }
        #expect(throws: APIError.self) { try APIClient.validatedURL("https://user:secret@example.com") }
        #expect(throws: APIError.self) { try APIClient.validatedURL("file:///etc/passwd") }
        #expect(throws: APIError.self) { try APIClient.validatedURL("https://example.com?token=secret") }
        #expect(try APIClient.validatedURL("http://localhost:8000").host == "localhost")
        #expect(try APIClient.validatedURL("https://api.example.com").scheme == "https")
    }

    @Test func sessionAndReportDecodeSnakeCaseWithoutAlteringSetup() throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let session = try decoder.decode(InterviewSession.self, from: Data(Self.sessionJSON.utf8))
        #expect(session.id == "session-123")
        #expect(session.setup["targetRole"] == "iOS Engineer")
        #expect(session.title == "iOS Engineer")
        #expect(session.isEnded)
        #expect(session.report?.overallScore == 82)
        #expect(session.report?.categories.first?.evidence.first?.turnIndex == 1)
        #expect(session.transcript.last?.isCandidate == true)
        let exported = InterviewExport(session: session).text
        #expect(exported.contains("82/100"))
        #expect(exported.contains("I measured the impact."))
        #expect(exported.contains("Practice a shorter opening."))
    }

    @Test func turnResponseDecodesOptionalAudioFailure() throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let json = """
        {"candidate_turn":{"speaker":"candidate","text":"My answer","created_at":"now"},
         "ai_turn":{"speaker":"ai_interviewer","text":"Next question","created_at":"later"},
         "audio_base64":"","audio_error":"Voice unavailable","state":"listening"}
        """
        let turn = try decoder.decode(TurnResult.self, from: Data(json.utf8))
        #expect(turn.audioBase64.isEmpty)
        #expect(turn.audioError == "Voice unavailable")
    }

    static let sessionJSON = """
    {"id":"session-123","mode":"resume","transport":"batch_http","state":"session_end",
     "providers":{"stt":{"provider":"whisper","transport":"batch_http"},
                  "llm":{"provider":"openai","transport":"batch_http"},
                  "tts":{"provider":"openai","transport":"batch_http"}},
     "setup":{"targetRole":"iOS Engineer","intensity":"Balanced","resumeDocumentId":"doc-1"},
     "transcript":[{"speaker":"ai_interviewer","text":"Tell me about your work.","created_at":"2026-12-02T10:00:00Z"},
                   {"speaker":"candidate","text":"I measured the impact.","created_at":"2026-12-02T10:01:00Z"}],
     "opening_audio_base64":"","opening_audio_error":null,"report_error":null,
     "created_at":"2026-12-02T10:00:00Z",
     "report":{"overall_score":82,"summary":"Clear explanation.",
               "categories":[{"name":"Clarity","score":4,"rationale":"Specific examples.",
                              "evidence":[{"turn_index":1,"quote":"I measured the impact."}]}],
               "strengths":["Specific examples"],
               "improvements":[{"area":"Structure","action":"Practice a shorter opening."}]}}
    """
}
