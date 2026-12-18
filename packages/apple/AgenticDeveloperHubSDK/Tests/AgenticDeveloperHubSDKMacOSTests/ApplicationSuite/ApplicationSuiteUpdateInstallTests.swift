@testable import AgenticDeveloperHubSDKMacOS
import Sparkle
import XCTest

/// Criterion 7.6 (d) over fakes: before Sparkle installs an update, the
/// suite's host quits every running helper through its process control, by
/// pid. The updater event is Sparkle's own delegate call made on the
/// policy the host's `AppUpdater` holds; no update is checked for,
/// downloaded or installed, and no real process is touched.
@MainActor
final class ApplicationSuiteUpdateInstallTests: XCTestCase {

    private var bundle: FakeHostBundle!
    private var processes: FakeProcessControl!
    private let updater = SPUUpdater(
        hostBundle: .main, applicationBundle: .main,
        userDriver: SPUStandardUserDriver(hostBundle: .main, delegate: nil), delegate: nil)

    override func setUp() async throws {
        try await super.setUp()
        bundle = try FakeHostBundle(helpers: ["ADCode", "ADWeb", "ADGit"])
        processes = FakeProcessControl()
    }

    override func tearDown() async throws {
        bundle.remove()
        try await super.tearDown()
    }

    /// A host over the fakes, its helpers those of `bundle`.
    private func host() -> ApplicationSuiteHostAppDelegate {
        ApplicationSuiteHostAppDelegate(
            definition: ApplicationSuiteFixture.definition(helpers: ["ADCode", "ADWeb", "ADGit"]),
            hostBundleURL: bundle.url, environment: [:], processes: processes,
            statusItemHost: FakeStatusItemHost(), presentationStore: InMemoryHostPresentationStore())
    }

    /// The policy as `quitsHelpersBeforeInstalling(with:)` wires it: its
    /// `beforeInstall` is the host's preparation.
    private func policy(for host: ApplicationSuiteHostAppDelegate) -> AppUpdaterPolicy {
        let policy = AppUpdaterPolicy(checksInBackground: true)
        policy.beforeInstall = { [weak host] in
            _ = await host?.prepareForUpdateInstall()
        }
        return policy
    }

