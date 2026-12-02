import SwiftUI

/// A single workspace owns the microphone; settings shares its connection state.
@main
struct InterviewDoctorApp: App {
    @State private var store = AppStore()

    var body: some Scene {
        Window("Interview Doctor", id: "workspace") {
            WorkspaceView(store: store)
                .frame(minWidth: 840, minHeight: 600)
                .tint(.teal)
        }
        .defaultSize(width: 1180, height: 820)
        .windowResizability(.contentMinSize)
        .windowToolbarStyle(.unified(showsTitle: false))
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Interview") { store.newInterview() }
                    .keyboardShortcut("n")
                    .disabled(!store.isConnected || !store.canNavigate)
            }
        }

        Settings {
            ConnectionSettingsView(store: store)
                .frame(width: 480)
                .tint(.teal)
        }
    }
}
