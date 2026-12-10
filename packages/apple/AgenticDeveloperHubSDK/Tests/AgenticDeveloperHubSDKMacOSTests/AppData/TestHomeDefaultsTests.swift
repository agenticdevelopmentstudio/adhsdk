import AppKit
import Testing
@testable import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKMacOS
import AgenticDeveloperHubSDKPermissions

/// applescript-read-write 10 (A): a copy under a test home never writes the
/// owner's defaults domain.
@MainActor
@Suite("A test home keeps out of the owner's defaults", .serialized)
struct TestHomeDefaultsTests {

    @Test("an in-memory defaults keeps typed writes and saves none")
    func inMemoryDefaultsKeepsTypedWrites() {
        let defaults = InMemoryUserDefaults()
        let key = "testHomeDefaultsTests.flag.\(UUID().uuidString)"
        defaults.set(true, forKey: key)
        defaults.set(7, forKey: key + ".int")
        defaults.set(Data([1, 2]), forKey: key + ".data")
        #expect(defaults.bool(forKey: key))
        #expect(defaults.integer(forKey: key + ".int") == 7)
        #expect(defaults.data(forKey: key + ".data") == Data([1, 2]))
        #expect(defaults.storedKeys.count == 3)
        // Nothing reached the process's own domain.
        #expect(UserDefaults.standard.object(forKey: key) == nil)
        defaults.removeObject(forKey: key)
        #expect(!defaults.bool(forKey: key))
    }

    @Test("an in-memory defaults does not read the owner's values")
    func inMemoryDefaultsStartsEmpty() {
        let key = "testHomeDefaultsTests.owner.\(UUID().uuidString)"
        UserDefaults.standard.set("owner", forKey: key)
        defer { UserDefaults.standard.removeObject(forKey: key) }
        #expect(InMemoryUserDefaults().string(forKey: key) == nil)
    }

    @Test("a test home has no autosave names")
    func autosaveNamesAreDroppedUnderATestHome() {
        #expect(TestHomeAutosave.name("notes-split-4", isTestHome: true) == nil)
        #expect(TestHomeAutosave.splitName("notes-split-4", isTestHome: true) == nil)
        #expect(TestHomeAutosave.splitName("notes-split-4", isTestHome: false) == "notes-split-4")
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 100, height: 100),
                              styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        TestHomeAutosave.setFrameName("TestHomeDefaultsTests.window", on: window, isTestHome: true)
        #expect(window.frameAutosaveName.isEmpty)
    }

    @Test("installing a test home moves the permission records and file types to memory")
    func installMovesTheFlagsToMemory() throws {
        let oldSettings = UserSettings.shared
        let oldRecords = PermissionRecords.defaults
        let oldTypes = CustomFileTypeMappings.defaults
        defer {
            UserSettings.shared = oldSettings
            PermissionRecords.defaults = oldRecords
            CustomFileTypeMappings.defaults = oldTypes
        }
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("TestHomeDefaultsTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let url = try #require(TestHomeSettings.installIfNeeded(environment: ["APP_TEST_HOME": home.path]))
        #expect(url.path.hasPrefix(home.path))
        #expect(PermissionRecords.defaults is InMemoryUserDefaults)
        #expect(CustomFileTypeMappings.defaults is InMemoryUserDefaults)
        // No first-launch walkthrough: its app-modal alert refuses (and beeps
        // for) every action a script sends to another window.
        #expect(PermissionWalkthrough.isComplete)

        let service = "testHomeDefaultsTests.\(UUID().uuidString)"
        KeychainPermissionLedger.record(.granted, service: service)
        #expect(KeychainPermissionLedger.status(service: service) == .granted)
        #expect(UserDefaults.standard.dictionaryRepresentation().keys.allSatisfy { !$0.contains(service) })
    }

    @Test("a test home's permission records start with the walkthrough done, and only in memory")
    func testHomeRecordsSkipTheWalkthrough() {
        let records = TestHomeSettings.permissionRecords()
        #expect(records is InMemoryUserDefaults)
        #expect(records.bool(forKey: PermissionWalkthrough.walkthroughCompleteKey))
        #expect(TestHomeSettings.permissionRecords() !== records)
    }

    @Test("without a test home nothing moves")
    func noTestHomeChangesNothing() {
        let oldRecords = PermissionRecords.defaults
        #expect(TestHomeSettings.installIfNeeded(environment: [:]) == nil)
        #expect(PermissionRecords.defaults === oldRecords)
    }
}
