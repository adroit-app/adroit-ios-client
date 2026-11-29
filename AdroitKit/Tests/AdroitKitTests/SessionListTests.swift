import AdroitProtocol
import Testing

@testable import AdroitKit

private func summary(
    _ id: String, running: Bool = true, working: Bool = false, waiting: Bool = false, last: UInt64 = 0
) -> SessionSummary {
    SessionSummary(
        id: id, agent: "codex", dir: "/work", running: running, working: working, waiting: waiting, last: last)
}

@Suite struct SessionLists {
    @Test func theListReplacesWhatWasKnownAndAChangeUpdatesOrAdds() {
        var list = SessionList()
        list.apply(.listed([summary("a"), summary("b")]))
        list.apply(.listed([summary("b")]))
        #expect(list.sessions.map(\.id) == ["b"])
        list.apply(.changed(summary("b", working: true)))
        list.apply(.changed(summary("c")))
        #expect(list.sessions.count == 2)
        #expect(list.sessions.first { $0.id == "b" }?.working == true)
        #expect(list.loaded)
    }

    @Test func sessionsWaitingOnTheUserComeFirstThenWorkingThenTheRestByRecency() {
        var list = SessionList()
        list.apply(
            .listed([
                summary("stopped", running: false, last: 99),
                summary("idle-old", last: 1),
                summary("working", working: true, last: 2),
                summary("idle-new", last: 50),
                summary("waiting", waiting: true, last: 3),
            ]))
        #expect(list.sessions.map(\.id) == ["waiting", "working", "idle-new", "idle-old", "stopped"])
    }
}

@Suite struct PairingCodes {
    @Test func aCodeIsSixDigitsShownInTwoGroups() {
        let code = PairingCode(digits: "123456")
        #expect(code.shown == "123-456")
        let generated = PairingCode.generate()
        #expect(generated.digits.count == 6)
        #expect(generated.digits.allSatisfy { $0.isNumber })
    }
}

@Suite struct Addresses {
    @Test func anAddressWithoutAPortTakesTheGatewaysPort() {
        #expect(ServerAddress.normalized("mac.local") == "mac.local:7413")
        #expect(ServerAddress.normalized(" 10.0.0.2:9000 ") == "10.0.0.2:9000")
        #expect(ServerAddress.normalized("[fd00::1]") == "[fd00::1]:7413")
        #expect(ServerAddress.normalized("[fd00::1]:9000") == "[fd00::1]:9000")
        #expect(ServerAddress.normalized("") == nil)
    }
}
