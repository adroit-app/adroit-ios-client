import AdroitKit
import SwiftUI

struct ServersView: View {
    @Environment(AppModel.self) private var model
    @State private var pairing = false

    var body: some View {
        NavigationStack {
            List {
                if let error = model.identityError {
                    Section {
                        Label(error, systemImage: "key.slash")
                            .foregroundStyle(.red)
                    } header: {
                        Text("This phone's key")
                    }
                }
                Section {
                    ForEach(model.servers) { server in
                        NavigationLink(value: server) {
                            VStack(alignment: .leading) {
                                Text(server.name)
                                Text(server.address)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .onDelete { offsets in
                        for server in offsets.map({ model.servers[$0] }) { model.remove(server) }
                    }
                } footer: {
                    if let fingerprint = model.identity?.fingerprint {
                        Text("This phone: \(fingerprint.prefix(16))…")
                            .font(.caption.monospaced())
                    }
                }
            }
            .overlay {
                if model.servers.isEmpty {
                    ContentUnavailableView {
                        Label("No servers", systemImage: "server.rack")
                    } description: {
                        Text("Pair with an Adroit server to drive the agents it runs.")
                    } actions: {
                        Button("Pair with a server") { pairing = true }
                            .buttonStyle(.borderedProminent)
                            .disabled(model.identity == nil)
                    }
                }
            }
            .navigationTitle("Servers")
            .navigationDestination(for: Server.self) { server in
                if let serverModel = model.model(for: server) {
                    SessionsView(server: serverModel)
                }
            }
            .toolbar {
                Button("Pair", systemImage: "plus") { pairing = true }
                    .disabled(model.identity == nil)
            }
            .sheet(isPresented: $pairing) {
                PairView()
            }
        }
    }
}
