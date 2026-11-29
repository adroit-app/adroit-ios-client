import Foundation

/// The six digits the phone shows and the server's operator types.
public struct PairingCode: Equatable, Sendable {
    public var digits: String

    public init(digits: String) {
        self.digits = digits
    }

    public static func generate() -> PairingCode {
        var generator = SystemRandomNumberGenerator()
        let digits = (0..<6).map { _ in String(Int.random(in: 0...9, using: &generator)) }.joined()
        return PairingCode(digits: digits)
    }

    public var shown: String {
        "\(digits.prefix(3))-\(digits.suffix(3))"
    }
}

public enum ServerAddress {
    /// The port `adroit-server remote gateway` listens on.
    public static let defaultPort = 7413

    /// `host:port`, with the gateway's port when none is given.
    public static func normalized(_ text: String) -> String? {
        let address = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty else { return nil }
        if address.hasPrefix("[") {
            return address.contains("]:") ? address : "\(address):\(defaultPort)"
        }
        return address.contains(":") ? address : "\(address):\(defaultPort)"
    }
}
