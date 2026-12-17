import AgenticDeveloperHubSDKCore
import Foundation

/// A suite daemon's state as a command-line tool reads it: with no
/// `NSApplication`, off the main actor, and without registering or writing
/// anything.
///
/// A tool cannot ask `SMAppService` about a login item it does not own, so it
/// reads the status the host last published in the suite's shared
/// preferences (`SharedSettingKeys.daemonLoginItemStatus`), and asks the
/// daemon for its status over XPC without attaching:
///
/// - no daemon declared: not found in the bundle;
/// - the daemon answers: running, with its pid and version, whatever was
///   published (only a running host refreshes the published status, so after
///   the user approves the login item with the host quit it still reads
///   `requiresApproval` while the daemon runs);
/// - otherwise published `requiresApproval`: needs approval; published
///   `enabled`: registered, not running; anything else: not registered.
///
/// ``forSuite(_:environment:realHome:)`` reads the same shared preferences an
/// app of the suite opens (`ApplicationSuiteSharedPreferences.resolve`): the
/// App Group's defaults suite, or under `APP_TEST_HOME` the scratch data
/// area's preferences file.
public struct ApplicationSuiteDaemonProbe: Sendable {

    /// The daemon's name, or nil when the suite declares none.
    public let daemonName: String?

    /// Reads the login item's status the host published, raw.
    public let readPublishedStatus: @Sendable () -> String?

    /// The XPC client, or nil when the suite declares no daemon.
    public let client: ApplicationSuiteDaemonClient?

    /// - Parameters:
    ///   - daemonName: the daemon; nil: the suite has none.
    ///   - readPublishedStatus: the status the host published, raw.
    ///   - client: asks the daemon for its status; never attaches.
    public init(
        daemonName: String?,
        readPublishedStatus: @escaping @Sendable () -> String?,
        client: ApplicationSuiteDaemonClient?
    ) {
        self.daemonName = daemonName
        self.readPublishedStatus = readPublishedStatus
        self.client = client
    }

    /// The probe for `definition`'s daemon, reading the suite's shared
    /// preferences where its apps keep them under `environment`.
    /// - Parameters:
    ///   - connector: makes the XPC connection; the Mach service by default.
    ///   - callTimeout: the most the status call waits.
    public static func forSuite(
        _ definition: ApplicationSuiteDefinition,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        realHome: URL = ApplicationSuiteDataArea.realUserHome,
        connector: any ApplicationSuiteDaemonConnecting = ApplicationSuiteMachServiceConnector(),
        callTimeout: TimeInterval = 4.5
    ) -> ApplicationSuiteDaemonProbe {
        guard let daemon = definition.daemon, let machService = definition.daemonMachServiceName else {
            return ApplicationSuiteDaemonProbe(daemonName: nil, readPublishedStatus: { nil }, client: nil)
        }
        let suiteName = sharedPreferencesSuiteName(definition, environment: environment, realHome: realHome)
        return ApplicationSuiteDaemonProbe(
            daemonName: daemon.name,
            readPublishedStatus: {
                UserDefaults(suiteName: suiteName)?.string(forKey: SharedSettingKeys.daemonLoginItemStatus)
            },
            client: ApplicationSuiteDaemonClient(
                daemonName: daemon.name, machServiceName: machService, connector: connector,
                callTimeout: callTimeout))
    }

    /// The defaults suite name the suite's shared preferences live under:
    /// the App Group id, or under a scratch home the path of the scratch
    /// data area's preferences file.
    public static func sharedPreferencesSuiteName(
        _ definition: ApplicationSuiteDefinition,
        environment: [String: String],
        realHome: URL = ApplicationSuiteDataArea.realUserHome
    ) -> String {
        let area = ApplicationSuiteDataArea(definition: definition, environment: environment, realHome: realHome)
        return area.isTestHome ? area.sharedPreferencesFileURL.path : definition.appGroupID
    }

    /// The daemon's state now.
    public func state() async -> ApplicationSuiteDaemonState {
        guard daemonName != nil, let client else { return .notFoundInBundle }
        if let answer = try? await client.status() {
            return .running(pid: answer.pid, version: answer.version)
        }
        switch readPublishedStatus().flatMap(ApplicationSuiteLoginItemStatus.init(rawValue:)) {
        case .requiresApproval: return .needsApproval
        case .enabled: return .registeredNotRunning
        default: return .notRegistered
        }
    }
}
