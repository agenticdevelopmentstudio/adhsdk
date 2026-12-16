import AgenticDeveloperHubSDKCore

/// A recovering location holds AI provider secrets as any other location
/// does: the suite's shared secure settings wrap their shared Keychain group
/// in one, so a key filed under a retired bundle id is still found.
extension RecoveringKeychainLocation: AIProviderSecretKeychain {}
