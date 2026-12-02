import SwiftUI

/// Audio observation is confined to the composer, including its one-second timer.
struct VoiceControlsView: View {
    let store: AppStore

    var body: some View {
        VStack(spacing: 10) {
            if let error = store.audio.recordingError {
                Text(error).font(.caption).foregroundStyle(.red)
            }
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    if store.audio.isRecording, let start = store.audio.recordingStartedAt {
                        RecordingStatusView(start: start)
                    } else {
                        Label(status, systemImage: store.audio.pendingAudio == nil ? "mic" : "checkmark.circle")
                            .font(.callout).fontWeight(.medium)
                    }
                    Text("Up to 5 minutes per answer").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 12)
                if store.audio.isRecording {
                    Button("Stop recording", systemImage: "stop.fill") { store.audio.finishRecording() }
                        .buttonStyle(.borderedProminent).tint(.red)
                } else if store.audio.pendingAudio != nil {
                    Button("Discard") { store.audio.discardRecording() }
                    Button("Send answer", systemImage: "arrow.up") { Task { await store.sendAnswer() } }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.return, modifiers: .command)
                } else {
                    if store.audio.isPlaying {
                        Button("Stop playback", systemImage: "speaker.slash") { store.audio.stopPlayback() }
                    } else if store.audio.canReplay {
                        Button("Replay question", systemImage: "arrow.counterclockwise") { store.replay() }
                    }
                    Button("Record answer", systemImage: "mic.fill") { Task { await store.startRecording() } }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut("m", modifiers: [.command, .shift])
                }
            }
            .controlSize(.large)
        }
        .disabled(store.isBusy)
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }

    private var status: String {
        if store.isBusy { return store.activity }
        if store.audio.pendingAudio != nil { return "Your answer is ready to send" }
        if store.audio.isPlaying { return "Interviewer is speaking" }
        return "Ready when you are"
    }
}

private struct RecordingStatusView: View {
    let start: Date

    var body: some View {
        TimelineView(.periodic(from: start, by: 1)) { context in
            let elapsed = max(0, Int(context.date.timeIntervalSince(start)))
            Label("Recording · \(elapsed / 60):\(String(format: "%02d", elapsed % 60))", systemImage: "record.circle")
                .font(.callout).fontWeight(.medium).foregroundStyle(.red).monospacedDigit()
        }
    }
}
