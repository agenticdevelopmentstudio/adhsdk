import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKMacOS
import AppKit
import XCTest

/// Phase 8 review, round 3: a helper's check for a running host is its own
/// process's, so two helpers (or one helper and a host still launching) can
/// each start a host. The host claims its bundle at launch
/// (`ApplicationSuiteHostInstanceLock`, an exclusive `flock` in its data
/// area folder keyed by its bundle path) and a copy that finds the claim
/// held stands down before it makes anything. Scratch folders only; the
/// stand-down is recorded, never an exit; nothing is launched.
@MainActor
final class ApplicationSuiteHostInstanceTests: XCTestCase {

    private var root: URL!

    override func setUp() async throws {
        try await super.setUp()
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ApplicationSuiteHostInstanceTests-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: root)
        try await super.tearDown()
    }

    private func bundleURL(_ name: String) -> URL {
        root.appendingPathComponent("\(name)/Host.app", isDirectory: true)
    }

    private var hostFolder: URL { root.appendingPathComponent("area/Host", isDirectory: true) }

    /// A host over a fake process list and status item host; its stand-down
    /// is counted, never run.
    private final class Recorder {
        var stoodDown = 0
    }

    private func host(
        bundle: URL, environment: [String: String] = [:], recorder: Recorder = Recorder()
    ) -> ApplicationSuiteHostAppDelegate {
        let host = ApplicationSuiteHostAppDelegate(
            definition: ApplicationSuiteFixture.definition(helpers: ["ADCode"]),
            globalMenu: GlobalMenuFixture.menu(),
            hostBundleURL: bundle, environment: environment, processes: FakeProcessControl(),
            statusItemHost: FakeStatusItemHost(),
            presentationStore: InMemoryHostPresentationStore(showsInDock: false, showsInMenuBar: true))
        host.holdsActivationProhibited = true
        host.standsDown = { recorder.stoodDown += 1 }
        return host
    }

    /// (a) The first claimant holds the claim; a second one on the same
    /// bundle and folder finds it held.
    func test_8_16_k_secondClaimOnSameBundleIsRefused() throws {
        let first = try ApplicationSuiteHostInstanceLock.claim(hostFolder: hostFolder, hostBundleURL: bundleURL("A"))
        XCTAssertNotNil(first)
        let second = try ApplicationSuiteHostInstanceLock.claim(hostFolder: hostFolder, hostBundleURL: bundleURL("A"))
        XCTAssertNil(second, "a second copy of the host took the claim")
        withExtendedLifetime(first) {}
    }

    /// (b) A copy of the host from another bundle URL (a Debug worktree's)
    /// claims its own file and runs beside it.
    func test_8_16_k_copyFromAnotherBundleClaimsItsOwn() throws {
        let first = try ApplicationSuiteHostInstanceLock.claim(hostFolder: hostFolder, hostBundleURL: bundleURL("A"))
        let other = try ApplicationSuiteHostInstanceLock.claim(hostFolder: hostFolder, hostBundleURL: bundleURL("B"))
        XCTAssertNotNil(first)
        XCTAssertNotNil(other)
        XCTAssertNotEqual(first?.url, other?.url)
    }

    /// (c) Two spellings of one bundle (a trailing slash, a `..`) are one claim.
    func test_8_16_k_spellingsOfOneBundleShareTheClaim() throws {
        let plain = bundleURL("A")
        let spelled = root.appendingPathComponent("A/../A/Host.app/", isDirectory: true)
        XCTAssertEqual(
            ApplicationSuiteHostInstanceLock.lockFileURL(hostFolder: hostFolder, hostBundleURL: plain),
            ApplicationSuiteHostInstanceLock.lockFileURL(hostFolder: hostFolder, hostBundleURL: spelled))
    }

    /// (d) The claim ends with its holder, so the next host to launch after
    /// the first quits (or crashes; the kernel drops the lock) runs.
    func test_8_16_k_claimIsFreedWhenItsHolderEnds() throws {
        var first = try ApplicationSuiteHostInstanceLock.claim(hostFolder: hostFolder, hostBundleURL: bundleURL("A"))
        XCTAssertNotNil(first)
        first = nil
        let next = try ApplicationSuiteHostInstanceLock.claim(hostFolder: hostFolder, hostBundleURL: bundleURL("A"))
        XCTAssertNotNil(next, "a claim outlived its holder")
    }

    /// (e) Two hosts from one bundle on one home: the first to launch claims
    /// it, the second stands down at launch before it opens its suite, makes
    /// its status item or reaches its daemon.
    func test_8_16_k_secondHostFromSameBundleStandsDownBeforeMakingAnything() {
        let home = root.appendingPathComponent("home", isDirectory: true)
        let environment = [AppStorageLocation.testHomeVariable: home.path]
        let firstRecorder = Recorder(), secondRecorder = Recorder()
        let first = host(bundle: bundleURL("A"), environment: environment, recorder: firstRecorder)
        let second = host(bundle: bundleURL("A"), environment: environment, recorder: secondRecorder)

        XCTAssertTrue(first.claimHostInstance())
        second.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))

        XCTAssertEqual(secondRecorder.stoodDown, 1)
        XCTAssertEqual(firstRecorder.stoodDown, 0)
        XCTAssertNil(second.instanceLock)
        XCTAssertNil(second.settings, "the second host opened its suite")
        XCTAssertNil(second.presentation, "the second host made a status item")
        XCTAssertNil(second.daemonController, "the second host reached its daemon")
        XCTAssertNotNil(first.instanceLock)
        XCTAssertTrue(first.claimHostInstance(), "the holder lost its own claim")
    }

    /// (f) A host under a scratch home and a host on the real home, from one
    /// Debug bundle, each hold their own claim: the claim is in the data area.
    func test_8_16_k_scratchHomeAndRealHomeHostsEachRun() {
        let scratch = host(
            bundle: bundleURL("A"),
            environment: [AppStorageLocation.testHomeVariable: root.appendingPathComponent("scratch").path])
        let real = host(bundle: bundleURL("A"))
        XCTAssertTrue(scratch.claimHostInstance())
        XCTAssertTrue(real.claimHostInstance(realHome: root.appendingPathComponent("real", isDirectory: true)))
        XCTAssertNotEqual(scratch.instanceLock?.url, real.instanceLock?.url)
    }

    /// (g) A claim that cannot be taken for another reason (the folder is a
    /// file) lets the host launch: a host that never starts is worse than a
    /// duplicate.
    func test_8_16_k_unclaimableFolderLetsTheHostLaunch() throws {
        let home = root.appendingPathComponent("home", isDirectory: true)
        let environment = [AppStorageLocation.testHomeVariable: home.path]
        let area = ApplicationSuiteDataArea(
            definition: ApplicationSuiteFixture.definition(helpers: ["ADCode"]), environment: environment)
        let folder = area.folder(forApp: ApplicationSuiteFixture.hostName)
        try FileManager.default.createDirectory(
            at: folder.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: folder)
        let host = host(bundle: bundleURL("A"), environment: environment)
        XCTAssertTrue(host.claimHostInstance())
        XCTAssertNil(host.instanceLock)
    }

    /// (h) The helper still opens this suite's host as a new instance (round
    /// 2), and the host claims before it builds anything.
    func test_8_16_k_hostClaimsBeforeLaunchingAndHelperStillOpensNewInstance() throws {
        let source = try String(
            contentsOf: ApplicationSuiteDaemonRegistrationTests.featureFile("ApplicationSuiteHostAppDelegate.swift"),
            encoding: .utf8)
        let claim = try XCTUnwrap(source.range(of: "guard claimHostInstance() else"))
        let launch = try XCTUnwrap(source.range(of: "super.applicationDidFinishLaunching(notification)"))
        XCTAssertLessThan(claim.lowerBound, launch.lowerBound)
        let control = try String(
            contentsOf: ApplicationSuiteDaemonRegistrationTests.featureFile(
                "WorkspaceApplicationSuiteProcessControl.swift"),
            encoding: .utf8)
        XCTAssertTrue(control.contains("configuration.createsNewApplicationInstance = true"))
        XCTAssertTrue(control.contains("configuration.activates = false"))
    }
}
