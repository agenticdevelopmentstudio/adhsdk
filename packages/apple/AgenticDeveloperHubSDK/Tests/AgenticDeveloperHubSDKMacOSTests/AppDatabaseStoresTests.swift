import XCTest
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKDatabase
import AgenticDeveloperHubSDKMarkdown
@testable import AgenticDeveloperHubSDKMacOS

/// The stores above the Database tier in an app's one file: the partner's
/// store beside the projects and notations, and the notes beside the GRDB
/// stores on one pool, each keeping its data across a reopen.
final class AppDatabaseStoresTests: XCTestCase {

    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("AppDatabaseStoresTests-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private var fileURL: URL { directory.appendingPathComponent("App.db") }

    func test_partnerProjectsAndNotations_shareOneFile_andKeepTheirDataAcrossAReopen() throws {
        let repo = GitRepo(path: "/tmp/demo", name: "demo")
        let key = NotationKey(
            projectID: repo.id, projectName: "demo", projectPath: "/tmp/demo", branch: "main", forkPoint: "abc")
        let notationID: UUID
        do {
            let app = try AppDatabase(url: fileURL)
            let partner = try PartnerStore(database: app)
            let projects = try ProjectDatabase(database: app)
            let notations = try NotationsStore(database: app)
            try partner.setValue("on", forKey: "enabled")
            try projects.insert(repo)
            notationID = try notations.save(id: nil, key: key, content: "note").id
        }

        let app = try AppDatabase(url: fileURL)
        let partner = try PartnerStore(database: app)
        XCTAssertEqual(try partner.value(forKey: "enabled"), "on")
        XCTAssertEqual(try partner.schemaVersion(), PartnerStore.currentSchemaVersion)
        XCTAssertEqual(try ProjectDatabase(database: app).repo(id: repo.id)?.name, "demo")
        XCTAssertEqual(try NotationsStore(database: app).notation(id: notationID)?.content, "note")
    }

    func test_notesAndBrowserStores_shareOnePool_andKeepTheirDataAcrossAReopen() throws {
        let documentID: String
        do {
            let app = try AppDatabase(url: fileURL)
            let notes = try MarkdownStore(database: app.pool, customerID: "cust-1", ecosystemID: "eco-1")
            let history = try BrowserHistoryStore(database: app.pool)
            let settings = try SharedSettingsStore(database: app.pool)
            documentID = try notes.createDocument(content: "# Hello", markers: [.note]).id
            _ = try history.record(URL(string: "https://example.com/")!, title: "Example")
            _ = try settings.set(Data(#""dark""#.utf8), forKey: "theme")
        }

        let app = try AppDatabase(url: fileURL)
        let notes = try MarkdownStore(database: app.pool, customerID: "cust-1", ecosystemID: "eco-1")
        XCTAssertEqual(try notes.document(id: documentID)?.content, "# Hello")
        XCTAssertEqual(try BrowserHistoryStore(database: app.pool).count(), 1)
        XCTAssertEqual(try SharedSettingsStore(database: app.pool).value(forKey: "theme")?.value, Data(#""dark""#.utf8))
    }

    func test_partnerPaths_inTheSupportFolder() {
        let support = URL(fileURLWithPath: "/tmp/home/Library/Application Support/ADKitchen", isDirectory: true)
        let home = URL(fileURLWithPath: "/tmp/home", isDirectory: true)
        let paths = PartnerPaths(supportDirectory: support, home: home)
        XCTAssertEqual(paths.directory.path, "/tmp/home/Library/Application Support/ADKitchen/partner")
        XCTAssertEqual(paths.mcpConfig.path, "/tmp/home/Library/Application Support/ADKitchen/partner/mcp.json")
        XCTAssertEqual(paths.skillsDirectory.path, "/tmp/home/.claude/skills")
    }

    func test_partnerPaths_inTheDotfolder_asBefore() {
        let home = URL(fileURLWithPath: "/tmp/home", isDirectory: true)
        XCTAssertEqual(PartnerPaths(home: home, token: "adkitchen").directory.path, "/tmp/home/.adkitchen/partner")
    }
}
