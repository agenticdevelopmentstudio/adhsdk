import XCTest
import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKMacOS

/// The Coding Partner's scripting (Phase 8): the job writes a script makes,
/// the schedule rules, the attention buttons' names, the refused permission
/// settings and the test home's settings layer.
@MainActor
final class PartnerScriptingTests: XCTestCase {

    private var directory: URL!
    private var store: PartnerStore!
    private var settings: SettingsStore!
    private var coordinator: PartnerCoordinator?

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("PartnerScriptingTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        store = try PartnerStore(path: directory.appendingPathComponent("Partner.db").path)
        settings = SettingsStore(with: InMemorySettingsStorageProvider(),
                                 secureSettingsProvider: InMemorySecureSettingsStorageProvider())
    }

    override func tearDown() async throws {
        if let coordinator {
            coordinator.stop()
            await coordinator.controller.stop()
            _ = coordinator.controller.sessions.closeAll()
            coordinator.unregister()
        }
        coordinator = nil
        try? FileManager.default.removeItem(at: directory)
    }

    private func makeCoordinator() -> PartnerCoordinator {
        let settings = settings!
        let made = PartnerCoordinator(
            store: store, paths: PartnerPaths(home: directory, token: "kitchen-test"),
            status: AutomationServerStatus(), terminalEnvironment: { [:] }, registerTools: { _ in },
            projects: { [] }, commandRegistry: CommandRegistry(), detector: ManualSessionEventDetector(),
            settings: settings,
            makeController: { store, sessions, notifier, paths, endpoint in
                PartnerController(
                    store: store, sessions: sessions, notifier: notifier, paths: paths, endpoint: endpoint,
                    findClaude: { "/bin/true" },
                    makeProcess: { configuration, _ in FakePartnerProcess(configuration: configuration) },
                    settings: settings, pid: 4242, isPIDAlive: { _ in false })
            })
        coordinator = made
        return made
    }

    // MARK: - Schedule

    func testAScheduleIsZeroForNoneOrAtLeastAMinute() throws {
        XCTAssertNil(try PartnerCoordinator.scriptedSchedule(0))
        XCTAssertEqual(try PartnerCoordinator.scriptedSchedule(60), 60)
        XCTAssertEqual(try PartnerCoordinator.scriptedSchedule(3600), 3600)
        XCTAssertThrowsError(try PartnerCoordinator.scriptedSchedule(30))
        XCTAssertThrowsError(try PartnerCoordinator.scriptedSchedule(-1))
        XCTAssertThrowsError(try PartnerCoordinator.scriptedSchedule("hourly"))
    }

    // MARK: - Jobs

    func testMakeAddsAJobOfTheScriptsOwnWithItsGuidelines() throws {
        let coordinator = makeCoordinator()
        let made = try coordinator.makeScriptedJob(
            ["name": "  Nightly  ", "guidelines": "look closely", "schedule": 3600, "isEnabled": false])
        let job = try XCTUnwrap(coordinator.scriptedJob(id: made.jobID))
        XCTAssertEqual(job.name, "Nightly")
        XCTAssertEqual(job.guidelines, "look closely")
        XCTAssertEqual(job.scheduleSeconds, 3600)
        XCTAssertFalse(job.isEnabled)
        XCTAssertFalse(job.isBuiltIn)
        XCTAssertEqual(made.stepCount, 0)
    }

    func testMakeRefusesNoNameAReadOnlyPropertyAndABadSchedule() {
        let coordinator = makeCoordinator()
        XCTAssertThrowsError(try coordinator.makeScriptedJob(["guidelines": "g"]))
        XCTAssertThrowsError(try coordinator.makeScriptedJob(["name": "x", "isBuiltIn": true]))
        XCTAssertThrowsError(try coordinator.makeScriptedJob(["name": "x", "schedule": 5]))
        XCTAssertEqual(coordinator.controller.jobs().filter { !$0.isBuiltIn }.count, 0)
    }

    func testUpdateChangesTheStoredJobAndItsGuidelinesFile() throws {
        let coordinator = makeCoordinator()
        let made = try coordinator.makeScriptedJob(["name": "J", "isEnabled": false])
        try coordinator.updateScriptedJob(id: made.jobID, operation: "set guidelines") { $0.guidelines = "new" }
        try coordinator.updateScriptedJob(id: made.jobID, operation: "set schedule") { $0.scheduleSeconds = 120 }
        let job = try XCTUnwrap(coordinator.scriptedJob(id: made.jobID))
        XCTAssertEqual(job.guidelines, "new")
        XCTAssertEqual(job.scheduleSeconds, 120)
        XCTAssertThrowsError(try coordinator.updateScriptedJob(id: "nope", operation: "x") { _ in })
    }

