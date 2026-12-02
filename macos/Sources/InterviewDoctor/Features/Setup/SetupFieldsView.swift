import SwiftUI
import UniformTypeIdentifiers

struct SetupFieldsView: View {
    let store: AppStore
    @Bindable var draft: InterviewDraft
    @State private var choosingResume = false

    var body: some View {
        Form {
            Section("Interview details") {
                switch draft.mode {
                case .resume:
                    TextField("Target role", text: $draft.targetRole)
                    ChoicePicker(title: "Intensity", selection: $draft.intensity,
                                 choices: ["Balanced", "Strict", "Very strict"])
                    Toggle("Allow OpenAI to process resume text for embeddings", isOn: $draft.embeddingConsent)
                    HStack {
                        if let resume = draft.resume {
                            Label("Resume ready · \(resume.pageCount) pages", systemImage: "doc.badge.checkmark")
                        } else { Text("Text-based PDF · up to 10 MB and 20 pages").foregroundStyle(.secondary) }
                        Spacer()
                        Button(draft.resume == nil ? "Choose PDF…" : "Replace PDF…") { choosingResume = true }
                            .disabled(!draft.embeddingConsent)
                    }
                case .domain:
                    TextField("Domain", text: $draft.domain)
                    ChoicePicker(title: "Seniority", selection: $draft.seniority, choices: ["Junior", "Mid-level", "Senior", "Staff"])
                    ChoicePicker(title: "Style", selection: $draft.style, choices: ["Conversational", "Structured", "Rapid follow-up"])
                case .algorithms:
                    ChoicePicker(title: "Topic", selection: $draft.topic, choices: ["Arrays", "Strings", "Graphs", "Dynamic programming"])
                    ChoicePicker(title: "Difficulty", selection: $draft.difficulty, choices: ["Easy", "Medium", "Hard"])
                    TextField("Language", text: $draft.language)
                case .systemDesign:
                    TextField("Problem (optional)", text: $draft.problem, prompt: Text("Let the interviewer choose"), axis: .vertical)
                        .lineLimit(2...4)
                    ChoicePicker(title: "Seniority", selection: $draft.designSeniority, choices: ["Mid-level", "Senior", "Staff"])
                }
            }
        }
        .formStyle(.grouped)
        .fixedSize(horizontal: false, vertical: true)
        .fileImporter(isPresented: $choosingResume, allowedContentTypes: [.pdf]) { result in
            switch result {
            case let .success(url): Task { await store.uploadResume(url: url) }
            case let .failure(error): store.notice = AppNotice(message: error.localizedDescription)
            }
        }
    }
}

struct ChoicePicker: View {
    let title: String
    @Binding var selection: String
    let choices: [String]

    var body: some View {
        Picker(title, selection: $selection) {
            ForEach(choices, id: \.self) { choice in Text(choice).tag(choice) }
        }
    }
}
