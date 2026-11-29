import AdroitProtocol

public struct Message: Equatable, Sendable, Identifiable {
    public var id: String
    public var role: Role
    public var text: String = ""
    public var thinking: String = ""
    public var images: [Image] = []
    public var ended: Bool = false

    public struct Image: Equatable, Sendable {
        public var mediaType: String
        public var data: String
    }
}

public struct Tool: Equatable, Sendable, Identifiable {
    public var id: String
    public var parent: String?
    public var name: String
    public var input: JSONValue
    public var result: Result?

    public struct Result: Equatable, Sendable {
        public var output: String
        public var failed: Bool
        public var diffs: [FileDiff]
    }

    /// The one line that says what the call does, when its input names it.
    public var summary: String? {
        for key in ["command", "path", "file_path", "pattern", "url", "query", "description", "prompt"] {
            if let value = input[key]?.string, !value.isEmpty { return value }
        }
        return nil
    }
}

public struct Ask: Equatable, Sendable, Identifiable {
    public var id: String
    public var question: Question
    public var closed: Bool = false
    public var answer: Reply?
}

public struct TurnMark: Equatable, Sendable {
    public var turn: String
    public var outcome: Outcome

    public enum Outcome: Equatable, Sendable {
        case interrupted
        case failed(String)
    }
}

/// An event that fits no common shape: an agent's own, or one newer than
/// this app.
public struct RawEvent: Equatable, Sendable {
    public var seq: UInt64
    public var label: String
    public var raw: JSONValue
}

public struct Queued: Equatable, Sendable, Identifiable {
    public var id: String
    public var delivery: Delivery
    public var text: String
}

/// One part of a conversation, in the order the log told it.
public enum Item: Equatable, Sendable, Identifiable {
    case message(Message)
    case tool(Tool)
    case ask(Ask)
    case turn(TurnMark)
    case raw(RawEvent)

    public var id: String {
        switch self {
        case .message(let message): "message/\(message.id)"
        case .tool(let tool): "tool/\(tool.id)"
        case .ask(let ask): "ask/\(ask.id)"
        case .turn(let mark): "turn/\(mark.turn)"
        case .raw(let event): "raw/\(event.seq)"
        }
    }
}

/// What a screen shows as one row: an item, or a run of events that fit no
/// common shape, which would otherwise crowd out the conversation.
public enum Block: Equatable, Sendable, Identifiable {
    case item(Item)
    case raws([RawEvent])

    public var id: String {
        switch self {
        case .item(let item): item.id
        case .raws(let events): "raw/\(events.first?.seq ?? 0)"
        }
    }
}

/// A session's conversation, built from its event log.
public struct Conversation: Equatable, Sendable {
    public private(set) var seq: UInt64 = 0
    public private(set) var items: [Item] = []
    public private(set) var turn: String?
    public private(set) var plan: [PlanItem]?
    public private(set) var meta = Meta()
    public private(set) var usage: Usage?
    public private(set) var queued: [Queued] = []
    /// Set when the server's log no longer reaches back to the start.
    public private(set) var truncatedBefore: UInt64?
    /// Set once the server has sent what its log held when the view
    /// subscribed.
    public private(set) var caughtUp = false
    private var index: [String: Int] = [:]

    public init() {}

    public var working: Bool { turn != nil }

    public var openAsks: [Ask] {
        items.compactMap { item in
            guard case .ask(let ask) = item, !ask.closed else { return nil }
            return ask
        }
    }

    /// A session waits on the user while, and only while, an ask is open.
    public var waitsOnTheUser: Bool { !openAsks.isEmpty }

    /// The `from` of the subscription that picks up after what was applied.
    public var resumeFrom: UInt64 { seq + 1 }

    public mutating func apply(_ reply: SessionReply) {
        switch reply {
        case .event(let event): apply(event)
        case .truncated(let first): truncatedBefore = first
        case .caughtUp: caughtUp = true
        case .done, .failed, .tui, .unknown: break
        }
    }

