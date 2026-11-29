import AdroitProtocol

/// The sessions a server drives, from its `sessions` stream, in the order
/// they deserve attention.
public struct SessionList: Equatable, Sendable {
    public private(set) var sessions: [SessionSummary] = []
    /// Whether the server has listed its sessions yet.
    public private(set) var loaded = false

    public init() {}

    public mutating func apply(_ reply: SessionsReply) {
        switch reply {
        case .listed(let listed):
            sessions = listed
            loaded = true
        case .changed(let session):
            if let position = sessions.firstIndex(where: { $0.id == session.id }) {
                sessions[position] = session
            } else {
                sessions.append(session)
            }
        case .unknown: return
        }
        sessions.sort(by: Self.before)
    }

    public func session(_ id: String) -> SessionSummary? {
        sessions.first { $0.id == id }
    }

    private static func rank(_ session: SessionSummary) -> Int {
        if session.waiting { return 0 }
        if session.working { return 1 }
        if session.running { return 2 }
        return 3
    }

    private static func before(_ a: SessionSummary, _ b: SessionSummary) -> Bool {
        let (rankA, rankB) = (rank(a), rank(b))
        if rankA != rankB { return rankA < rankB }
        if a.last != b.last { return a.last > b.last }
        return a.id < b.id
    }
}
