import Testing

@testable import AdroitKit

@Suite struct Agents {
    @Test func claudeCodeAsksBeforeActingInItsDefaultMode() {
        #expect(Agent.askingPermissionMode(of: "claude") == "default")
    }

    @Test func anAgentThatTakesNoPermissionModeIsStartedWithoutOne() {
        for agent in ["codex", "pi", "opencode", "later"] {
            #expect(Agent.askingPermissionMode(of: agent) == nil)
        }
    }
}
