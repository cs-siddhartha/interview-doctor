import SwiftUI

struct ProviderSettingsView: View {
    @Bindable var draft: InterviewDraft

    var body: some View {
        DisclosureGroup("AI providers") {
            Form {
                ChoicePicker(title: "Transcription", selection: $draft.providers.stt.provider,
                             choices: ["whisper", "deepgram", "smallest-ai"])
                ChoicePicker(title: "Interviewer", selection: $draft.providers.llm.provider,
                             choices: ["openai", "anthropic"])
                ChoicePicker(title: "Voice", selection: $draft.providers.tts.provider,
                             choices: ["openai", "elevenlabs", "cartesia", "smallest-ai"])
            }
            .formStyle(.grouped)
            .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.secondary)
    }
}
