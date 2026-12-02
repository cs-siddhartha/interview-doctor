import Foundation

/// The native experience shares the backend contract, not the web presentation.
enum InterviewMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case resume, domain, algorithms
    case systemDesign = "system-design"

    var id: String { rawValue }
    var title: String {
        switch self {
        case .resume: "Resume interview"
        case .domain: "Domain expertise"
        case .algorithms: "Algorithms"
        case .systemDesign: "System design"
        }
    }
    var symbol: String {
        switch self {
        case .resume: "doc.text"
        case .domain: "square.stack.3d.up"
        case .algorithms: "chevron.left.forwardslash.chevron.right"
        case .systemDesign: "point.3.connected.trianglepath.dotted"
        }
    }
    var subtitle: String {
        switch self {
        case .resume: "Turn your experience into a compelling story."
        case .domain: "Go deeper into the work you know best."
        case .algorithms: "Practice explaining your approach, step by step."
        case .systemDesign: "Explore architecture, scale, and tradeoffs."
        }
    }
}

struct ProviderConfig: Codable, Sendable {
    var provider: String
    var transport = "batch_http"
}

struct ProviderSelection: Codable, Sendable {
    var stt = ProviderConfig(provider: "whisper")
    var llm = ProviderConfig(provider: "openai")
    var tts = ProviderConfig(provider: "openai")
}

/// Keep setup keys intact: the backend deliberately uses camel case here.
struct CreateSessionRequest: Encodable, Sendable {
    var mode: InterviewMode
    let transport = "batch_http"
    var providers: ProviderSelection
    var setup: [String: String]
}

struct TranscriptTurn: Decodable, Sendable, Identifiable {
    var speaker: String
    var text: String
    var createdAt: String
    var id: String { "\(speaker):\(createdAt)" }
    var isCandidate: Bool { speaker == "candidate" }
}

struct InterviewSession: Decodable, Identifiable, Sendable {
    var id: String
    var mode: InterviewMode
    var transport: String
    var state: String
    var providers: ProviderSelection
    var setup: [String: String]
    var transcript: [TranscriptTurn]
    var openingAudioBase64: String
    var openingAudioError: String?
    var report: InterviewReport?
    var reportError: String?
    var createdAt: String
    var isEnded: Bool { state == "session_end" }
    var title: String {
        setup["targetRole"] ?? setup["domain"] ?? setup["topic"]
            ?? setup["problem"].flatMap { $0.isEmpty ? nil : $0 } ?? mode.title
    }
}

struct TurnResult: Decodable, Sendable {
    var candidateTurn: TranscriptTurn
    var aiTurn: TranscriptTurn
    var audioBase64: String
    var audioError: String?
    var state: String
}

struct ResumeDocument: Decodable, Sendable {
    var id: String
    var filename: String
    var pageCount: Int
}

struct InterviewReport: Decodable, Sendable {
    var overallScore: Int
    var summary: String
    var categories: [ReportCategory]
    var strengths: [String]
    var improvements: [ReportImprovement]
}

struct ReportCategory: Decodable, Sendable, Identifiable {
    var name: String
    var score: Int
    var rationale: String
    var evidence: [ReportEvidence]
    var id: String { name }
}

struct ReportEvidence: Decodable, Sendable {
    var turnIndex: Int
    var quote: String
}

struct ReportImprovement: Decodable, Sendable, Identifiable {
    var area: String
    var action: String
    var id: String { area }
}

/// Only expiring references are saved locally; transcript and report stay on the server.
struct SessionReference: Codable, Identifiable {
    var id: String
    var title: String
    var mode: InterviewMode
    var expiresAt: Date
    var server: String
}
