import AgenticDeveloperHubSDKMacOS
import AppKit

extension SampleSuite {

    /// Runs with `SAMPLE_SUITE_PROBE=1`: no window, driven over stdin and
    /// stdout (`SampleSuiteProbe`), held at `.prohibited` so it never comes
    /// forward.
    static let probeVariable = "SAMPLE_SUITE_PROBE"
    static let appliesPolicyVariable = "SAMPLE_SUITE_PROBE_APPLIES_POLICY"
    /// Lets the host register and unregister the daemon under a scratch
    /// home, for the one live registration check (`1`).
    static let registersDaemonVariable = "SAMPLE_SUITE_REGISTERS_DAEMON"
    /// Lets an app connect to the daemon and attach under a scratch home,
    /// never registering it (`1`), so a helper counts as a running app of
    /// the suite in the live daemon checks.
    static let connectsDaemonVariable = "SAMPLE_SUITE_CONNECTS_DAEMON"

    /// What the sample adds to an app built from the suite's starting type:
    /// its window, or under the test probe the probe.
    @MainActor
    static func attachSampleParts(to app: ApplicationSuiteAppDelegate) {
        let environment = ProcessInfo.processInfo.environment
        attachSettingsParts(to: app)
        if environment[probeVariable] == "1" {
            // `SAMPLE_SUITE_PROBE_APPLIES_POLICY=1` lets the policy apply, for
            // a live check of the real Dock state; an app launched in the
            // background is still never activated.
            app.holdsActivationProhibited = environment[appliesPolicyVariable] != "1"
            app.daemonAlertPresenter = SampleSuiteRecordedDaemonAlert()
            app.registersDaemonUnderTestHome = environment[registersDaemonVariable] == "1"
            app.connectsToDaemonUnderTestHome = environment[connectsDaemonVariable] == "1"
            app.didLaunch = { app in SampleSuiteProbe.start(for: app) }
        } else {
            app.didLaunch = { app in SampleSuiteWindowKeeper.show(title: app.appName) }
        }
    }
}

/// Keeps the sample window alive for the run.
@MainActor
enum SampleSuiteWindowKeeper {
    private static var window: SampleSuiteWindow?

    static func show(title: String) {
        let window = SampleSuiteWindow(title: title)
        window.show()
        self.window = window
    }
}
