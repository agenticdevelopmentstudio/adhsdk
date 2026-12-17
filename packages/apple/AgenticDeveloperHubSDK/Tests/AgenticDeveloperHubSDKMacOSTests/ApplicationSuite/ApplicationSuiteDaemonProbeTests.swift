import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKMacOS
import XCTest

/// Criterion 6.3.7: a command-line tool's probe maps the status the host
/// published and the daemon's answer to one state, and never registers.
/// Also the tool's way to its suite: the enclosing app's Info.plist.
final class ApplicationSuiteDaemonProbeTests: XCTestCase {

    private func probe(
        published: ApplicationSuiteLoginItemStatus?, daemon: InProcessDaemon?
    ) -> ApplicationSuiteDaemonProbe {
        let raw = published?.rawValue
        return ApplicationSuiteDaemonProbe(
            daemonName: "adhd",
            readPublishedStatus: { raw },
            client: ApplicationSuiteDaemonClient(
                daemonName: "adhd", machServiceName: "com.example.nobody.\(UUID())",
                connector: RecordingDaemonConnector(endpoint: daemon?.endpoint), callTimeout: 1))
    }

    /// 6.3.7: published requires approval, no daemon answering → needs approval.
    func test_6_3_7_requiresApprovalIsNeedsApproval() async {
        let state = await probe(published: .requiresApproval, daemon: nil).state()
        XCTAssertEqual(state, .needsApproval)
    }

    /// Finding 23 of phase 9: only a running host refreshes the published
    /// status, so after the user approves the login item with the host quit
    /// it still says requires approval. A daemon that answers is running,
    /// whatever was published.
    func test_9_23_1_answeringDaemonWinsOverStalePublishedApproval() async {
        let daemon = InProcessDaemon()
        let state = await probe(published: .requiresApproval, daemon: daemon).state()
        XCTAssertEqual(state, .running(pid: getpid(), version: "9.9.9"))
        withExtendedLifetime(daemon) {}
    }

    /// 6.3.7: the daemon answers → running, its pid and version. The daemon
    /// is held for the whole test: a temporary one is released as soon as
    /// the probe is made, and a released listener answers no one.
    func test_6_3_7_answeringDaemonIsRunning() async {
        let daemon = InProcessDaemon()
        let state = await probe(published: .enabled, daemon: daemon).state()
        XCTAssertEqual(state, .running(pid: getpid(), version: "9.9.9"))
        withExtendedLifetime(daemon) {}
    }

    /// 6.3.7: answering with nothing published is still running.
    func test_6_3_7_answeringWithNothingPublishedIsRunning() async {
        let daemon = InProcessDaemon()
        let state = await probe(published: nil, daemon: daemon).state()
        XCTAssertTrue(state.isRunning, "\(state)")
        withExtendedLifetime(daemon) {}
    }

    /// 6.3.7: published enabled, no answer → registered, not running.
    func test_6_3_7_enabledNoAnswerIsRegisteredNotRunning() async {
        let state = await probe(published: .enabled, daemon: nil).state()
        XCTAssertEqual(state, .registeredNotRunning)
    }

    /// 6.3.7: published not registered or not found, or nothing, with no
    /// answer → not registered.
    func test_6_3_7_otherwiseNotRegistered() async {
        for published in [ApplicationSuiteLoginItemStatus.notRegistered, .notFound, nil] {
            let state = await probe(published: published, daemon: nil).state()
            XCTAssertEqual(state, .notRegistered, "\(String(describing: published))")
        }
    }

    /// 6.3.7: a suite with no daemon → not found in the bundle.
    func test_6_3_7_noDaemonIsNotFound() async {
        let probe = ApplicationSuiteDaemonProbe.forSuite(
            ApplicationSuiteFixture.definition(daemon: nil), environment: [:],
            realHome: FileManager.default.temporaryDirectory)
        XCTAssertNil(probe.client)
        let state = await probe.state()
        XCTAssertEqual(state, .notFoundInBundle)
    }

