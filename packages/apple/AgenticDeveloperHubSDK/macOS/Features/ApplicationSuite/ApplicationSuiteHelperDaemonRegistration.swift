import AgenticDeveloperHubSDKCore
import Foundation
import OSLog
import ServiceManagement

/// The registration service of a helper. `SMAppService` answers only for the
/// calling app's own bundle, so a helper reads the registration the host
/// last published to the suite's shared preferences, and to register it
/// opens the host quietly, whose launch registers the daemon.
@MainActor
public final class ApplicationSuiteHelperDaemonRegistration: ApplicationSuiteDaemonRegistering {

    private let readPublished: () -> String?
    private let openHost: () -> Void

    /// - Parameters:
    ///   - readPublished: the host's last published status
    ///     (`SharedSettingKeys.daemonLoginItemStatus`).
    ///   - openHost: opens the host without activating it.
    public init(readPublished: @escaping () -> String?, openHost: @escaping () -> Void) {
        self.readPublished = readPublished
        self.openHost = openHost
    }

    /// A registration that opens the host at `hostBundleURL` the way the
    /// host opens its helpers (``ApplicationSuiteProcessControl/openApplication(at:environment:arguments:)``):
    /// by that URL, as a new instance, never activated, with the scratch
    /// home passed on. A host already running from that URL is not opened
    /// again: its launch has registered the daemon already, and opening a
    /// running app delivers a reopen, which a host answers by showing a
    /// window in front of the helper.
    /// - Parameters:
    ///   - readPublished: the host's last published status.
    ///   - hostBundleURL: this suite's host, the bundle around the helper.
    ///   - processes: lists the processes running from the host and opens it.
    ///   - environment: this app's environment; its `APP_TEST_HOME` is passed on.
    ///   - arguments: passed to the host. Nil: the quiet presentation switch
    ///     when this process presents quietly.
    public convenience init(
        readPublished: @escaping () -> String?,
        hostBundleURL: URL,
        processes: any ApplicationSuiteProcessControl = WorkspaceApplicationSuiteProcessControl(),
        environment: [String: String] = ProcessInfo.processInfo.environment,
        arguments: [String]? = nil
    ) {
        let opener = HostOpener(
            url: hostBundleURL, processes: processes,
            environment: ApplicationSuiteHelperLauncher.launchEnvironment(from: environment),
            arguments: arguments ?? ApplicationSuiteHelperLauncher.defaultArguments)
        self.init(readPublished: readPublished, openHost: { opener.open() })
    }

    public func status(identifier: String) -> ApplicationSuiteLoginItemStatus {
        readPublished().flatMap(ApplicationSuiteLoginItemStatus.init(rawValue:)) ?? .notRegistered
    }

    public func register(identifier: String) throws {
        openHost()
    }

    /// A helper never unregisters the suite's daemon.
    public func unregister(identifier: String) throws {}

    public func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}

extension ApplicationSuiteHelperDaemonRegistration {

    /// Opens the host at most once at a time, and not at all while a copy
    /// runs from its URL (matched by bundle URL, never by name or bundle id).
    /// The check is this process's alone: two helpers opening the host at
    /// once, or one opening it while it is still launching, can each start
    /// a copy, and the host's instance claim (``ApplicationSuiteHostInstanceLock``)
    /// has every copy but the first stand down at launch.
    @MainActor
    final class HostOpener {
        private let url: URL
        private let processes: any ApplicationSuiteProcessControl
        private let environment: [String: String]
        private let arguments: [String]
        private var opening: Task<Void, Never>?

        init(
            url: URL, processes: any ApplicationSuiteProcessControl,
            environment: [String: String], arguments: [String]
        ) {
            self.url = url
            self.processes = processes
            self.environment = environment
            self.arguments = arguments
        }

        func open() {
            guard opening == nil else { return }
            guard processes.runningProcesses(at: url).isEmpty else {
                ApplicationSuiteHelperDaemonRegistration.logger.info(
                    "the host is running: not opening it again")
                return
            }
            let url = url, processes = processes, environment = environment, arguments = arguments
            opening = Task { @MainActor [weak self] in
                defer { self?.opening = nil }
                do {
                    let pid = try await processes.openApplication(
                        at: url, environment: environment, arguments: arguments)
                    ApplicationSuiteHelperDaemonRegistration.logger.info("opened the host, pid \(pid)")
                } catch {
                    let reason = error.localizedDescription
                    ApplicationSuiteHelperDaemonRegistration.logger.error(
                        "could not open the host: \(reason, privacy: .public)")
                }
            }
        }
    }
}

extension ApplicationSuiteHelperDaemonRegistration: Loggable {
    public static nonisolated let logger = makeLogger()
}