    /// Sparkle's relaunch call, answered once the install handler runs.
    private func postponeRelaunch(on policy: AppUpdaterPolicy) async -> (postponed: Bool, installed: Bool) {
        var installed = false
        let postponed = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            let postponed = policy.updater(
                updater, shouldPostponeRelaunchForUpdate: SUAppcastItem.empty(),
                untilInvokingBlock: {
                    installed = true
                    continuation.resume(returning: true)
                })
            if !postponed { continuation.resume(returning: false) }
        }
        return (postponed, installed)
    }

    /// 7.6.10: Sparkle says it will install, and every running helper is
    /// asked to quit through `ApplicationSuiteProcessControl.terminate`, by
    /// pid, before the relaunch goes on.
    func test_7_6_10_k_theHostQuitsEveryRunningHelperBeforeAnUpdateInstalls() async {
        let host = host()
        let code = processes.addRunning(at: bundle.helperURL("ADCode"))
        let web = processes.addRunning(at: bundle.helperURL("ADWeb"))
        let policy = policy(for: host)

        policy.updater(updater, willInstallUpdate: SUAppcastItem.empty())
        let relaunch = await postponeRelaunch(on: policy)

        XCTAssertTrue(relaunch.postponed, "the relaunch waits for the helpers")
        XCTAssertTrue(relaunch.installed)
        XCTAssertEqual(Set(processes.terminated), [code, web])
        XCTAssertFalse(processes.isRunning(code))
        XCTAssertFalse(processes.isRunning(web))
    }

    /// 7.6.10: the host's own preparation, the one its updater runs,
    /// terminates the helpers running from its bundle and nothing else: a
    /// copy of a helper running from elsewhere is left alone.
    func test_7_6_10_k_thePreparationQuitsOnlyTheHostsHelpersByPid() async {
        let host = host()
        let code = processes.addRunning(at: bundle.helperURL("ADCode"))
        let elsewhere = processes.addRunning(at: bundle.root.appendingPathComponent("Build/ADCode.app"))

        let results = await host.prepareForUpdateInstall()

        XCTAssertEqual(processes.terminated, [code])
        XCTAssertTrue(processes.isRunning(elsewhere))
        XCTAssertEqual(results.map(\.name), ["ADCode", "ADWeb", "ADGit"])
        XCTAssertEqual(results.first?.pids, [code])
        XCTAssertTrue(results.allSatisfy(\.didQuit))
    }

    /// 7.6.10: with nothing to run before an install, Sparkle's relaunch is
    /// not postponed.
    func test_7_6_10_k_anUpdaterWithNoPreparationDoesNotPostpone() async {
        let policy = AppUpdaterPolicy(checksInBackground: true)
        let relaunch = await postponeRelaunch(on: policy)
        XCTAssertFalse(relaunch.postponed)
        XCTAssertFalse(relaunch.installed)
    }

    /// 7.6.11: a helper that is not running is not asked to quit.
    func test_7_6_11_k_aHelperThatIsNotRunningIsNotAskedToQuit() async {
        let host = host()
        let git = processes.addRunning(at: bundle.helperURL("ADGit"))

        let results = await host.prepareForUpdateInstall()

        XCTAssertEqual(processes.terminated, [git])
        let byName = Dictionary(uniqueKeysWithValues: results.map { ($0.name, $0) })
        XCTAssertEqual(byName["ADCode"]?.wasRunning, false)
        XCTAssertEqual(byName["ADWeb"]?.wasRunning, false)
        XCTAssertEqual(byName["ADGit"]?.pids, [git])
    }

    /// 7.6.11: with no helper running, nothing is asked to quit and the
    /// relaunch goes on.
    func test_7_6_11_k_noRunningHelperMeansNoQuitAndTheInstallGoesOn() async {
        let policy = policy(for: host())
        let relaunch = await postponeRelaunch(on: policy)
        XCTAssertTrue(relaunch.installed)
        XCTAssertEqual(processes.terminated, [])
    }

    /// 7.6.11: the install waits for a helper that does not exit, up to the
    /// launcher's timeout, and reports it in its result's `stillRunning`;
    /// the relaunch then goes on.
    func test_7_6_11_k_aHelperThatDoesNotExitIsWaitedForAndReported() async {
        let host = host()
        let stuck = processes.addRunning(at: bundle.helperURL("ADWeb"))
        processes.ignoresTerminate = [stuck]
        let started = Date()

        let results = await host.prepareForUpdateInstall()

        XCTAssertGreaterThanOrEqual(Date().timeIntervalSince(started), host.launcher.quitTimeout - 0.1)
        XCTAssertEqual(processes.terminated, [stuck])
        let web = results.first { $0.name == "ADWeb" }
        XCTAssertEqual(web?.stillRunning, [stuck])
        XCTAssertEqual(web?.didQuit, false)

        let relaunch = await postponeRelaunch(on: policy(for: host))
        XCTAssertTrue(relaunch.installed, "a helper that does not exit does not hold the install forever")
    }

    /// 7.6.10: Sparkle's two calls of one install run the preparation once.
    func test_7_6_10_k_oneInstallRunsThePreparationOnce() async {
        let policy = AppUpdaterPolicy(checksInBackground: true)
        var runs = 0
        policy.beforeInstall = {
            runs += 1
            try? await Task.sleep(for: .milliseconds(50))
        }
        policy.updater(updater, willInstallUpdate: SUAppcastItem.empty())
        let relaunch = await postponeRelaunch(on: policy)
        XCTAssertTrue(relaunch.installed)
        XCTAssertEqual(runs, 1)
    }

    // MARK: - 8.10

    /// 8.10: a helper still being opened when the preparation starts is
    /// waited for and then quit, so it cannot go on as the old build.
    func test_8_10_k_aLaunchInFlightIsWaitedForAndQuit() async throws {
        let host = host()
        processes.openDelay = .milliseconds(200)
        let launch = Task { try await host.launcher.launch("ADWeb") }
        while processes.opened.isEmpty { await Task.yield() }

        let results = await host.prepareForUpdateInstall()
        let pid = try await launch.value

        XCTAssertEqual(processes.terminated, [pid])
        XCTAssertFalse(processes.isRunning(pid))
        XCTAssertEqual(results.first { $0.name == "ADWeb" }?.pids, [pid])
    }

    /// 8.10: once the preparation has started, no helper is launched: the
    /// launch fails with `updateInstalling` and nothing is opened.
    func test_8_10_k_newLaunchesAreRefusedDuringTheInstall() async {
        let host = host()
        await host.prepareForUpdateInstall()

        XCTAssertTrue(host.launcher.isRefusingLaunches)
        do {
            try await host.launcher.launch("ADCode")
            XCTFail("a launch during an update install must fail")
        } catch {
            XCTAssertEqual(error as? ApplicationSuiteLaunchError, .updateInstalling("ADCode"))
        }
        XCTAssertTrue(processes.opened.isEmpty)
    }

    /// 8.10: a launch made while the preparation waits for helpers to quit
    /// is refused too, and the result reports only what was running.
    func test_8_10_k_aLaunchDuringTheQuitWaitIsRefused() async throws {
        let host = host()
        let stuck = processes.addRunning(at: bundle.helperURL("ADWeb"))
        processes.ignoresTerminate = [stuck]
        let preparation = Task { await host.prepareForUpdateInstall() }
        while processes.terminated.isEmpty { await Task.yield() }

        await XCTAssertThrowsErrorAsync(try await host.launcher.launch("ADCode"))
        _ = await preparation.value

        XCTAssertTrue(processes.opened.isEmpty)
    }

    /// 8.10: when the install ends without replacing the bundle (Sparkle
    /// aborts the cycle), helpers can be launched again.
    func test_8_10_k_launchesAreAllowedAgainWhenTheUpdateAborts() async throws {
        let host = host()
        let policy = policy(for: host)
        policy.updateDidAbort = { [weak host] in host?.updateInstallDidEnd() }
        await host.prepareForUpdateInstall()

        policy.updater(updater, didAbortWithError: NSError(domain: "SUSparkleErrorDomain", code: 4007))
        for _ in 0..<100 where host.launcher.isRefusingLaunches { await Task.yield() }

        XCTAssertFalse(host.launcher.isRefusingLaunches)
        let pid = try await host.launcher.launch("ADCode")
        XCTAssertEqual(processes.runningProcesses(at: bundle.helperURL("ADCode")), [pid])
    }

    /// 8.10: a cancelled preparation lets helpers be launched again at once.
    func test_8_10_k_aCancelledPreparationAllowsLaunchesAgain() async {
        let host = host()
        let preparation = Task { await host.prepareForUpdateInstall() }
        preparation.cancel()
        _ = await preparation.value
        XCTAssertFalse(host.launcher.isRefusingLaunches)
    }

    // MARK: - 10.1 an update installed as the host quits

    /// The host wired to `policy` as `quitsHelpersBeforeInstalling(with:)`
    /// wires its updater, with Sparkle's install-on-quit announced.
    private func hostInstallingOnQuit() -> (ApplicationSuiteHostAppDelegate, AppUpdaterPolicy) {
        let host = host()
        let policy = AppUpdaterPolicy(checksInBackground: true)
        host.quitsHelpersBeforeInstalling(with: policy)
        let handled = policy.updater(
            updater, willInstallUpdateOnQuit: SUAppcastItem.empty(), immediateInstallationBlock: {})
        XCTAssertFalse(handled, "Sparkle keeps the install on quit")
        return (host, policy)
    }

    /// The host's answer to a quit, and when the held quit was let go.
    private func quit(_ host: ApplicationSuiteHostAppDelegate) async -> NSApplication.TerminateReply {
        var reply = NSApplication.TerminateReply.terminateCancel
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            reply = host.terminationReply { continuation.resume() }
            if reply != .terminateLater { continuation.resume() }
        }
        return reply
    }

    /// 10.1: with an update to install as the host quits, the quit is held
    /// until every running helper has been quit, by pid.
    func test_10_1_k_anInstallOnQuitHoldsTheQuitUntilTheHelpersAreQuit() async {
        let (host, policy) = hostInstallingOnQuit()
        let code = processes.addRunning(at: bundle.helperURL("ADCode"))
        let web = processes.addRunning(at: bundle.helperURL("ADWeb"))
        XCTAssertTrue(policy.installsUpdateOnQuit)

        let reply = await quit(host)

        XCTAssertEqual(reply, .terminateLater)
        XCTAssertEqual(Set(processes.terminated), [code, web])
        XCTAssertFalse(processes.isRunning(code))
        XCTAssertFalse(processes.isRunning(web))
        XCTAssertTrue(host.launcher.isRefusingLaunches, "no helper starts while the host goes")
    }

    /// 10.1: with no update waiting for the quit, the host quits at once and
    /// leaves its helpers running.
    func test_10_1_k_aQuitWithNoUpdateWaitingQuitsAtOnceAndLeavesTheHelpers() async {
        let host = host()
        host.quitsHelpersBeforeInstalling(with: AppUpdaterPolicy(checksInBackground: true))
        let code = processes.addRunning(at: bundle.helperURL("ADCode"))

        let reply = await quit(host)

        XCTAssertEqual(reply, .terminateNow)
        XCTAssertEqual(processes.terminated, [])
        XCTAssertTrue(processes.isRunning(code))
    }

    /// 10.1: once Sparkle aborts the cycle, the install no longer waits for
    /// the quit, and the quit is not held.
    func test_10_1_k_anAbortedUpdateNoLongerHoldsTheQuit() async {
        let (host, policy) = hostInstallingOnQuit()
        policy.updater(updater, didAbortWithError: NSError(domain: "SUSparkleErrorDomain", code: 4007))
        XCTAssertFalse(policy.installsUpdateOnQuit)
        let reply = await quit(host)
        XCTAssertEqual(reply, .terminateNow)
    }

    /// 10.1: the hold is bounded: a launch that never finishes opening does
    /// not keep the host from quitting past `installOnQuitTimeout`.
    func test_10_1_k_theHoldEndsAtTheTimeoutWhenAHelperNeverFinishesLaunching() async {
        let (host, policy) = hostInstallingOnQuit()
        processes.openDelay = .seconds(60)
        let launch = Task { try await host.launcher.launch("ADWeb") }
        while processes.opened.isEmpty { await Task.yield() }
        let started = Date()

        let reply = await quit(host)

        let held = Date().timeIntervalSince(started)
        XCTAssertEqual(reply, .terminateLater)
        XCTAssertGreaterThanOrEqual(held, host.installOnQuitTimeout - 0.1)
        XCTAssertLessThan(held, host.installOnQuitTimeout + 5)
        XCTAssertTrue(policy.installsUpdateOnQuit, "the policy, held as `AppUpdater` holds it")
        launch.cancel()
    }

    /// Asserts that `expression` throws.
    private func XCTAssertThrowsErrorAsync<T>(
        _ expression: @autoclosure () async throws -> T, file: StaticString = #filePath, line: UInt = #line
    ) async {
        do {
            _ = try await expression()
            XCTFail("expected an error", file: file, line: line)
        } catch {}
    }
}