    /// 6.3.7: the probe never registers (it holds no registration service, by
    /// its API) and never attaches: the daemon sees no attached app, and the
    /// published status is only read.
    func test_6_3_7_neverRegistersOrAttaches() async {
        let daemon = InProcessDaemon(runMode: .whileAppsRun, idleExitDelay: 5)
        _ = await probe(published: .notRegistered, daemon: daemon).state()
        XCTAssertEqual(daemon.listener.attachedCount, 0)
        let labels = Mirror(reflecting: probe(published: nil, daemon: nil)).children.compactMap(\.label)
        XCTAssertEqual(Set(labels), ["daemonName", "readPublishedStatus", "client"])
    }

    /// 6.3.7: under a scratch home the probe reads the scratch data area's
    /// shared preferences file, as the apps do; otherwise the App Group's suite.
    @MainActor
    func test_6_3_7_readsWhereTheHostPublishes() throws {
        let scratch = try ApplicationSuiteScratch()
        defer { scratch.remove() }
        let suite = ApplicationSuiteFixture.definition(daemon: "adhd")
        let area = ApplicationSuiteDataArea(
            definition: suite, environment: scratch.testHomeEnvironment, realHome: scratch.realHome)
        XCTAssertEqual(
            ApplicationSuiteDaemonProbe.sharedPreferencesSuiteName(
                suite, environment: scratch.testHomeEnvironment, realHome: scratch.realHome),
            area.sharedPreferencesFileURL.path)
        XCTAssertEqual(
            ApplicationSuiteDaemonProbe.sharedPreferencesSuiteName(suite, environment: [:], realHome: scratch.realHome),
            suite.appGroupID)

        // The host's published value, written where the app writes it, is read back.
        let defaults = try XCTUnwrap(ApplicationSuiteSharedPreferences.resolve(dataArea: area, realSuite: { nil }))
        defaults.set(
            ApplicationSuiteLoginItemStatus.requiresApproval.rawValue, forKey: SharedSettingKeys.daemonLoginItemStatus)
        defaults.synchronize()
        let probe = ApplicationSuiteDaemonProbe.forSuite(
            suite, environment: scratch.testHomeEnvironment, realHome: scratch.realHome)
        XCTAssertEqual(probe.readPublishedStatus(), ApplicationSuiteLoginItemStatus.requiresApproval.rawValue)
    }

    /// A command-line tool finds its suite in the nearest enclosing app's
    /// Info.plist; outside any app there is none.
    func test_6_3_7_enclosingAppDefinition() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ApplicationSuiteProbeTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let app = root.appendingPathComponent("ADKitchen.app", isDirectory: true)
        let contents = app.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(
            at: contents.appendingPathComponent("Helpers"), withIntermediateDirectories: true)
        let info: [String: Any] = [
            ApplicationSuiteDefinition.InfoKey.identifier: ApplicationSuiteFixture.suiteID,
            ApplicationSuiteDefinition.InfoKey.hostName: "ADKitchen",
            ApplicationSuiteDefinition.InfoKey.appGroupIdentifier: ApplicationSuiteFixture.groupID,
            ApplicationSuiteDefinition.InfoKey.daemonName: "adhd",
            ApplicationSuiteDefinition.InfoKey.daemonRunMode: "at-login"
        ]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))
        let cli = contents.appendingPathComponent("Helpers/adkitchen")
        try Data().write(to: cli)

        let suite = try XCTUnwrap(ApplicationSuiteDefinition.enclosingApp(of: cli))
        XCTAssertEqual(suite.id, ApplicationSuiteFixture.suiteID)
        XCTAssertEqual(suite.daemon?.bundleIdentifier, "com.agenticdevelopmentstudio.adkitchen.adhd")
        XCTAssertEqual(suite.daemonDefaultRunMode, .atLogin)

        let link = root.appendingPathComponent("adkitchen-link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: cli)
        XCTAssertEqual(ApplicationSuiteDefinition.enclosingApp(of: link)?.id, ApplicationSuiteFixture.suiteID)

        let loose = root.appendingPathComponent("loose-tool")
        try Data().write(to: loose)
        XCTAssertNil(ApplicationSuiteDefinition.enclosingApp(of: loose))
    }
}
