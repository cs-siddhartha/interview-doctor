import Foundation
import Observation

/// Owns editable setup independently of an in-progress interview.
@MainActor @Observable
final class InterviewDraft {
    var mode: InterviewMode = .domain
    var targetRole = "Software engineer"
    var intensity = "Balanced"
    var domain = "Frontend engineering"
    var seniority = "Senior"
    var style = "Conversational"
    var topic = "Arrays"
    var difficulty = "Medium"
    var language = "Swift"
    var problem = ""
    var designSeniority = "Senior"
    var providers = ProviderSelection()
    var resume: ResumeDocument?
    var embeddingConsent = false

    var isValid: Bool { validationMessage == nil }

    var validationMessage: String? {
        switch mode {
        case .resume:
            if resume == nil { return "Choose a resume PDF after enabling embedding consent." }
            if targetRole.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || targetRole.count > 200 {
                return "Enter a target role of up to 200 characters."
            }
        case .domain:
            if domain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || domain.count > 500 {
                return "Enter a domain of up to 500 characters."
            }
        case .algorithms:
            if language.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || language.count > 100 {
                return "Enter a language of up to 100 characters."
            }
        case .systemDesign:
            if problem.count > 500 { return "Keep the system design problem within 500 characters." }
        }
        return nil
    }

    /// Mirrors each discriminated backend setup without leaking UI-only fields.
    func request() -> CreateSessionRequest {
        let setup: [String: String]
        switch mode {
        case .resume:
            setup = ["targetRole": targetRole, "intensity": intensity, "resumeDocumentId": resume?.id ?? ""]
        case .domain:
            setup = ["domain": domain, "seniority": seniority, "style": style]
        case .algorithms:
            setup = ["topic": topic, "difficulty": difficulty, "language": language]
        case .systemDesign:
            setup = ["problem": problem, "seniority": designSeniority]
        }
        return CreateSessionRequest(mode: mode, providers: providers, setup: setup)
    }
}
