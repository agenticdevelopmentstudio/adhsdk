import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKMacOS
import Foundation
import XCTest

/// Phase 10 round 3, findings 1 to 3: the suite's daemon runs on through an
/// update and restarts its own launchd job once its bundle's version
/// changes, so the new code runs with no stop the helpers or CLIs could undo.
/// The clock, the bundle reader and the restarter are fakes: no test calls
/// launchctl.
final class ApplicationSuiteDaemonBundleWatcherTests: XCTestCase {

    private let running = ApplicationSuiteDaemonBundleWatcher.Version(shortVersion: "0.4.585", build: "585")
    private let bundleURL = URL(fileURLWithPath: "/nowhere/Host.app/Contents/Library/LoginItems/adhd.app")

    func test_10_r3_2_k_aChangedVersionRestartsTheDaemonsOwnJobOnceItHasSettled() {
        let world = WatcherWorld(onDisk: running)
        let watcher = world.watcher(running: running, bundleURL: bundleURL)
        watcher.check()
        XCTAssertEqual(world.restarts, [], "an unchanged bundle restarted the daemon")

        world.onDisk = .init(shortVersion: "0.4.586", build: "586")
        watcher.check()
        XCTAssertEqual(world.restarts, [], "a version seen once was taken before it settled")
        world.advance(by: 5)
        watcher.check()
        XCTAssertEqual(world.restarts, ["com.example.suite.adhd"])
    }

    func test_10_r3_2_k_aChangedBuildNumberAloneRestartsTheJob() {
        let world = WatcherWorld(onDisk: .init(shortVersion: "0.4.585", build: "586"))
        let watcher = world.watcher(running: running, bundleURL: bundleURL, settleDelay: 0)
        watcher.check()
        watcher.check()
        XCTAssertEqual(world.restarts, ["com.example.suite.adhd"])
    }

    func test_10_r3_2_k_anUnreadableOrRevertedBundleRestartsNothing() {
        let world = WatcherWorld(onDisk: nil)
        let watcher = world.watcher(running: running, bundleURL: bundleURL)
        watcher.check()
        world.advance(by: 10)
        watcher.check()
        XCTAssertEqual(world.restarts, [], "a bundle mid-swap (no Info.plist) restarted the daemon")

        world.onDisk = .init(shortVersion: "0.4.586", build: "586")
        watcher.check()
        world.onDisk = running
        world.advance(by: 10)
        watcher.check()
        world.onDisk = .init(shortVersion: "0.4.586", build: "586")
        watcher.check()
        XCTAssertEqual(world.restarts, [], "a version that did not hold for the settle delay was taken")
    }

    func test_10_r3_2_k_aRestartIsNotRepeatedWithinTheRetryDelay() {
        let world = WatcherWorld(onDisk: .init(shortVersion: "0.4.586", build: "586"))
        world.failsRestart = true
        let watcher = world.watcher(running: running, bundleURL: bundleURL, settleDelay: 0, retryDelay: 60)
        watcher.check()
        watcher.check()
        watcher.check()
        world.advance(by: 59)
        watcher.check()
        XCTAssertEqual(world.restarts.count, 1)
        world.advance(by: 2)
        watcher.check()
        XCTAssertEqual(world.restarts.count, 2, "a failed restart was never tried again")
    }

    func test_10_r3_2_k_aTestHomeOrAProcessOutsideItsOwnJobGetsNoWatcher() {
        let id = "com.example.suite.adhd"
        let label = { ApplicationSuiteDaemonBundleWatcher.jobLabel(environment: $0, bundleIdentifier: id) }
        XCTAssertEqual(label(["XPC_SERVICE_NAME": id]), id)
        XCTAssertNil(label(["XPC_SERVICE_NAME": id, AppStorageLocation.testHomeVariable: "/tmp/home"]))
        XCTAssertNil(label([:]))
        XCTAssertNil(label(["XPC_SERVICE_NAME": "0"]))
        XCTAssertNil(label(["XPC_SERVICE_NAME": "application.com.apple.Terminal.1234.5678"]))
        XCTAssertNil(ApplicationSuiteDaemonBundleWatcher.jobLabel(
            environment: ["XPC_SERVICE_NAME": id], bundleIdentifier: nil))
    }

