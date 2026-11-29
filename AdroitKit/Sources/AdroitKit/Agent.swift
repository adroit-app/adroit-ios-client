/// What the app knows of the agents a server runs.
public enum Agent {
    /// The permission mode, in the agent's own words, in which it stops to ask
    /// before acting, so a session started from the phone keeps its user in the
    /// loop whatever the user's own settings for the agent say. Nil for an
    /// agent that takes none: the server refuses a start that names one.
    public static func askingPermissionMode(of agent: String) -> String? {
        switch agent {
        case "claude": "default"
        default: nil
        }
    }
}
