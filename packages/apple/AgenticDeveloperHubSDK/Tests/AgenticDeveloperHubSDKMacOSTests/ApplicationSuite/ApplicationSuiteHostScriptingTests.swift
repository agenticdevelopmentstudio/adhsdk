@testable import AgenticDeveloperHubSDKMacOS
import AppKit
import XCTest

/// Criterion 13.10 (a, b): the host's own AppleScript terms, the suite's
/// update terms, answered by its `AppUpdatesFeature` through the host's
/// delegate; with no feature (under a test home) `can check for updates`
/// reads false and `check for updates` returns an error at once.
@MainActor
final class ApplicationSuiteHostScriptingTests: XCTestCase {

    private var bundle: FakeHostBundle!
    private var savedDelegate: (any NSApplicationDelegate)?

    override func setUp() async throws {
        try await super.setUp()
        bundle = try FakeHostBundle(helpers: ["ADCode"])
        savedDelegate = NSApplication.shared.delegate
    }

    override func tearDown() async throws {
        NSApplication.shared.delegate = savedDelegate
        bundle.remove()
        try await super.tearDown()
    }

    private func host() -> ApplicationSuiteHostAppDelegate {
        ApplicationSuiteHostAppDelegate(
            definition: ApplicationSuiteFixture.definition(helpers: ["ADCode"]),
            hostBundleURL: bundle.url, environment: [:], processes: FakeProcessControl(),
            statusItemHost: FakeStatusItemHost(), presentationStore: InMemoryHostPresentationStore())
    }

    final class Updater {
        var automatic = false
        var canCheck = true
        var quietChecks = 0
    }

    private func updates(_ updater: Updater) -> AppUpdatesFeature {
        AppUpdatesFeature(
            checkForUpdates: {}, canCheckForUpdates: { updater.canCheck },
            installsUpdatesAutomatically: { updater.automatic },
            setInstallsUpdatesAutomatically: { updater.automatic = $0 },
            offersAutomaticInstall: true, checkQuietly: { updater.quietChecks += 1 })
    }

    private static let checkDescription: NSScriptCommandDescription = {
        // swiftlint:disable:next force_unwrapping
        NSScriptCommandDescription(
            suiteName: "Agentic Developer Kitchen Suite", commandName: "check for updates",
            dictionary: ["CommandClass": "CheckForUpdatesCommand", "AppleEventCode": "UpCk",
                         "AppleEventClassCode": "Wpt "])!
    }()

    /// 13.10 (a): the host claims exactly the update keys, and answers them
    /// and the command from its feature.
    func test_13_10_a_theUpdateTermsAnswerFromTheFeature() throws {
        let host = host()
        let updater = Updater()
        host.hostScripting.updates = updates(updater)
        XCTAssertTrue(host.application(NSApplication.shared,
                                       delegateHandlesKey: "scriptingInstallsUpdatesAutomatically"))
        XCTAssertTrue(host.application(NSApplication.shared, delegateHandlesKey: "scriptingCanCheckForUpdates"))
        XCTAssertFalse(host.application(NSApplication.shared, delegateHandlesKey: "scriptingSomethingElse"))
        XCTAssertEqual(host.value(forUndefinedKey: "scriptingCanCheckForUpdates") as? Bool, true)
        XCTAssertEqual(host.value(forUndefinedKey: "scriptingInstallsUpdatesAutomatically") as? Bool, false)
        host.setValue(true, forUndefinedKey: "scriptingInstallsUpdatesAutomatically")
        XCTAssertTrue(updater.automatic)
        XCTAssertEqual(host.value(forUndefinedKey: "scriptingInstallsUpdatesAutomatically") as? Bool, true)

        NSApplication.shared.delegate = host
        let command = CheckForUpdatesCommand(commandDescription: Self.checkDescription)
        XCTAssertEqual(command.performMain() as? Bool, true)
        XCTAssertEqual(command.scriptErrorNumber, 0)
        XCTAssertEqual(updater.quietChecks, 1)
    }

    /// 13.10 (b): with no feature, `can check for updates` reads false, the
    /// setter is refused, and `check for updates` returns an error at once.
    func test_13_10_b_noFeatureReadsFalseAndTheCommandFails() {
        let host = host()
        var refusals: [ScriptingError] = []
        host.hostScripting.reportScriptingError = { refusals.append($0) }
        XCTAssertNil(host.hostScripting.updates)
        XCTAssertTrue(host.application(NSApplication.shared, delegateHandlesKey: "scriptingCanCheckForUpdates"))
        XCTAssertEqual(host.value(forUndefinedKey: "scriptingCanCheckForUpdates") as? Bool, false)
        XCTAssertEqual(host.value(forUndefinedKey: "scriptingInstallsUpdatesAutomatically") as? Bool, false)
        host.setValue(true, forUndefinedKey: "scriptingInstallsUpdatesAutomatically")
        XCTAssertEqual(refusals.count, 1)
        XCTAssertNil(host.feature(AppUpdatesFeature.self))

        NSApplication.shared.delegate = host
        let command = CheckForUpdatesCommand(commandDescription: Self.checkDescription)
        let started = Date()
        XCTAssertNil(command.performMain())
        XCTAssertLessThan(Date().timeIntervalSince(started), 1)
        XCTAssertEqual(command.scriptErrorNumber, Int(errOSACantAssign))
        XCTAssertEqual(command.scriptErrorString, "This build has no update feed.")
    }

    /// An unknown key is reported, never raised.
    func test_13_10_anUnknownKeyIsReported() {
        let host = host()
        var refusals: [ScriptingError] = []
        host.hostScripting.reportScriptingError = { refusals.append($0) }
        XCTAssertNil(host.value(forUndefinedKey: "scriptingNoSuchThing"))
        XCTAssertEqual(refusals, [.unknownProperty(class: "application", key: "scriptingNoSuchThing")])
    }
}
