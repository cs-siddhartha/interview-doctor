import SwiftUI

struct InterviewView: View {
    let store: AppStore
    let session: InterviewSession
    @State private var confirmingEnd = false
    @State private var confirmingDelete = false
    @State private var exporting = false

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 8) {
                        Label(session.mode.title, systemImage: session.mode.symbol)
                            .font(.callout).foregroundStyle(.secondary)
                        Text(session.title).font(.largeTitle).fontWeight(.semibold)
                        Text(session.isEnded ? "Practice complete. Take a moment to reflect." : "Take your time. Say it in your own words.")
                            .foregroundStyle(.secondary)
                    }
                    if session.isEnded {
                        if let report = session.report {
                            ReportView(report: report)
                        } else {
                            ContentUnavailableView("Your transcript is ready", systemImage: "text.bubble",
                                                   description: Text(session.reportError ?? "Answer at least one question to receive feedback."))
                        }
                    }
                    TranscriptView(turns: session.transcript)
                    Color.clear.frame(height: 1).id("latest")
                }
                .frame(maxWidth: 760, alignment: .leading)
                .padding(36)
                .frame(maxWidth: .infinity)
            }
            .onChange(of: session.transcript.count) { proxy.scrollTo("latest", anchor: .bottom) }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !session.isEnded { VoiceControlsView(store: store) }
            }
        }
        .navigationTitle(session.mode.title)
        .toolbar {
            ToolbarItemGroup {
                Button("Refresh", systemImage: "arrow.clockwise") {
                    Task { await store.openSession(id: session.id) }
                }
                .keyboardShortcut("r")
                .disabled(!store.canNavigate)
                Button("Export transcript", systemImage: "square.and.arrow.up") { exporting = true }
                if session.isEnded {
                    Button("Delete interview", systemImage: "trash", role: .destructive) { confirmingDelete = true }
                        .disabled(store.isBusy)
                } else {
                    Button("Finish interview", systemImage: "checkmark.circle") { confirmingEnd = true }
                        .disabled(store.isBusy || store.audio.isRecording || store.audio.pendingAudio != nil)
                }
            }
        }
        .confirmationDialog("Finish this interview?", isPresented: $confirmingEnd, titleVisibility: .visible) {
            Button("Finish and get feedback") { Task { await store.endInterview() } }
        } message: { Text("Your transcript will be used to prepare feedback. You cannot add answers after finishing.") }
        .confirmationDialog("Delete this interview?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete interview and linked resume", role: .destructive) { Task { await store.deleteInterview() } }
        } message: { Text("This immediately removes the server's transcript, report, and linked resume vectors.") }
        .fileExporter(isPresented: $exporting, document: InterviewExport(session: session), contentType: .plainText,
                      defaultFilename: "Interview-\(session.id.prefix(8))") { result in
            if case let .failure(error) = result { store.notice = AppNotice(message: error.localizedDescription) }
        }
    }
}
