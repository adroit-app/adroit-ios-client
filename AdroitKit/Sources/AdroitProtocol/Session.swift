import Foundation

/// One entry of a session's event log, as the `session/<id>` stream carries
/// it in an `event` reply.
public struct SessionEvent: Equatable, Sendable, Decodable {
    public var seq: UInt64
    public var at: UInt64
    public var kind: EventKind

    public init(seq: UInt64, at: UInt64, kind: EventKind) {
        self.seq = seq
        self.at = at
        self.kind = kind
    }

    public init(from decoder: Decoder) throws {
        let keys = try decoder.container(keyedBy: Key.self)
        seq = try keys.decode(UInt64.self, forKey: .seq)
        at = try keys.decode(UInt64.self, forKey: .at)
        kind = try EventKind(from: decoder)
    }

    private enum Key: String, CodingKey { case seq, at }
}

public enum EventKind: Equatable, Sendable, Decodable {
    case turnStarted(turn: String)
    case turnEnded(turn: String, usage: Usage?)
    case turnInterrupted(turn: String)
    case turnFailed(turn: String, error: String)
    case messageStarted(message: String, role: Role)
    case messageDelta(message: String, content: Content)
    case messageEnded(message: String)
    case toolCalled(tool: String, parent: String?, name: String, input: JSONValue)
    case toolFinished(tool: String, output: String, failed: Bool, diffs: [FileDiff])
    case asked(ask: String, question: Question)
    case askClosed(ask: String, answer: Reply?)
    case plan(source: PlanSource, items: [PlanItem])
    case queued(id: String, delivery: Delivery, text: String)
    case dequeued(id: String)
    case meta(Meta)
    case other(agent: String, raw: JSONValue)
    /// An event of a type newer than this app, kept whole to show as it came.
    case unknown(type: String, raw: JSONValue)

    private enum Key: String, CodingKey {
        case type, turn, usage, error, message, role, content, tool, parent, name, input
        case output, failed, diffs, ask, answer, source, items, id, delivery, text, agent, raw
    }

    public init(from decoder: Decoder) throws {
        let keys = try decoder.container(keyedBy: Key.self)
        let type = try keys.decode(String.self, forKey: .type)
        func string(_ key: Key) throws -> String { try keys.decode(String.self, forKey: key) }
        switch type {
        case "turn_started": self = .turnStarted(turn: try string(.turn))
        case "turn_ended":
            self = .turnEnded(turn: try string(.turn), usage: try keys.decodeIfPresent(Usage.self, forKey: .usage))
        case "turn_interrupted": self = .turnInterrupted(turn: try string(.turn))
        case "turn_failed": self = .turnFailed(turn: try string(.turn), error: try string(.error))
        case "message_started":
            self = .messageStarted(message: try string(.message), role: try keys.decode(Role.self, forKey: .role))
        case "message_delta":
            self = .messageDelta(
                message: try string(.message), content: try keys.decode(Content.self, forKey: .content))
        case "message_ended": self = .messageEnded(message: try string(.message))
        case "tool_called":
            self = .toolCalled(
                tool: try string(.tool),
                parent: try keys.decodeIfPresent(String.self, forKey: .parent),
                name: try string(.name),
                input: try keys.decodeIfPresent(JSONValue.self, forKey: .input) ?? .null)
        case "tool_finished":
            self = .toolFinished(
                tool: try string(.tool),
                output: try string(.output),
                failed: try keys.decodeIfPresent(Bool.self, forKey: .failed) ?? false,
                diffs: try keys.decodeIfPresent([FileDiff].self, forKey: .diffs) ?? [])
        case "asked": self = .asked(ask: try string(.ask), question: try Question(from: decoder))
        case "ask_closed":
            self = .askClosed(ask: try string(.ask), answer: try keys.decodeIfPresent(Reply.self, forKey: .answer))
        case "plan":
            self = .plan(
                source: try keys.decode(PlanSource.self, forKey: .source),
                items: try keys.decode([PlanItem].self, forKey: .items))
        case "queued":
            self = .queued(
                id: try string(.id), delivery: try keys.decode(Delivery.self, forKey: .delivery),
                text: try string(.text))
        case "dequeued": self = .dequeued(id: try string(.id))
        case "meta": self = .meta(try Meta(from: decoder))
        case "other":
            self = .other(
                agent: try string(.agent), raw: try keys.decodeIfPresent(JSONValue.self, forKey: .raw) ?? .null)
        default: self = .unknown(type: type, raw: try JSONValue(from: decoder))
        }
    }
}

public enum Role: String, Equatable, Sendable, Codable {
    case user, assistant
}

public enum Content: Equatable, Sendable, Decodable {
    case text(String)
    case thinking(String)
    case image(mediaType: String, data: String)
    case unknown(kind: String)

