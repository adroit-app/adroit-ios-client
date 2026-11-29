import AdroitProtocol
import Testing

@testable import AdroitKit

private func applying(_ kinds: [EventKind]) -> Conversation {
    var conversation = Conversation()
    for (index, kind) in kinds.enumerated() {
        conversation.apply(.event(SessionEvent(seq: UInt64(index + 1), at: 0, kind: kind)))
    }
    return conversation
}

@Suite struct ConversationMessages {
    @Test func aMessageJoinsItsStreamedTextAndThinkingApart() {
        let conversation = applying([
            .messageStarted(message: "m", role: .assistant),
            .messageDelta(message: "m", content: .text("Read")),
            .messageDelta(message: "m", content: .thinking("stale")),
            .messageDelta(message: "m", content: .text("ing.")),
        ])
        #expect(
            conversation.items == [
                .message(Message(id: "m", role: .assistant, text: "Reading.", thinking: "stale", ended: false))
            ])
    }

    @Test func aMessageEndsWhenItsEndArrives() {
        let conversation = applying([
            .messageStarted(message: "m", role: .user),
            .messageDelta(message: "m", content: .text("Fix it.")),
            .messageEnded(message: "m"),
        ])
        #expect(conversation.items == [.message(Message(id: "m", role: .user, text: "Fix it.", ended: true))])
    }

    @Test func aDeltaForAMessageNeverStartedStartsAnAssistantMessage() {
        let conversation = applying([.messageDelta(message: "m", content: .text("Hi"))])
        #expect(conversation.items == [.message(Message(id: "m", role: .assistant, text: "Hi", ended: false))])
    }
}

@Suite struct ConversationTools {
    @Test func aToolsResultJoinsItsCall() {
        let diff = FileDiff(path: "a.rs", patch: "+b", created: true, deleted: false)
        let conversation = applying([
            .toolCalled(tool: "c", parent: nil, name: "Bash", input: .object(["command": .string("ls")])),
            .toolFinished(tool: "c", output: "a.rs", failed: false, diffs: [diff]),
        ])
        #expect(
            conversation.items == [
                .tool(
                    Tool(
                        id: "c", parent: nil, name: "Bash", input: .object(["command": .string("ls")]),
                        result: Tool.Result(output: "a.rs", failed: false, diffs: [diff])))
            ])
    }

    @Test func aToolCalledInsideAnotherKeepsItsParent() {
        let conversation = applying([
            .toolCalled(tool: "c1", parent: nil, name: "Task", input: .null),
            .toolCalled(tool: "c2", parent: "c1", name: "Read", input: .null),
        ])
        guard case .tool(let inner) = conversation.items[1] else {
            Issue.record("the second item is a tool")
            return
        }
        #expect(inner.parent == "c1")
        #expect(conversation.depth(of: inner) == 1)
    }
}

@Suite struct ConversationAsks {
    @Test func anAskIsOpenUntilItCloses() {
        var conversation = applying([
            .turnStarted(turn: "t"),
            .asked(ask: "a", question: .permission(tool: "Bash", summary: "rm -rf target")),
        ])
        #expect(conversation.openAsks.map(\.id) == ["a"])
        #expect(conversation.waitsOnTheUser)
        conversation.apply(
            .event(SessionEvent(seq: 3, at: 0, kind: .askClosed(ask: "a", answer: .allow(always: false)))))
        #expect(conversation.openAsks.isEmpty)
        #expect(!conversation.waitsOnTheUser)
        #expect(
            conversation.items.last
                == .ask(
                    Ask(
                        id: "a", question: .permission(tool: "Bash", summary: "rm -rf target"), closed: true,
                        answer: .allow(always: false))))
    }
}

@Suite struct ConversationTurns {
    @Test func aSessionWorksFromATurnsStartToItsEnd() {
        var conversation = applying([.turnStarted(turn: "t")])
        #expect(conversation.working)
        conversation.apply(.event(SessionEvent(seq: 2, at: 0, kind: .turnEnded(turn: "t", usage: nil))))
        #expect(!conversation.working)
    }

