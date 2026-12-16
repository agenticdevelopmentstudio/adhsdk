import AgenticDeveloperHubSDKCore
import Foundation
@testable import AgenticDeveloperHubSDKMacOS

/// An in-memory Keychain of retired locations, one `InMemorySuiteSecretKeychain`
/// per service and access group (nil: the login keychain), handed to
/// `ApplicationSuiteSettings` as its `retiredKeychain` opener so no test
/// reaches the real Keychain.
final class RetiredKeychainWorld: @unchecked Sendable {

    private let lock = NSLock()
    private var locations: [String: InMemorySuiteSecretKeychain] = [:]

    /// The location of `service` in `accessGroup` (nil: the login keychain).
    func location(service: String, accessGroup: String? = nil) -> InMemorySuiteSecretKeychain {
        let key = service + "|" + (accessGroup ?? "login")
        return lock.withLock {
            if let existing = locations[key] { return existing }
            let made = InMemorySuiteSecretKeychain()
            locations[key] = made
            return made
        }
    }

    /// The opener `ApplicationSuiteSettings` takes.
    var opener: ApplicationSuiteSettings.RetiredKeychainOpener {
        { [self] service, group in location(service: service, accessGroup: group) }
    }
}
