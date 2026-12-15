import AgenticDeveloperHubSDKCore
import Foundation

/// How a suite's daemon runs, a shared setting of the suite
/// (`SharedSettingKeys.daemonRunMode`): at login, or while an app of the
/// suite runs.
public enum ApplicationSuiteDaemonRunMode: String, Sendable, CaseIterable {
    /// Registered to start at login; keeps running when every app has quit.
    case atLogin = "at-login"
    /// Started by the first app of the suite; exits within 30 seconds of the
    /// last one quitting.
    case whileAppsRun = "while-apps-run"

    /// The mode when the suite has stored none and its definition names no
    /// other default (`ApplicationSuiteDefinition.daemonDefaultRunMode`).
    public static let defaultMode: ApplicationSuiteDaemonRunMode = .whileAppsRun

    /// The shared preferences key that holds it.
    public static let key = SharedSettingKeys.daemonRunMode

    /// The title the panel's Runs popup shows.
    public var title: String {
        switch self {
        case .atLogin: "At Login"
        case .whileAppsRun: "While Apps Are Running"
        }
    }

    /// The mode stored under `rawValue`; `fallback` (the suite's default)
    /// for nothing stored or anything else.
    public init(stored rawValue: String?, default fallback: ApplicationSuiteDaemonRunMode = .defaultMode) {
        self = rawValue.flatMap(Self.init(rawValue:)) ?? fallback
    }
}
