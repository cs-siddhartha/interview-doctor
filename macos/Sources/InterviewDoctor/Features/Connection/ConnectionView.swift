import SwiftUI

/// Sign-in belongs to the Mac client; it does not depend on browser cookies.
struct ConnectionView: View {
    @Bindable var store: AppStore
    @State private var passphrase = ""
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Image(systemName: "waveform.circle")
                    .font(.system(size: 48, weight: .light)).foregroundStyle(.teal)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 12) {
                    Text("A little practice.\nA lot more confidence.")
                        .font(.largeTitle).fontWeight(.semibold)
                    Text("Your interview workspace, built for Mac. Connect to your Interview Doctor backend to get started.")
                        .foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Backend URL").font(.callout).fontWeight(.medium)
                        TextField("https://api.example.com", text: $store.serverAddress)
                            .textFieldStyle(.roundedBorder)
                            .autocorrectionDisabled()
                            .accessibilityLabel("Backend URL")
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Desktop passphrase").font(.callout).fontWeight(.medium)
                        SecureField("Passphrase", text: $passphrase)
                            .textFieldStyle(.roundedBorder).focused($focused)
                            .onSubmit { connect() }
                    }
                    Button(action: connect) {
                        Text("Connect to workspace").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .disabled(passphrase.isEmpty || store.isBusy)
                }
                .disabled(store.isBusy)
                Text("Your provider keys stay on the backend. The Mac app stores its expiring access token in Keychain.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: 440, alignment: .leading)
            .padding(48)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Welcome")
        .onDisappear { passphrase = "" }
    }

    private func connect() {
        guard !passphrase.isEmpty, !store.isBusy else { return }
        let submitted = passphrase
        passphrase = ""
        Task { await store.connect(passphrase: submitted) }
    }
}

struct ConnectionSettingsView: View {
    let store: AppStore

    var body: some View {
        Form {
            Section("Connection") {
                LabeledContent("Backend", value: store.serverAddress)
                    .textSelection(.enabled)
                if let credential = store.credential {
                    LabeledContent("Access expires") {
                        Text(credential.expiresAt, format: .dateTime.hour().minute())
                    }
                    Button("Sign out", role: .destructive) { store.signOut() }
                        .disabled(store.isBusy || store.audio.isRecording || store.audio.pendingAudio != nil)
                } else {
                    Text("Connect from the main window to change backends.")
                        .foregroundStyle(.secondary)
                }
            }
            Section("Privacy") {
                Text("Sessions, transcripts, and reports expire on the server one hour after creation. Resume text and vectors expire after 24 hours. The Mac app saves only session references locally.")
                Text("Microphone recordings are kept temporarily and removed after sending or discarding your answer.")
            }
            Section("Voice interviews") {
                Text("Record up to five minutes per answer, then send it. Provider availability depends on your backend configuration.")
            }
        }
        .formStyle(.grouped)
        .padding()
    }
}