    func test_10_r3_2_k_theVersionIsReadFromTheBundlesInfoPlistOnDisk() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("BundleWatcher-\(UUID().uuidString)/adhd.app", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }
        let contents = folder.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let info: [String: Any] = ["CFBundleShortVersionString": "1.2.3", "CFBundleVersion": "45"]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))
        XCTAssertEqual(ApplicationSuiteDaemonBundleWatcher.Version.read(bundleAt: folder),
                       .init(shortVersion: "1.2.3", build: "45"))
        XCTAssertEqual(ApplicationSuiteDaemonLocation.version(ofDaemonAt: folder), "1.2.3")
        XCTAssertNil(ApplicationSuiteDaemonBundleWatcher.Version.read(
            bundleAt: folder.deletingLastPathComponent().appendingPathComponent("missing.app")))
    }

    func test_10_r3_2_k_theDaemonListenerStartsItsWatcherWhenItResumes() async {
        let world = WatcherWorld(onDisk: .init(shortVersion: "0.4.586", build: "586"))
        let watcher = ApplicationSuiteDaemonBundleWatcher(
            bundleURL: bundleURL, running: running, jobLabel: "com.example.suite.adhd",
            pollInterval: 0.05, settleDelay: 0, retryDelay: 60,
            now: world.now, readVersion: world.read, restartJob: world.restart)
        let listener = ApplicationSuiteDaemonListener(
            listener: NSXPCListener.anonymous(), version: "0.4.585", runMode: .atLogin,
            codeSigningRequirement: nil, exitProcess: {}, bundleWatcher: watcher)
        listener.resume()
        defer { watcher.stop() }
        let restarted = await waitUntil(timeout: 5) { world.restarts == ["com.example.suite.adhd"] }
        XCTAssertTrue(restarted, "the listener did not start its bundle watcher")
    }

    // MARK: - Round 4, finding 2

    /// The daemon refuses to launch an app the moment its bundle reports
    /// another version (or none, mid-swap), read at the time of asking with
    /// no poll run; the version it runs lets launches through.
    func test_10_r4_2_k_aChangedBundleRefusesLaunchesAtOnceWithNoPoll() {
        let world = WatcherWorld(onDisk: running)
        let watcher = world.watcher(running: running, bundleURL: bundleURL)
        XCTAssertFalse(watcher.bundleChanged)
        XCTAssertNil(watcher.launchRefusal())

        world.onDisk = .init(shortVersion: "0.4.586", build: "586")
        XCTAssertTrue(watcher.bundleChanged)
        let refusal = watcher.launchRefusal()
        XCTAssertTrue(refusal?.contains("an update is installing") == true, refusal ?? "nil")
        XCTAssertTrue(refusal?.contains("0.4.586 (586)") == true, refusal ?? "nil")

        world.onDisk = nil
        XCTAssertNotNil(watcher.launchRefusal(), "a bundle mid-swap let a launch through")

        world.onDisk = running
        XCTAssertNil(watcher.launchRefusal())
        XCTAssertEqual(world.restarts, [], "asking restarted the daemon")
    }

    /// Before the swap (the bundle still the running version), the host's
    /// update mark refuses launches, but only for the version it names and
    /// only within its lifetime.
    func test_10_r4_2_k_theHostsUpdateMarkRefusesLaunchesForItsVersionOnly() {
        let world = WatcherWorld(onDisk: running)
        let mark = MarkBox()
        let watcher = ApplicationSuiteDaemonBundleWatcher(
            bundleURL: bundleURL, running: running, jobLabel: "com.example.suite.adhd",
            now: world.now, readVersion: world.read, restartJob: world.restart, readUpdateMark: mark.read)
        XCTAssertNil(watcher.launchRefusal())

        mark.value = ApplicationSuiteUpdateInstallMark(replacing: running, since: world.now())
        let refusal = watcher.launchRefusal()
        XCTAssertTrue(refusal?.contains("an update is installing") == true, refusal ?? "nil")

        world.advance(by: ApplicationSuiteUpdateInstallMark.lifetime + 1)
        XCTAssertNil(watcher.launchRefusal(), "a lapsed mark still refused launches")

        mark.value = ApplicationSuiteUpdateInstallMark(
            replacing: .init(shortVersion: "0.4.584", build: "584"), since: world.now())
        XCTAssertNil(watcher.launchRefusal(), "a mark for another version refused this daemon's launches")
    }

    /// The mark is written to, read from and removed from the suite's
    /// shared preferences (a scratch file here).
    func test_10_r4_2_k_theUpdateMarkRoundTripsThroughTheSharedPreferences() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("UpdateMark-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let defaults = try XCTUnwrap(UserDefaults(suiteName: folder.appendingPathComponent("Shared.plist").path))
        XCTAssertNil(ApplicationSuiteUpdateInstallMark.read(from: defaults))
        let since = Date(timeIntervalSince1970: 1_800_000_000)
        ApplicationSuiteUpdateInstallMark(replacing: running, since: since).write(to: defaults)
        XCTAssertEqual(ApplicationSuiteUpdateInstallMark.read(from: defaults),
                       ApplicationSuiteUpdateInstallMark(replacing: running, since: since))
        ApplicationSuiteUpdateInstallMark.clear(in: defaults)
        XCTAssertNil(ApplicationSuiteUpdateInstallMark.read(from: defaults))
    }
}

