import AgenticDeveloperHubAuth
import AgenticDeveloperHubSDK

/// Adapts the hub's `CredentialProvider` (Keychain or in-memory store) to the
/// persona chat's `PersonaChatCredentials`, so the chat sends whatever token
/// the signed-in session holds, read fresh on every request.
public struct CredentialProviderChatCredentials: PersonaChatCredentials {
    private let provider: any CredentialProvider

    public init(_ provider: any CredentialProvider) {
        self.provider = provider
    }

    public func bearerToken() async -> String? {
        provider.currentCredentials()?.token
    }
}
