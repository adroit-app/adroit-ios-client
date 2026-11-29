import Foundation
import Testing

@testable import AdroitProtocol

/// The vectors adroit-link writes for every kind of session message, at the
/// revision this app builds the link from.
private let vectors: [String: [JSONValue]] = {
    let url = Bundle.module.url(forResource: "protocol", withExtension: "json")!
    let data = try! Data(contentsOf: url)
    let object = try! JSONDecoder().decode([String: JSONValue].self, from: data)
    return object.mapValues { value in
        guard case .array(let items) = value else { fatalError("a vector set is an array") }
        return items
    }
}()

private func encoded(_ value: JSONValue) throws -> Data {
    try JSONEncoder().encode(value)
}

@Suite struct Vectors {
    @Test func everySessionEventIsOneTheAppKnows() throws {
        for vector in vectors["session_event"]! {
            let event = try JSONDecoder().decode(SessionEvent.self, from: encoded(vector))
            if case .unknown(let type, _) = event.kind {
                Issue.record("\(type) was not read as a known event")
            }
        }
    }

    @Test func everySessionReplyIsOneTheAppKnows() throws {
        for vector in vectors["session_reply"]! {
            let reply = try JSONDecoder().decode(SessionReply.self, from: encoded(vector))
            if case .unknown(let op) = reply {
                Issue.record("\(op) was not read as a known reply")
            }
        }
    }

    @Test func everySessionsReplyIsOneTheAppKnows() throws {
        for vector in vectors["sessions_reply"]! {
            let reply = try JSONDecoder().decode(SessionsReply.self, from: encoded(vector))
            if case .unknown(let op) = reply {
                Issue.record("\(op) was not read as a known reply")
            }
        }
    }

    @Test func everySessionRequestIsWrittenAsTheVectorWritesIt() throws {
        for vector in vectors["session_request"]! {
            let request = try JSONDecoder().decode(SessionRequest.self, from: encoded(vector))
            let written = try JSONDecoder().decode(
                JSONValue.self, from: JSONEncoder().encode(request))
            #expect(written == vector)
        }
    }

    @Test func eventsCarryWhatTheVectorsSay() throws {
        let events = try vectors["session_event"]!.map {
            try JSONDecoder().decode(SessionEvent.self, from: encoded($0))
        }
        #expect(events[0] == SessionEvent(seq: 1, at: 1_764_374_400_000, kind: .turnStarted(turn: "t1")))
        #expect(events[2].kind == .messageDelta(message: "m1", content: .text("Reading the tests.")))
        #expect(events[3].kind == .messageDelta(message: "m1", content: .thinking("The fixture is stale.")))
        #expect(
            events[6].kind
                == .toolCalled(
                    tool: "c2", parent: "c1", name: "Read", input: .object(["path": .string("src/lib.rs")])))
        #expect(
            events[8].kind
                == .toolFinished(
                    tool: "c1", output: "", failed: true,
                    diffs: [
                        FileDiff(path: "src/lib.rs", patch: "@@ -1 +1 @@\n-a\n+b\n", created: false, deleted: false)
                    ]))
        #expect(
            events[9].kind == .asked(ask: "a1", question: .permission(tool: "Bash", summary: "rm -rf target")))
        #expect(events[10].kind == .askClosed(ask: "a1", answer: .allow(always: false)))
        #expect(
            events[11].kind
                == .asked(
                    ask: "a2", question: .choice(prompt: "Which branch?", options: ["main", "dev"], multiple: false)))
        #expect(events[12].kind == .askClosed(ask: "a2", answer: .chosen([1])))
        #expect(events[14].kind == .askClosed(ask: "a3", answer: nil))
        #expect(
            events[15].kind
                == .plan(
                    source: .agent,
                    items: [
                        PlanItem(title: "Fix the fixture", status: .inProgress),
                        PlanItem(title: "Run the tests", status: .pending),
                    ]))
        #expect(events[16].kind == .queued(id: "q1", delivery: .followUp, text: "Then push."))
        #expect(
            events[18].kind
                == .meta(
                    Meta(
                        model: "gpt-5.5", permissionMode: "on-request", commands: ["/review"],
                        conversation: "019a-thread")))
        #expect(events[22].kind == .turnFailed(turn: "t3", error: "rate limited"))
        guard case .turnEnded(_, let usage?) = events[20].kind else {
            Issue.record("a turn's end carries its usage")
            return
        }
        #expect(usage.contextTokens == 48000)
        #expect(usage.contextLimit == 200_000)
    }

    @Test func aSessionSummaryCarriesHowTheSessionStands() throws {
        let reply = try JSONDecoder().decode(SessionsReply.self, from: encoded(vectors["sessions_reply"]![0]))
        #expect(
            reply
                == .listed([
                    SessionSummary(
                        id: "s1", agent: "codex", dir: "/work", name: "fix the fixture",
                        conversation: "019a-thread", running: true, working: false, waiting: true, last: 42)
                ]))
    }
}

@Suite struct Unknown {
    @Test func anEventOfATypeTheAppDoesNotKnowIsKeptAsItCame() throws {
        let data = Data(#"{"seq":3,"at":5,"type":"compacted","tokens":10}"#.utf8)
        let event = try JSONDecoder().decode(SessionEvent.self, from: data)
        #expect(event.seq == 3)
        guard case .unknown(let type, let raw) = event.kind else {
            Issue.record("read as a known event")
            return
        }
        #expect(type == "compacted")
        #expect(raw["tokens"] == .number(10))
    }

    @Test func aReplyOfAnOpTheAppDoesNotKnowIsSkipped() throws {
        let reply = try JSONDecoder().decode(SessionReply.self, from: Data(#"{"op":"later"}"#.utf8))
        #expect(reply == .unknown("later"))
    }
}
