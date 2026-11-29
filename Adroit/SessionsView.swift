import AdroitKit
import AdroitProtocol
import SwiftUI

struct SessionsView: View {
    let server: ServerModel
    @State private var starting = false
    @State private var started: StartedSession?

    var body: some View {
        List {
            if case .failed(let reason) = server.state {
                Section {
                    Label(reason, systemImage: "bolt.horizontal.circle")
                        .foregroundStyle(.red)
                    Button("Link again") { server.connect() }
                }
            }
            ForEach(server.list.sessions) { session in
                NavigationLink(value: session.id) {
                    SessionRow(session: session)
                }
            }
        }
        .overlay {
            if server.state == .connecting && !server.list.loaded {
                ProgressView("Linking to \(server.server.name)…")
            } else if server.list.loaded && server.list.sessions.isEmpty {
                ContentUnavailableView(
                    "No sessions", systemImage: "bubble.left.and.bubble.right",
                    description: Text("Start one to have an agent work on the server."))
            }
        }
        .refreshable { server.reconnectIfDropped() }
        .navigationTitle(server.server.name)
        .navigationDestination(for: String.self) { id in
            SessionView(session: server.session(id))
        }
        .toolbar {
            Button("New session", systemImage: "square.and.pencil") { starting = true }
                .disabled(server.state != .connected)
        }
        .sheet(isPresented: $starting) {
            NewSessionView { agent, dir, name, permissionMode in
                let session = server.start(agent: agent, dir: dir, name: name, permissionMode: permissionMode)
                started = StartedSession(id: session.id)
            }
        }
        .navigationDestination(item: $started) { started in
            SessionView(session: server.session(started.id))
        }
        .onAppear { server.connect() }
    }
}

struct StartedSession: Identifiable, Hashable {
    let id: String
}

struct SessionRow: View {
    let session: SessionSummary

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .lineLimit(1)
                Text("\(session.agent) · \(session.dir)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.head)
            }
            Spacer()
            SessionBadge(running: session.running, working: session.working, waiting: session.waiting)
        }
    }

    private var title: String {
        if let name = session.name, !name.isEmpty { return name }
        return (session.dir as NSString).lastPathComponent
    }
}

struct SessionBadge: View {
    let running: Bool
    let working: Bool
    let waiting: Bool

    var body: some View {
        if waiting {
            Label("Waiting on you", systemImage: "hand.raised.fill")
                .labelStyle(.iconOnly)
                .foregroundStyle(.orange)
                .accessibilityLabel("Waiting on you")
        } else if working {
            ProgressView()
                .accessibilityLabel("Working")
        } else if !running {
            Image(systemName: "stop.circle")
                .foregroundStyle(.secondary)
                .accessibilityLabel("Stopped")
        }
    }
}

struct NewSessionView: View {
    static let agents = ["codex", "claude", "pi", "opencode"]
    let start: (String, String, String?, String?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var agent = "codex"
    @State private var dir = ""
    @State private var name = ""
    @State private var asks = true

    var body: some View {
        NavigationStack {
            Form {
                Picker("Agent", selection: $agent) {
                    ForEach(Self.agents, id: \.self) { Text($0) }
                }
                Section {
                    TextField("/Users/me/work/project", text: $dir)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.body.monospaced())
                } header: {
                    Text("Folder on the server")
                }
                Section("Name (optional)") {
                    TextField("fix the fixture", text: $name)
                }
                if Agent.askingPermissionMode(of: agent) != nil {
                    Section {
                        Toggle("Ask before acting", isOn: $asks)
                    } footer: {
                        Text(
                            "The agent stops to ask before it edits or runs anything, whatever its settings on the server say."
                        )
                    }
                }
            }
            .navigationTitle("New session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Start") {
                        start(
                            agent, dir.trimmingCharacters(in: .whitespaces), name.trimmingCharacters(in: .whitespaces),
                            asks ? Agent.askingPermissionMode(of: agent) : nil)
                        dismiss()
                    }
                    .disabled(dir.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}
