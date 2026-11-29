import AdroitKit
import AdroitProtocol
import Foundation
import Observation

/// What the app knows across screens: this phone's key and its servers.
@MainActor @Observable
final class AppModel {
    private(set) var identity: Identity?
    private(set) var identityError: String?
    private(set) var servers: [Server]
    private var models: [UUID: ServerModel] = [:]
    private let store = ServerStore()

    init() {
        servers = store.load()
        do {
            identity = try KeyStore.identity()
        } catch {
            identityError = error.localizedDescription
        }
    }

    func add(_ server: Server) {
        servers.append(server)
        store.save(servers)
    }

    func remove(_ server: Server) {
        servers.removeAll { $0.id == server.id }
        models.removeValue(forKey: server.id)?.disconnect()
        store.save(servers)
    }

    func model(for server: Server) -> ServerModel? {
        guard let identity else { return nil }
        if let model = models[server.id] { return model }
        let model = ServerModel(server: server, identity: identity)
        models[server.id] = model
        return model
    }

    /// The link does not survive the app being suspended; coming back
    /// links again where a screen still shows a server.
    func becameActive() {
        for model in models.values { model.reconnectIfDropped() }
    }
}

/// Pairing with a new server, from the address to the code the operator types.
@MainActor @Observable
final class PairingModel {
    enum Phase: Equatable {
        case editing
        case waiting(PairingCode)
        case failed(String)
    }

    var name = ""
    var address = ""
    var deviceName = "iPhone"
    private(set) var phase = Phase.editing
    private var task: Task<Void, Never>?

    var canPair: Bool {
        ServerAddress.normalized(address) != nil && !deviceName.trimmingCharacters(in: .whitespaces).isEmpty
    }

    func pair(with identity: Identity, then done: @escaping @MainActor (Server) -> Void) {
        guard let address = ServerAddress.normalized(address) else { return }
        let code = PairingCode.generate()
        let label = name.trimmingCharacters(in: .whitespaces).isEmpty ? address : name
        let deviceName = deviceName.trimmingCharacters(in: .whitespaces)
        phase = .waiting(code)
        task = Task {
            do {
                let fingerprint = try await identity.pair(address: address, name: deviceName, code: code)
                done(Server(name: label, address: address, fingerprint: fingerprint))
            } catch is CancellationError {
                phase = .editing
            } catch {
                phase = .failed(error.localizedDescription)
            }
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        phase = .editing
    }
}

/// One server's link and the sessions it drives.
@MainActor @Observable
final class ServerModel {
    enum State: Equatable {
        case idle
        case connecting
        case connected
        case failed(String)
    }

    let server: Server
    private let identity: Identity
    private(set) var state = State.idle
    private(set) var list = SessionList()
    private(set) var connection: Connection?
    private var listening: Task<Void, Never>?
    private var sessions: [String: SessionModel] = [:]

    init(server: Server, identity: Identity) {
        self.server = server
        self.identity = identity
    }

    func connect() {
        guard state != .connecting, state != .connected else { return }
        state = .connecting
        listening?.cancel()
        listening = Task {
            do {
                let connection = try await identity.connect(to: server)
                self.connection = connection
                state = .connected
                for model in sessions.values { model.attach(connection) }
                for try await reply in try connection.sessions().messages() {
                    list.apply(reply)
                }
                drop("The server ended the session list.")
            } catch is CancellationError {
            } catch {
                drop(error.localizedDescription)
            }
        }
    }

    func reconnectIfDropped() {
        if case .failed = state { connect() }
    }

    func disconnect() {
        listening?.cancel()
        listening = nil
        connection = nil
        state = .idle
    }

    func session(_ id: String) -> SessionModel {
        if let model = sessions[id] { return model }
        let model = SessionModel(id: id, server: self)
        sessions[id] = model
        if let connection { model.attach(connection) }
        return model
    }

    /// Starts a new session running `agent` in `dir` on the server.
    func start(agent: String, dir: String, name: String?, permissionMode: String?) -> SessionModel {
        let model = session(UUID().uuidString.lowercased())
        model.start(agent: agent, dir: dir, name: name, permissionMode: permissionMode)
        return model
    }

