import Foundation
import Testing

@testable import AdroitKit

@Suite struct ServerStores {
    @Test func savedServersLoadBackAsTheyWere() throws {
        let defaults = try #require(UserDefaults(suiteName: "ServerStoreTests-\(UUID())"))
        let store = ServerStore(defaults: defaults)
        #expect(store.load().isEmpty)
        let servers = [Server(name: "work", address: "mac.local:7413", fingerprint: String(repeating: "a", count: 64))]
        store.save(servers)
        #expect(ServerStore(defaults: defaults).load() == servers)
    }
}
