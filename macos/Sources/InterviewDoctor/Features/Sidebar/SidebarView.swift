import SwiftUI

struct SidebarView: View {
    let store: AppStore

    private var selection: Binding<String?> {
        Binding(get: { store.showingSetup ? "new" : store.session?.id }, set: { value in
            guard let value else { return }
            if value == "new" { store.newInterview() }
            else { Task { await store.openSession(id: value) } }
        })
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "waveform.circle.fill")
                    .font(.title).foregroundStyle(.teal)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Interview Doctor").font(.headline)
                    Text("Your practice space").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(18)

            List(selection: selection) {
                Label("New interview", systemImage: "square.and.pencil")
                    .tag("new")
                    .disabled(!store.isConnected || !store.canNavigate)
                Section("Recent interviews") {
                    ForEach(store.history) { reference in
                        VStack(alignment: .leading, spacing: 4) {
                            Label(reference.title, systemImage: reference.mode.symbol).lineLimit(2)
                            Text(reference.mode.title).font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                        .tag(reference.id)
                        .disabled(!store.isConnected || !store.canNavigate)
                    }
                    if store.history.isEmpty {
                        Text("Your interviews will appear here.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .listStyle(.sidebar)

            VStack(alignment: .leading, spacing: 12) {
                Label(store.isConnected ? "Backend connected" : "Sign in to begin",
                      systemImage: store.isConnected ? "checkmark.shield" : "lock")
                    .font(.caption).foregroundStyle(.secondary)
                SettingsLink { Label("Settings", systemImage: "gearshape") }
                    .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
        }
    }
}
