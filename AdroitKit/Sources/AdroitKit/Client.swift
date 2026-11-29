import AdroitLink
import AdroitProtocol
import Foundation

/// A server this phone has paired with.
public struct Server: Equatable, Hashable, Sendable, Codable, Identifiable {
    public var id: UUID
    public var name: String
    /// `host:port` of the server's gateway.
    public var address: String
    /// The fingerprint of the server's key, learnt when pairing.
    public var fingerprint: String

    public init(id: UUID = UUID(), name: String, address: String, fingerprint: String) {
        self.id = id
        self.name = name
        self.address = address
        self.fingerprint = fingerprint
    }
}

public struct ClientError: Error, LocalizedError, Sendable {
    public var message: String

    public var errorDescription: String? { message }

    static func from(_ error: Error) -> ClientError {
        if let error = error as? ClientError { return error }
        if let error = error as? LinkError, case .Failed(let message) = error {
            return ClientError(message: message)
        }
        return ClientError(message: error.localizedDescription)
    }
}

/// This phone's key, as the link knows it.
public struct Identity: Sendable {
    let key: Key

    public init(secret: Data) throws {
        do {
            key = try Key.fromSecret(secret: secret)
        } catch {
            throw ClientError.from(error)
        }
    }

    public static func generate() -> (identity: Identity, secret: Data) {
        let key = Key.generate()
        return (Identity(key: key), key.secret())
    }

    private init(key: Key) {
        self.key = key
    }

    public var fingerprint: String { key.fingerprint() }

    /// Pairs with the server at `address` as `name`, proving `code`, and
    /// returns the server's fingerprint. It returns once the operator has
    /// typed the code on the server.
    public func pair(address: String, name: String, code: PairingCode) async throws -> String {
        do {
            return try await AdroitLink.pair(address: address, key: key, name: name, code: code.digits)
        } catch {
            throw ClientError.from(error)
        }
    }

    public func connect(to server: Server) async throws -> Connection {
        do {
            let link = try await AdroitLink.connect(address: server.address, key: key, server: server.fingerprint)
            return Connection(link: link)
        } catch {
            throw ClientError.from(error)
        }
    }
}

/// One link to a server.
public final class Connection: Sendable {
    let link: Link

    init(link: Link) {
        self.link = link
    }

    /// The sessions the server drives: the list first, then each change.
    public func sessions() throws -> Channel<Never, SessionsReply> {
        try open("sessions")
    }

    /// The stream of session `id`, for its event log and requests about it.
    public func session(_ id: String) throws -> Channel<SessionRequest, SessionReply> {
        try open("session/\(id)")
    }

    private func open<Out, In>(_ name: String) throws -> Channel<Out, In> {
        do {
            return Channel(stream: try link.open(name: name))
        } catch {
            throw ClientError.from(error)
        }
    }
}

/// A stream whose messages are JSON objects: `Out` sent, `In` received.
public final class Channel<Out: Encodable & Sendable, In: Decodable & Sendable>: Sendable {
    let stream: LinkStream

    init(stream: LinkStream) {
        self.stream = stream
    }

    public func send(_ message: Out) async throws {
        do {
            try await stream.send(message: try JSONEncoder().encode(message))
        } catch {
            throw ClientError.from(error)
        }
    }

    /// Every message until the server ends the stream. A message that does
    /// not decode ends it with that error.
    public func messages() -> AsyncThrowingStream<In, Error> {
        let stream = self.stream
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    while let data = try await stream.recv() {
                        continuation.yield(try JSONDecoder().decode(In.self, from: data))
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: ClientError.from(error))
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    public func finish() {
        stream.finish()
    }
}