    func testDeleteRemovesAScriptsJobAndRefusesABuiltInOne() throws {
        let coordinator = makeCoordinator()
        let made = try coordinator.makeScriptedJob(["name": "Gone", "isEnabled": false, "guidelines": "g"])
        let file = coordinator.controller.paths.jobsDirectory.appendingPathComponent("\(made.jobID).md")
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        try coordinator.deleteScriptedJob(id: made.jobID)
        XCTAssertNil(coordinator.scriptedJob(id: made.jobID))
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path), "its guidelines file goes with it")
        let builtIn = try XCTUnwrap(coordinator.controller.jobs().first { $0.isBuiltIn })
        XCTAssertThrowsError(try coordinator.deleteScriptedJob(id: builtIn.id))
        XCTAssertNotNil(coordinator.scriptedJob(id: builtIn.id))
        XCTAssertThrowsError(try coordinator.deleteScriptedJob(id: "nope"))
    }

    // MARK: - Attention items

    func testTheButtonNamesAreTheCardsButtons() {
        XCTAssertEqual(ScriptableAttentionItem.buttonName(.discuss), "discuss")
        XCTAssertEqual(ScriptableAttentionItem.buttonName(.resolved), "resolved")
        XCTAssertEqual(ScriptableAttentionItem.buttonName(.confirm), "confirm")
        XCTAssertEqual(ScriptableAttentionItem.buttonName(.sending), "sending")
        XCTAssertEqual(ScriptableAttentionItem.buttonName(.done), "done")
    }

    func testResolveAndConfirmPressOnlyTheButtonTheCardShows() {
        let question = AttentionItem(kind: .question, text: "why?", createdBy: "partner")
        let notification = AttentionItem(kind: .notification, text: "fyi", createdBy: "partner")
        let blocked = AttentionItem(kind: .blocked, text: "stuck", createdBy: "partner")
        typealias Command = AttentionItemScriptCommand
        XCTAssertThrowsError(try Command.requireButton(.confirm, of: question, operation: "confirm"))
        XCTAssertThrowsError(try Command.requireButton(.resolved, of: question, operation: "resolve"))
        XCTAssertThrowsError(try Command.requireButton(.resolved, of: notification, operation: "resolve"))
        XCTAssertThrowsError(try Command.requireButton(.confirm, of: blocked, operation: "confirm"))
        XCTAssertNoThrow(try Command.requireButton(.confirm, of: notification, operation: "confirm"))
        XCTAssertNoThrow(try Command.requireButton(.resolved, of: blocked, operation: "resolve"))
    }

    func testAnAttentionItemReadsFreshFromTheStore() throws {
        let item = AttentionItem(kind: .question, text: "why?", createdBy: "partner")
        try store.insert(item)
        let scripted = ScriptableAttentionItem(itemID: item.id, store: store)
        XCTAssertEqual(scripted.text, "why?")
        XCTAssertEqual(scripted.button, "discuss")
        var done = item
        done.state = .done
        done.completedAt = Date()
        try store.update(done)
        XCTAssertEqual(scripted.attentionState, "done")
        XCTAssertEqual(scripted.button, "done")
        XCTAssertEqual(ScriptableAttentionItem(itemID: "missing", store: store).button, "")
    }

    // MARK: - The partner

    func testThePermissionSettingsAreNeverRead() {
        let partner = ScriptablePartner(feature: makeCoordinator())
        XCTAssertNil(partner.permissionMode)
        XCTAssertNil(partner.allowedTools)
    }

    /// `properties of partner` is what a script may read, never the refused permission settings.
    func testItsPropertiesLeaveThePermissionSettingsOut() {
        let partner = ScriptablePartner(feature: makeCoordinator())
        XCTAssertEqual(Set(partner.scriptingProperties?.keys.map { $0 } ?? []),
                       ["isEnabled", "partnerState", "queuedCount"])
        XCTAssertEqual(ScriptablePartner.className, "coding partner")
    }

    func testEnabledIsTheSettingsSwitch() {
        let coordinator = makeCoordinator()
        let partner = ScriptablePartner(feature: coordinator)
        XCTAssertFalse(partner.isEnabled)
        settings.set(true, for: UserSettings.partnerEnabled)
        XCTAssertTrue(partner.isEnabled)
        XCTAssertEqual(coordinator.value(forScriptingKey: PartnerCoordinator.ScriptingKey.partner) is ScriptablePartner,
                       true)
        XCTAssertNil(coordinator.value(forScriptingKey: "somethingElse"))
    }

    func testATestHomesSettingsWritesStayInMemory() {
        let layered = PartnerCoordinator.settingsStore(isTestHome: true)
        XCTAssertTrue(layered is LayeredSettingsStore)
        XCTAssertTrue(PartnerCoordinator.settingsStore(isTestHome: false) === UserSettings.shared)
    }

    func testATestHomesSettingsWritesLastInItsFile() throws {
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString).appendingPathComponent("partner-settings.sqlite")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let key = UserSetting<Int>("partner.testHomeProbe", default: 0)
        PartnerCoordinator.settingsStore(isTestHome: true, testHomeFile: file).set(7, for: key)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
        XCTAssertEqual(PartnerCoordinator.settingsStore(isTestHome: true, testHomeFile: file).get(key), 7)
        XCTAssertFalse(UserSettings.shared.contains(key), "never the owner's domain")
    }
}
