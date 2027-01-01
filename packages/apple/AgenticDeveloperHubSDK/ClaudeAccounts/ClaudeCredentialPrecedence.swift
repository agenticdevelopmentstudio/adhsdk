/// What makes Claude Code use, or claim, another account than the one chosen for
/// it: the environment variables that hand it a credential, send its requests to
/// another provider, or name the account of either.
///
/// **The one list.** Whatever clears the way for an account takes the names from
/// here: ``outranking`` when it gives `claude` a token, ``outrankingLogin`` when
/// it is about the Mac's own login.
///
/// Made for `claude` 2.1.358 from two sources: its documentation
/// ("Authentication precedence" at code.claude.com/docs/en/authentication, and
/// code.claude.com/docs/en/env-vars), and the names in the program itself, which
/// keeps its variables in groups, one for signing in and one for where requests
/// go. Most names after the first group below are in no documentation, so what
/// they do is read from the names and from Claude Code's messages about them. Go
/// through both sources again for a newer `claude`.
///
/// Left out on purpose:
/// - `ANTHROPIC_BASE_URL` and `ANTHROPIC_CUSTOM_HEADERS`, a router or a gateway
///   the owner puts in front of Claude Code;
/// - a cloud provider's own settings, which do nothing without its switch;
/// - `CLAUDE_CODE_OAUTH_REFRESH_TOKEN`, `_SCOPES` and `_CLIENT_ID`, which
///   `claude auth login` may sign in with;
/// - where a login is stored and which service it is for, such as
///   `CLAUDE_CONFIG_DIR`: removing one could change the settings Claude Code runs
///   with.
public enum ClaudeCredentialPrecedence {

    /// What has to be gone for a given `CLAUDE_CODE_OAUTH_TOKEN` to be what
    /// Claude Code uses.
    public static let outranking = [
        // Preferred to the token in the documented order: an API key, a bearer
        // token, and each switch to a cloud provider. `CLAUDE_CODE_SIMPLE` is
        // `--bare`, and bare mode does not read the token.
        "ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN", "CLAUDE_CODE_USE_BEDROCK", "CLAUDE_CODE_USE_VERTEX",
        "CLAUDE_CODE_USE_FOUNDRY", "CLAUDE_CODE_USE_MANTLE", "CLAUDE_CODE_USE_ANTHROPIC_AWS",
        "CLAUDE_CODE_USE_ANTHROPIC_GOOGLE_CLOUD", "CLAUDE_CODE_SIMPLE",
        // A gateway's switch, or a socket that signs the requests with a credential of its own.
        "CLAUDE_CODE_USE_GATEWAY", "CLAUDE_CODE_USE_GATEWAY_AUTH", "CLAUDE_BG_GATEWAY_ROUTED",
        "ANTHROPIC_UNIX_SOCKET",
        // Another credential, or the file or the descriptor to read it from.
        "CLAUDE_CODE_OAUTH_TOKEN_FILE_DESCRIPTOR", "CLAUDE_CODE_API_KEY_FILE_DESCRIPTOR",
        "CLAUDE_CODE_GATEWAY_TOKEN_FILE_DESCRIPTOR", "CLAUDE_CODE_WEBSOCKET_AUTH_FILE_DESCRIPTOR",
        "CCR_OAUTH_TOKEN_FILE", "CLAUDE_CODE_HFI_BEARER_TOKEN", "CLAUDE_CODE_SESSION_ACCESS_TOKEN",
        "CLAUDE_CODE_SESSIONS_OAUTH_TOKEN", "CLAUDE_CODE_SESSION_IDENTITY_TOKEN",
        "CLAUDE_SESSION_IDENTITY_TOKEN_FILE", "CLAUDE_SESSION_INGRESS_TOKEN_FILE",
        "CLAUDE_TRUSTED_DEVICE_TOKEN",
        // An app that starts Claude Code and gives it a credential.
        "CLAUDE_CODE_HOST_CREDS_FILE", "CLAUDE_CODE_HOST_AUTH_ENV_VAR", "CLAUDE_CODE_HOST_AUTH_ASK_AT_START",
        "CLAUDE_CODE_HOST_AUTH_WAIT", "CLAUDE_CODE_HOST_GATEWAY_KEY_HELPER",
        "CLAUDE_CODE_HOST_GATEWAY_LINEAGE", "CLAUDE_CODE_HOST_KEEPS_ROUTE",
        "CLAUDE_CODE_HOST_ROUTES_TO_PROVIDER", "CLAUDE_CODE_PROVIDER_MANAGED_BY_HOST",
        "CLAUDE_CODE_KEEP_LAUNCH_SIGN_IN", "CLAUDE_CODE_LAUNCHER_RUNS_API_KEY_HELPER",
        "CLAUDE_CODE_SDK_HAS_HOST_AUTH_REFRESH", "CLAUDE_CODE_SDK_HAS_OAUTH_REFRESH",
        "CLAUDE_CODE_SDK_HAS_SESSIONS_OAUTH_REFRESH",
        // The account such a credential belongs to, which would label the run with it.
        "CLAUDE_CODE_ACCOUNT_UUID", "CLAUDE_CODE_ACCOUNT_TAGGED_ID", "CLAUDE_CODE_ORGANIZATION_UUID",
        "CLAUDE_CODE_USER_EMAIL", "CLAUDE_CODE_SUBSCRIPTION_TYPE", "CLAUDE_CODE_RATE_LIMIT_TIER"
    ]

    /// What has to be gone for the Mac's own login to be what Claude Code uses:
    /// ``outranking``, and a named Anthropic profile or a federated identity,
    /// which Claude Code ranks after the token and before that login.
    public static let outrankingLogin = outranking + ["ANTHROPIC_PROFILE", "ANTHROPIC_FEDERATION_RULE_ID"]
}
