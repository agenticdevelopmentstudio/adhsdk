// The saved-accounts engine moved to its own headless target,
// AgenticDeveloperHubSDKClaudeAccounts, so a process with no UI (stenographerd,
// `claude-accounts`) can link it alone. Re-exported here so everything that
// already imports AgenticDeveloperHubSDKMacOS — ClaudeAuthStore, the Partner
// window, Stenographer's app — keeps seeing those types unchanged.
@_exported import AgenticDeveloperHubSDKClaudeAccounts