    @Test func aFailedOrInterruptedTurnLeavesAMarkInTheConversation() {
        let conversation = applying([
            .turnStarted(turn: "t1"), .turnInterrupted(turn: "t1"),
            .turnStarted(turn: "t2"), .turnFailed(turn: "t2", error: "rate limited"),
        ])
        #expect(
            conversation.items == [
                .turn(TurnMark(turn: "t1", outcome: .interrupted)),
                .turn(TurnMark(turn: "t2", outcome: .failed("rate limited"))),
            ])
        #expect(!conversation.working)
    }
}

@Suite struct ConversationState {
    @Test func anEventAlreadyAppliedChangesNothing() {
        var conversation = applying([.messageDelta(message: "m", content: .text("a"))])
        conversation.apply(.event(SessionEvent(seq: 1, at: 0, kind: .messageDelta(message: "m", content: .text("a")))))
        #expect(conversation.items == [.message(Message(id: "m", role: .assistant, text: "a", ended: false))])
        #expect(conversation.seq == 1)
    }

    @Test func theNextSubscriptionStartsAfterTheLastEventApplied() {
        let conversation = applying([.turnStarted(turn: "t"), .turnEnded(turn: "t", usage: nil)])
        #expect(conversation.resumeFrom == 3)
        #expect(Conversation().resumeFrom == 1)
    }

    @Test func theLatestPlanAndMetaAreKept() {
        let conversation = applying([
            .plan(source: .agent, items: [PlanItem(title: "a", status: .pending)]),
            .plan(source: .agent, items: [PlanItem(title: "a", status: .completed)]),
            .meta(Meta(model: "gpt-5.5")),
            .meta(Meta(permissionMode: "on-request", conversation: "c")),
        ])
        #expect(conversation.plan == [PlanItem(title: "a", status: .completed)])
        #expect(conversation.meta == Meta(model: "gpt-5.5", permissionMode: "on-request", conversation: "c"))
        #expect(conversation.items.isEmpty)
    }

    @Test func aQueuedPromptStaysQueuedUntilDequeued() {
        let conversation = applying([
            .queued(id: "q1", delivery: .followUp, text: "Then push."),
            .queued(id: "q2", delivery: .steer, text: "Stop."),
            .dequeued(id: "q1"),
        ])
        #expect(conversation.queued == [Queued(id: "q2", delivery: .steer, text: "Stop.")])
    }

    @Test func theConversationHasLoadedOnceTheSubscriptionCatchesUp() {
        var conversation = applying([.turnStarted(turn: "t")])
        #expect(!conversation.caughtUp)
        conversation.apply(.caughtUp(last: 1))
        #expect(conversation.caughtUp)
    }

    @Test func aTruncatedLogIsMarkedWhereItBegins() {
        var conversation = Conversation()
        conversation.apply(.truncated(first: 100))
        #expect(conversation.truncatedBefore == 100)
    }

    @Test func anEventTheAppDoesNotKnowIsShownAsItCame() {
        let conversation = applying([
            .other(agent: "codex", raw: .object(["method": .string("thread/compacted")])),
            .unknown(type: "compacted", raw: .null),
        ])
        #expect(
            conversation.items == [
                .raw(RawEvent(seq: 1, label: "codex", raw: .object(["method": .string("thread/compacted")]))),
                .raw(RawEvent(seq: 2, label: "compacted", raw: .null)),
            ])
    }
}

@Suite struct ConversationBlocks {
    @Test func eventsThatFitNoCommonShapeAreShownTogetherWhereTheyFollowEachOther() {
        let conversation = applying([
            .other(agent: "codex", raw: .null),
            .other(agent: "codex", raw: .null),
            .messageDelta(message: "m", content: .text("Hi")),
            .unknown(type: "compacted", raw: .null),
        ])
        #expect(conversation.blocks.map(\.id) == ["raw/1", "message/m", "raw/4"])
        guard case .raws(let first) = conversation.blocks[0] else {
            Issue.record("the first block holds the raw events")
            return
        }
        #expect(first.map(\.seq) == [1, 2])
    }
}
