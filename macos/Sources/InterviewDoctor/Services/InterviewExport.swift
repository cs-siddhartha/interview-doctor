import SwiftUI
import UniformTypeIdentifiers

/// User-requested exports are explicit copies outside the server's expiry policy.
struct InterviewExport: FileDocument {
    static var readableContentTypes: [UTType] { [.plainText] }
    var text: String

    /// Flatten the report and conversation into a portable, user-readable document.
    init(session: InterviewSession) {
        var sections = ["Interview Doctor — \(session.title)", "Created: \(session.createdAt)"]
        if let report = session.report {
            sections += ["Score: \(report.overallScore)/100", report.summary]
            for category in report.categories {
                sections.append("\(category.name): \(category.score)/5\n\(category.rationale)")
            }
            sections += ["Strengths", report.strengths.joined(separator: "\n"), "Next steps"]
            sections += report.improvements.map { "\($0.area): \($0.action)" }
        }
        sections.append("TRANSCRIPT")
        sections += session.transcript.map { "\($0.isCandidate ? "You" : "Interviewer"):\n\($0.text)" }
        text = sections.joined(separator: "\n\n")
    }

    init(configuration: ReadConfiguration) throws {
        text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}