    private enum Key: String, CodingKey {
        case kind, text, data
        case mediaType = "media_type"
    }

    public init(from decoder: Decoder) throws {
        let keys = try decoder.container(keyedBy: Key.self)
        let kind = try keys.decode(String.self, forKey: .kind)
        switch kind {
        case "text": self = .text(try keys.decode(String.self, forKey: .text))
        case "thinking": self = .thinking(try keys.decode(String.self, forKey: .text))
        case "image":
            self = .image(
                mediaType: try keys.decode(String.self, forKey: .mediaType),
                data: try keys.decode(String.self, forKey: .data))
        default: self = .unknown(kind: kind)
        }
    }
}

public struct Usage: Equatable, Sendable, Decodable {
    public var inputTokens: UInt64
    public var outputTokens: UInt64
    public var cacheReadTokens: UInt64
    public var cacheWriteTokens: UInt64
    public var costUSD: Double?
    public var contextTokens: UInt64?
    public var contextLimit: UInt64?

    private enum Key: String, CodingKey {
        case inputTokens = "input_tokens"
        case outputTokens = "output_tokens"
        case cacheReadTokens = "cache_read_tokens"
        case cacheWriteTokens = "cache_write_tokens"
        case costUSD = "cost_usd"
        case contextTokens = "context_tokens"
        case contextLimit = "context_limit"
    }

    public init(from decoder: Decoder) throws {
        let keys = try decoder.container(keyedBy: Key.self)
        inputTokens = try keys.decode(UInt64.self, forKey: .inputTokens)
        outputTokens = try keys.decode(UInt64.self, forKey: .outputTokens)
        cacheReadTokens = try keys.decodeIfPresent(UInt64.self, forKey: .cacheReadTokens) ?? 0
        cacheWriteTokens = try keys.decodeIfPresent(UInt64.self, forKey: .cacheWriteTokens) ?? 0
        costUSD = try keys.decodeIfPresent(Double.self, forKey: .costUSD)
        contextTokens = try keys.decodeIfPresent(UInt64.self, forKey: .contextTokens)
        contextLimit = try keys.decodeIfPresent(UInt64.self, forKey: .contextLimit)
    }
}

public struct FileDiff: Equatable, Sendable, Decodable {
    public var path: String
    public var patch: String
    public var created: Bool
    public var deleted: Bool

    public init(path: String, patch: String, created: Bool, deleted: Bool) {
        self.path = path
        self.patch = patch
        self.created = created
        self.deleted = deleted
    }

    private enum Key: String, CodingKey { case path, patch, created, deleted }

    public init(from decoder: Decoder) throws {
        let keys = try decoder.container(keyedBy: Key.self)
        path = try keys.decode(String.self, forKey: .path)
        patch = try keys.decode(String.self, forKey: .patch)
        created = try keys.decodeIfPresent(Bool.self, forKey: .created) ?? false
        deleted = try keys.decodeIfPresent(Bool.self, forKey: .deleted) ?? false
    }
}

/// What an agent waits on the user for. A session waits on the user while,
/// and only while, an ask is open.
public enum Question: Equatable, Sendable, Decodable {
    case permission(tool: String, summary: String)
    case choice(prompt: String, options: [String], multiple: Bool)
    case input(prompt: String)
    case unknown(question: String)

    private enum Key: String, CodingKey { case question, tool, summary, prompt, options, multiple }

    public init(from decoder: Decoder) throws {
        let keys = try decoder.container(keyedBy: Key.self)
        let question = try keys.decode(String.self, forKey: .question)
        switch question {
        case "permission":
            self = .permission(
                tool: try keys.decode(String.self, forKey: .tool),
                summary: try keys.decode(String.self, forKey: .summary))
        case "choice":
            self = .choice(
                prompt: try keys.decode(String.self, forKey: .prompt),
                options: try keys.decode([String].self, forKey: .options),
                multiple: try keys.decodeIfPresent(Bool.self, forKey: .multiple) ?? false)
        case "input": self = .input(prompt: try keys.decode(String.self, forKey: .prompt))
        default: self = .unknown(question: question)
        }
    }
}

public enum Reply: Equatable, Sendable, Codable {
    case allow(always: Bool)
    case deny(reason: String?)
    case chosen([Int])
    case text(String)

    private enum Key: String, CodingKey { case reply, always, reason, indices, text }