    private func drop(_ reason: String) {
        connection = nil
        state = .failed(reason)
        for model in sessions.values { model.detach(reason) }
    }
}

/// One session's conversation, and what the user sends it.
@MainActor @Observable
final class SessionModel {
    enum State: Equatable {
        case waitingForLink
        case live
        case failed(String)
    }

    let id: String
    private unowned let server: ServerModel
    private(set) var conversation = Conversation()
    private(set) var state = State.waitingForLink
    /// What the server refused, newest last, until the user dismisses it.
    private(set) var errors: [String] = []
    /// Requests sent and not yet answered, by id.
    private(set) var pending: Set<String> = []
    var draft = ""
    private var channel: Channel<SessionRequest, SessionReply>?
    private var listening: Task<Void, Never>?
    private var startOnAttach: SessionRequest?

    init(id: String, server: ServerModel) {
        self.id = id
        self.server = server
    }

    var summary: SessionSummary? { server.list.session(id) }

    var title: String {
        if let name = summary?.name, !name.isEmpty { return name }
        if let dir = summary?.dir { return (dir as NSString).lastPathComponent }
        return "New session"
    }

    /// The session's agent runs: it takes prompts.
    var running: Bool { summary?.running ?? (startOnAttach == nil && conversation.seq > 0) }

    func attach(_ connection: Connection) {
        listening?.cancel()
        do {
            let channel = try connection.session(id)
            self.channel = channel
            state = .live
            let from = conversation.resumeFrom
            let start = startOnAttach
            startOnAttach = nil
            listening = Task {
                do {
                    if let start { try await send(start, on: channel) }
                    try await channel.send(.subscribe(from: from))
                    for try await reply in channel.messages() {
                        receive(reply)
                    }
                    detach("The server ended the session's stream.")
                } catch is CancellationError {
                } catch {
                    detach(error.localizedDescription)
                }
            }
        } catch {
            detach(error.localizedDescription)
        }
    }

    func detach(_ reason: String) {
        listening?.cancel()
        listening = nil
        channel = nil
        pending.removeAll()
        state = .failed(reason)
    }

    func start(agent: String, dir: String, name: String?, permissionMode: String?) {
        let request = SessionRequest.start(
            id: requestID(), agent: agent, dir: dir, name: name?.isEmpty == false ? name : nil,
            permissionMode: permissionMode)
        if channel == nil {
            startOnAttach = request
        } else {
            perform(request)
        }
    }

    /// Starts the stopped session again, resuming its conversation in the
    /// permission mode it last ran in, for an agent that takes one.
    func resume() {
        guard let summary else { return }
        let permissionMode =
            Agent.askingPermissionMode(of: summary.agent) == nil ? nil : conversation.meta.permissionMode
        perform(
            .start(
                id: requestID(), agent: summary.agent, dir: summary.dir,
                resume: summary.conversation ?? conversation.meta.conversation, name: summary.name,
                permissionMode: permissionMode))
    }

    func sendDraft(delivery: Delivery?) {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        draft = ""
        perform(.prompt(id: requestID(), text: text, delivery: conversation.working ? delivery : nil))
    }

    func interrupt() {
        perform(.interrupt(id: requestID()))
    }

    func answer(_ ask: Ask, _ reply: Reply) {
        perform(.answer(id: requestID(), ask: ask.id, reply: reply))
    }

    func dismissErrors() {
        errors.removeAll()
    }

    private func perform(_ request: SessionRequest) {
        guard let channel else {
            errors.append("Not linked to the server.")
            return
        }
        Task {
            do {
                try await send(request, on: channel)
            } catch {
                if let id = request.id { pending.remove(id) }
                errors.append(error.localizedDescription)
            }
        }
    }

    private func send(_ request: SessionRequest, on channel: Channel<SessionRequest, SessionReply>) async throws {
        if let id = request.id { pending.insert(id) }
        try await channel.send(request)
    }

    private func receive(_ reply: SessionReply) {
        switch reply {
        case .done(let id): pending.remove(id)
        case .failed(let id, let error):
            pending.remove(id)
            errors.append(error)
        case .tui(let id, _, _): pending.remove(id)
        default: conversation.apply(reply)
        }
    }

    private func requestID() -> String {
        "ios-\(UUID().uuidString.lowercased())"
    }
}
