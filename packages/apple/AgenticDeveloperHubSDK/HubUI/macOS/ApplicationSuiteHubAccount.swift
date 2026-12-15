#if canImport(AppKit)
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKHubAuth
import AgenticDeveloperHubSDKMacOS
import Foundation

extension HubAccount {

    /// The hub account of an app of an application suite, over the suite's
    /// one session (`ApplicationSuiteHubSession`): signing in or out in one
    /// app does so in every app. Its cached user and recents go to the app's
    /// own preferences in the data area, never `.standard`, so a scratch
    /// home's run writes nothing to `~/Library/Preferences`.
    @MainActor
    public static func suite(settings: ApplicationSuiteSettings) -> HubAccount {
        let session = ApplicationSuiteHubSession(settings: settings)
        let store = KeyValueSessionStore(items: .init(
            get: { session.value(forKey: $0) },
            set: { value, key in session.set(value, forKey: key) },
            delete: { session.delete(forKey: $0) }))
        return HubAccount.live(sessionStore: store, defaults: settings.provider.perAppDefaults)
    }
}
#endif
