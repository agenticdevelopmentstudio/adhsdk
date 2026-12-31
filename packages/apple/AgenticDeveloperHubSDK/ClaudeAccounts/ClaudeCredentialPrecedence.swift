/// What keeps Claude Code from using a token it is given in its environment.
public enum ClaudeCredentialPrecedence {

    /// The variables Claude Code prefers to `CLAUDE_CODE_OAUTH_TOKEN`, or that turn
    /// that token off, so that any of them left set keeps `claude` from running as
    /// the account chosen. Preferred to it: an API key, a bearer token, and each
    /// switch that sends requests to a cloud provider under that provider's
    /// credentials. Turning it off: `CLAUDE_CODE_SIMPLE`, which is `--bare`, and
    /// bare mode does not read the token.
    /// From "Authentication precedence" at code.claude.com/docs/en/authentication
    /// and the switches at code.claude.com/docs/en/env-vars.
    ///
    /// **The one list.** Whatever clears the way for an account, or for the
    /// machine-wide login, takes the names from here.
    public static let outranking = [
        "ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN",
        "CLAUDE_CODE_USE_BEDROCK", "CLAUDE_CODE_USE_VERTEX", "CLAUDE_CODE_USE_FOUNDRY", "CLAUDE_CODE_USE_MANTLE",
        "CLAUDE_CODE_USE_ANTHROPIC_AWS", "CLAUDE_CODE_USE_ANTHROPIC_GOOGLE_CLOUD", "CLAUDE_CODE_SIMPLE"
    ]
}
