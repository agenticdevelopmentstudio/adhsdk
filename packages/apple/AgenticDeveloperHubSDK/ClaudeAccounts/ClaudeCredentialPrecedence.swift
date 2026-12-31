/// What Claude Code prefers to a token it is given in its environment.
public enum ClaudeCredentialPrecedence {

    /// The variables Claude Code puts before `CLAUDE_CODE_OAUTH_TOKEN` when it
    /// picks a credential, so that any of them left set runs `claude` as somebody
    /// other than the account chosen: an API key, a bearer token, and each switch
    /// that sends requests to a cloud provider under that provider's credentials.
    /// From "Authentication precedence" at code.claude.com/docs/en/authentication
    /// and the switches at code.claude.com/docs/en/env-vars.
    ///
    /// **The one list.** Whatever clears the way for an account, or for the
    /// machine-wide login, takes the names from here.
    public static let outranking = [
        "ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN",
        "CLAUDE_CODE_USE_BEDROCK", "CLAUDE_CODE_USE_VERTEX", "CLAUDE_CODE_USE_FOUNDRY", "CLAUDE_CODE_USE_MANTLE",
        "CLAUDE_CODE_USE_ANTHROPIC_AWS", "CLAUDE_CODE_USE_ANTHROPIC_GOOGLE_CLOUD"
    ]
}
