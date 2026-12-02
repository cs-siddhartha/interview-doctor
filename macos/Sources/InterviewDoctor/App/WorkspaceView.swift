import SwiftUI

/// Native split navigation stays stable as the user resizes the workspace.
struct WorkspaceView: View {
    let store: AppStore

    var body: some View {
        NavigationSplitView {
            SidebarView(store: store)
                .navigationSplitViewColumnWidth(min: 210, ideal: 245, max: 310)
        } detail: {
            Group {
                if !store.isConnected {
                    ConnectionView(store: store)
                } else if store.showingSetup {
                    SetupView(store: store)
                } else if let session = store.session {
                    InterviewView(store: store, session: session)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.background)
            .safeAreaInset(edge: .top, spacing: 0) {
                if store.isBusy {
                    HStack(spacing: 10) {
                        ProgressView().controlSize(.small)
                        Text(store.activity).font(.callout).foregroundStyle(.secondary)
                        Spacer()
                    }
                    .padding(.horizontal, 24).padding(.vertical, 10)
                    .background(.bar)
                }
            }
        }
        .alert("Interview Doctor", isPresented: Binding(
            get: { store.notice != nil }, set: { if !$0 { store.notice = nil } }
        )) {
            Button("OK") { store.notice = nil }
        } message: {
            Text(store.notice?.message ?? "")
        }
    }
}