    public init(from decoder: Decoder) throws {
        let keys = try decoder.container(keyedBy: Key.self)
        let reply = try keys.decode(String.self, forKey: .reply)
        switch reply {
        case "allow": self = .allow(always: try keys.decodeIfPresent(Bool.self, forKey: .always) ?? false)
        case "deny": self = .deny(reason: try keys.decodeIfPresent(String.self, forKey: .reason))
        case "chosen": self = .chosen(try keys.decode([Int].self, forKey: .indices))
        case "text": self = .text(try keys.decode(String.self, forKey: .text))
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .reply, in: keys, debugDescription: "no reply is named \(reply)")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var keys = encoder.container(keyedBy: Key.self)
        switch self {
        case .allow(let always):
            try keys.encode("allow", forKey: .reply)
            try keys.encode(always, forKey: .always)
        case .deny(let reason):
            try keys.encode("deny", forKey: .reply)
            try keys.encodeIfPresent(reason, forKey: .reason)
        case .chosen(let indices):
            try keys.encode("chosen", forKey: .reply)
            try keys.encode(indices, forKey: .indices)
        case .text(let text):
            try keys.encode("text", forKey: .reply)
            try keys.encode(text, forKey: .text)
        }
    }
}

public enum PlanSource: String, Equatable, Sendable, Codable {
    case agent, timeline
}

public struct PlanItem: Equatable, Sendable, Codable {
    public var title: String
    public var status: PlanStatus

    public init(title: String, status: PlanStatus) {
        self.title = title
        self.status = status
    }
}

public enum PlanStatus: String, Equatable, Sendable, Codable {
    case pending
    case inProgress = "in_progress"
    case completed
}

/// How a prompt sent while a turn runs reaches the agent: into the turn
/// (steer), or after it (follow-up).
public enum Delivery: String, Equatable, Sendable, Codable {
    case steer
    case followUp = "follow_up"
}

public struct Meta: Equatable, Sendable, Decodable {
    public var model: String?
    public var permissionMode: String?
    public var commands: [String]?
    public var conversation: String?

    public init(
        model: String? = nil, permissionMode: String? = nil, commands: [String]? = nil, conversation: String? = nil
    ) {
        self.model = model
        self.permissionMode = permissionMode
        self.commands = commands
        self.conversation = conversation
    }

    private enum Key: String, CodingKey {
        case model, commands, conversation
        case permissionMode = "permission_mode"
    }

    public init(from decoder: Decoder) throws {
        let keys = try decoder.container(keyedBy: Key.self)
        model = try keys.decodeIfPresent(String.self, forKey: .model)
        permissionMode = try keys.decodeIfPresent(String.self, forKey: .permissionMode)
        commands = try keys.decodeIfPresent([String].self, forKey: .commands)
        conversation = try keys.decodeIfPresent(String.self, forKey: .conversation)
    }
}

/// What a client asks on a `session/<id>` stream.
public enum SessionRequest: Equatable, Sendable, Codable {
    case start(
        id: String, agent: String, dir: String, model: String? = nil, resume: String? = nil, name: String? = nil,
        permissionMode: String? = nil)
    case stop(id: String)
    case subscribe(from: UInt64)
    case prompt(id: String, text: String, delivery: Delivery? = nil)
    case interrupt(id: String)
    case answer(id: String, ask: String, reply: Reply)
    case tui(id: String)

    private enum Key: String, CodingKey {
        case op, id, agent, dir, model, resume, name
        case permissionMode = "permission_mode"
        case from, text, delivery, ask, reply
    }