extension ApplicationSuiteDaemonBundleWatcherTests {

    /// A settable update mark.
    final class MarkBox: @unchecked Sendable {
        private let lock = NSLock()
        private var mark: ApplicationSuiteUpdateInstallMark?

        var value: ApplicationSuiteUpdateInstallMark? {
            get { lock.withLock { mark } }
            set { lock.withLock { mark = newValue } }
        }

        var read: @Sendable () -> ApplicationSuiteUpdateInstallMark? { { [self] in value } }
    }

    /// The watcher's fakes: a settable clock, the bundle's version on disk
    /// and a recording restarter.
    final class WatcherWorld: @unchecked Sendable {
        private let lock = NSLock()
        private var time = Date(timeIntervalSinceReferenceDate: 0)
        private var disk: ApplicationSuiteDaemonBundleWatcher.Version?
        private var restarted: [String] = []
        private var failing = false

        init(onDisk: ApplicationSuiteDaemonBundleWatcher.Version?) {
            disk = onDisk
        }

        var onDisk: ApplicationSuiteDaemonBundleWatcher.Version? {
            get { lock.withLock { disk } }
            set { lock.withLock { disk = newValue } }
        }

        var failsRestart: Bool {
            get { lock.withLock { failing } }
            set { lock.withLock { failing = newValue } }
        }

        var restarts: [String] { lock.withLock { restarted } }

        func advance(by seconds: TimeInterval) {
            lock.withLock { time.addTimeInterval(seconds) }
        }

        var now: @Sendable () -> Date { { [self] in lock.withLock { time } } }

        var read: @Sendable (URL) -> ApplicationSuiteDaemonBundleWatcher.Version? {
            { [self] _ in onDisk }
        }

        var restart: @Sendable (String) throws -> Void {
            { [self] label in
                let fails = lock.withLock { () -> Bool in
                    restarted.append(label)
                    return failing
                }
                if fails { throw ApplicationSuiteDaemonBundleWatcher.RestartError.launchctlFailed(status: 113) }
            }
        }

        func watcher(
            running: ApplicationSuiteDaemonBundleWatcher.Version, bundleURL: URL,
            settleDelay: TimeInterval = 5, retryDelay: TimeInterval = 60
        ) -> ApplicationSuiteDaemonBundleWatcher {
            ApplicationSuiteDaemonBundleWatcher(
                bundleURL: bundleURL, running: running, jobLabel: "com.example.suite.adhd",
                settleDelay: settleDelay, retryDelay: retryDelay,
                now: now, readVersion: read, restartJob: restart)
        }
    }
}