    public mutating func apply(_ event: SessionEvent) {
        guard event.seq > seq else { return }
        seq = event.seq
        switch event.kind {
        case .turnStarted(let turn): self.turn = turn
        case .turnEnded(let turn, let usage):
            if let usage { self.usage = usage }
            end(turn)
        case .turnInterrupted(let turn):
            end(turn)
            append(.turn(TurnMark(turn: turn, outcome: .interrupted)))
        case .turnFailed(let turn, let error):
            end(turn)
            append(.turn(TurnMark(turn: turn, outcome: .failed(error))))
        case .messageStarted(let message, let role):
            if index["message/\(message)"] == nil { append(.message(Message(id: message, role: role))) }
        case .messageDelta(let message, let content):
            updateMessage(message) { message in
                switch content {
                case .text(let text): message.text += text
                case .thinking(let text): message.thinking += text
                case .image(let mediaType, let data): message.images.append(.init(mediaType: mediaType, data: data))
                case .unknown: break
                }
            }
        case .messageEnded(let message): updateMessage(message) { $0.ended = true }
        case .toolCalled(let tool, let parent, let name, let input):
            append(.tool(Tool(id: tool, parent: parent, name: name, input: input)))
        case .toolFinished(let tool, let output, let failed, let diffs):
            let result = Tool.Result(output: output, failed: failed, diffs: diffs)
            if let position = index["tool/\(tool)"], case .tool(var call) = items[position] {
                call.result = result
                items[position] = .tool(call)
            } else {
                append(.tool(Tool(id: tool, name: "tool", input: .null, result: result)))
            }
        case .asked(let ask, let question):
            append(.ask(Ask(id: ask, question: question)))
        case .askClosed(let ask, let answer):
            if let position = index["ask/\(ask)"], case .ask(var open) = items[position] {
                open.closed = true
                open.answer = answer
                items[position] = .ask(open)
            }
        case .plan(_, let items): plan = items
        case .queued(let id, let delivery, let text): queued.append(Queued(id: id, delivery: delivery, text: text))
        case .dequeued(let id): queued.removeAll { $0.id == id }
        case .meta(let next):
            meta.model = next.model ?? meta.model
            meta.permissionMode = next.permissionMode ?? meta.permissionMode
            meta.commands = next.commands ?? meta.commands
            meta.conversation = next.conversation ?? meta.conversation
        case .other(let agent, let raw): append(.raw(RawEvent(seq: event.seq, label: agent, raw: raw)))
        case .unknown(let type, let raw): append(.raw(RawEvent(seq: event.seq, label: type, raw: raw)))
        }
    }

    public var blocks: [Block] {
        var blocks: [Block] = []
        for item in items {
            if case .raw(let event) = item {
                if case .raws(let run) = blocks.last {
                    blocks[blocks.count - 1] = .raws(run + [event])
                } else {
                    blocks.append(.raws([event]))
                }
            } else {
                blocks.append(.item(item))
            }
        }
        return blocks
    }

    /// How deep `tool` sits under the tools it was called inside.
    public func depth(of tool: Tool) -> Int {
        var depth = 0
        var parent = tool.parent
        while let id = parent, let position = index["tool/\(id)"], case .tool(let outer) = items[position], depth < 16 {
            depth += 1
            parent = outer.parent
        }
        return depth
    }

    private mutating func end(_ turn: String) {
        if self.turn == turn { self.turn = nil }
    }

    private mutating func append(_ item: Item) {
        if let position = index[item.id] {
            items[position] = item
        } else {
            index[item.id] = items.count
            items.append(item)
        }
    }

    private mutating func updateMessage(_ id: String, _ change: (inout Message) -> Void) {
        if index["message/\(id)"] == nil { append(.message(Message(id: id, role: .assistant))) }
        guard let position = index["message/\(id)"], case .message(var message) = items[position] else { return }
        change(&message)
        items[position] = .message(message)
    }
}