    public init(from decoder: Decoder) throws {
        let keys = try decoder.container(keyedBy: Key.self)
        let op = try keys.decode(String.self, forKey: .op)
        func string(_ key: Key) throws -> String { try keys.decode(String.self, forKey: key) }
        func optional(_ key: Key) throws -> String? { try keys.decodeIfPresent(String.self, forKey: key) }
        switch op {
        case "start":
            self = .start(
                id: try string(.id), agent: try string(.agent), dir: try string(.dir),
                model: try optional(.model), resume: try optional(.resume), name: try optional(.name),
                permissionMode: try optional(.permissionMode))
        case "stop": self = .stop(id: try string(.id))
        case "subscribe": self = .subscribe(from: try keys.decode(UInt64.self, forKey: .from))
        case "prompt":
            self = .prompt(
                id: try string(.id), text: try string(.text),
                delivery: try keys.decodeIfPresent(Delivery.self, forKey: .delivery))
        case "interrupt": self = .interrupt(id: try string(.id))
        case "answer":
            self = .answer(
                id: try string(.id), ask: try string(.ask), reply: try keys.decode(Reply.self, forKey: .reply))
        case "tui": self = .tui(id: try string(.id))
        default:
            throw DecodingError.dataCorruptedError(forKey: .op, in: keys, debugDescription: "no request is named \(op)")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var keys = encoder.container(keyedBy: Key.self)
        switch self {
        case .start(let id, let agent, let dir, let model, let resume, let name, let permissionMode):
            try keys.encode("start", forKey: .op)
            try keys.encode(id, forKey: .id)
            try keys.encode(agent, forKey: .agent)
            try keys.encode(dir, forKey: .dir)
            try keys.encodeIfPresent(model, forKey: .model)
            try keys.encodeIfPresent(resume, forKey: .resume)
            try keys.encodeIfPresent(name, forKey: .name)
            try keys.encodeIfPresent(permissionMode, forKey: .permissionMode)
        case .stop(let id):
            try keys.encode("stop", forKey: .op)
            try keys.encode(id, forKey: .id)
        case .subscribe(let from):
            try keys.encode("subscribe", forKey: .op)
            try keys.encode(from, forKey: .from)
        case .prompt(let id, let text, let delivery):
            try keys.encode("prompt", forKey: .op)
            try keys.encode(id, forKey: .id)
            try keys.encode(text, forKey: .text)
            try keys.encodeIfPresent(delivery, forKey: .delivery)
        case .interrupt(let id):
            try keys.encode("interrupt", forKey: .op)
            try keys.encode(id, forKey: .id)
        case .answer(let id, let ask, let reply):
            try keys.encode("answer", forKey: .op)
            try keys.encode(id, forKey: .id)
            try keys.encode(ask, forKey: .ask)
            try keys.encode(reply, forKey: .reply)
        case .tui(let id):
            try keys.encode("tui", forKey: .op)
            try keys.encode(id, forKey: .id)
        }
    }

    /// The id the server's `done` or `failed` reply names, if it answers one.
    public var id: String? {
        switch self {
        case .start(let id, _, _, _, _, _, _), .stop(let id), .prompt(let id, _, _), .interrupt(let id),
            .answer(let id, _, _), .tui(let id):
            id
        case .subscribe: nil
        }
    }
}

/// What the server says on a `session/<id>` stream.
public enum SessionReply: Equatable, Sendable, Decodable {
    case event(SessionEvent)
    /// The log no longer holds what was asked for; it starts at `first`.
    case truncated(first: UInt64)
    /// Every event the log held when the subscription began has been sent,
    /// up to `last`; what follows arrives as it happens.
    case caughtUp(last: UInt64)
    case done(id: String)
    case failed(id: String, error: String)
    case tui(id: String, dir: String, command: [String])
    case unknown(String)

    private enum Key: String, CodingKey { case op, first, last, id, error, dir, command }

    public init(from decoder: Decoder) throws {
        let keys = try decoder.container(keyedBy: Key.self)
        let op = try keys.decode(String.self, forKey: .op)
        switch op {
        case "event": self = .event(try SessionEvent(from: decoder))
        case "truncated": self = .truncated(first: try keys.decode(UInt64.self, forKey: .first))
        case "caught_up": self = .caughtUp(last: try keys.decode(UInt64.self, forKey: .last))
        case "done": self = .done(id: try keys.decode(String.self, forKey: .id))
        case "failed":
            self = .failed(
                id: try keys.decode(String.self, forKey: .id), error: try keys.decode(String.self, forKey: .error))
        case "tui":
            self = .tui(
                id: try keys.decode(String.self, forKey: .id), dir: try keys.decode(String.self, forKey: .dir),
                command: try keys.decode([String].self, forKey: .command))
        default: self = .unknown(op)
        }
    }
}

/// A session the server drives, as the `sessions` stream lists it.
public struct SessionSummary: Equatable, Sendable, Identifiable, Decodable {
    public var id: String
    public var agent: String
    public var dir: String
    public var name: String?
    public var conversation: String?
    public var running: Bool
    public var working: Bool
    public var waiting: Bool
    /// The sequence number of the session's last event.
    public var last: UInt64

    public init(
        id: String, agent: String, dir: String, name: String? = nil, conversation: String? = nil,
        running: Bool, working: Bool, waiting: Bool, last: UInt64
    ) {
        self.id = id
        self.agent = agent
        self.dir = dir
        self.name = name
        self.conversation = conversation
        self.running = running
        self.working = working
        self.waiting = waiting
        self.last = last
    }
}

/// What the server says on the `sessions` stream: the list first, then each
/// change.
public enum SessionsReply: Equatable, Sendable, Decodable {
    case listed([SessionSummary])
    case changed(SessionSummary)
    case unknown(String)

    private enum Key: String, CodingKey { case op, sessions, session }

    public init(from decoder: Decoder) throws {
        let keys = try decoder.container(keyedBy: Key.self)
        let op = try keys.decode(String.self, forKey: .op)
        switch op {
        case "listed": self = .listed(try keys.decode([SessionSummary].self, forKey: .sessions))
        case "changed": self = .changed(try keys.decode(SessionSummary.self, forKey: .session))
        default: self = .unknown(op)
        }
    }
}
