import SwiftUI

struct SetupView: View {
    let store: AppStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Make your next interview\nfeel familiar.")
                        .font(.largeTitle).fontWeight(.semibold)
                    Text("Choose your focus. Find your rhythm. Get useful feedback.")
                        .foregroundStyle(.secondary)
                }
                ModePicker(draft: store.draft)
                SetupFieldsView(store: store, draft: store.draft)
                ProviderSettingsView(draft: store.draft)
                if let message = store.draft.validationMessage {
                    Text(message).font(.caption).foregroundStyle(.secondary)
                }
                HStack {
                    Label("Voice answers · Private workspace", systemImage: "mic")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Start interview", systemImage: "arrow.right") {
                        Task { await store.startInterview() }
                    }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .disabled(!store.draft.isValid || store.isBusy || store.hasActiveSession)
                }
                if store.hasActiveSession, let session = store.session {
                    HStack {
                        Text("You have an interview in progress.").foregroundStyle(.secondary)
                        Button("Return to interview") { Task { await store.openSession(id: session.id) } }
                    }
                    .font(.callout)
                }
                Text("Audio is processed by the providers you select. Sessions expire one hour after creation.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: 740, alignment: .leading)
            .padding(36)
            .frame(maxWidth: .infinity)
        }
        .disabled(store.isBusy)
        .navigationTitle("New interview")
    }
}

struct ModePicker: View {
    @Bindable var draft: InterviewDraft

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 12)], spacing: 12) {
            ForEach(InterviewMode.allCases) { mode in
                Button { draft.mode = mode } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Image(systemName: mode.symbol).font(.title3)
                            Spacer()
                            Image(systemName: draft.mode == mode ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(draft.mode == mode ? Color.teal : Color.secondary)
                        }
                        Text(mode.title).font(.headline)
                        Text(mode.subtitle).font(.callout).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
                    .padding(18)
                    .background(draft.mode == mode ? Color.teal.opacity(0.08) : Color.primary.opacity(0.025),
                                in: RoundedRectangle(cornerRadius: 12))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(draft.mode == mode ? Color.teal.opacity(0.6) : Color.primary.opacity(0.1))
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(draft.mode == mode ? .isSelected : [])
            }
        }
    }
}
