import AgenticDeveloperHubSDKPermissions
import AppKit
import XCTest
@testable import AgenticDeveloperHubSDKMacOS

/// Criterion 3.5: which permissions are one grant for the whole suite is
/// measured, recorded in a document and in a table code reads
/// (`ApplicationSuitePermissionRecord`), and the Permissions panel follows
/// the table. The panels here are built from the record and nothing else.
@MainActor
final class ApplicationSuitePermissionRecordTests: XCTestCase {

    private typealias Record = ApplicationSuitePermissionRecord
    private typealias Permission = AgenticDeveloperHubSDKPermissions.Permission
    private typealias Panel = PermissionsSettingsPanelViewController

    /// The adhsdk checkout this file is in.
    private static let repoRoot: URL = {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<7 { url.deleteLastPathComponent() }
        return url
    }()

    private func document() throws -> String {
        let url = Self.repoRoot.appendingPathComponent(Record.documentPath)
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// The document as one line of prose: every run of whitespace one space,
    /// so a phrase is found wherever the text wraps.
    private func prose() throws -> String {
        try document().split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// The document's record table: permission name → scope cell.
    private func documentRows() throws -> [String: String] {
        var rows: [String: String] = [:]
        var inTable = false
        for line in try document().components(separatedBy: "\n") {
            if line.hasPrefix("| Permission | Scope") { inTable = true; continue }
            guard inTable else { continue }
            guard line.hasPrefix("|") else { if !rows.isEmpty { break } else { continue } }
            let cells = line.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
            guard cells.count >= 2, !cells[0].hasPrefix("---") else { continue }
            rows[cells[0]] = cells[1]
        }
        return rows
    }

    private func scopeCell(_ scope: ApplicationSuiteSettingScope) -> String {
        scope == .shared ? "shared" : "per-app"
    }

    /// The panel the record builds, its view loaded.
    private func panel(
        permissions: [Permission] = Record.permissions, shared: Set<Permission> = Record.shared
    ) -> Panel {
        let panel = Panel(permissions: permissions, cards: .init(appCardTitle: "SampleHelper", shared: shared))
        panel.view.frame = NSRect(x: 0, y: 0, width: 700, height: 600)
        return panel
    }

    /// Whether the panel's grouping and the record agree: the Shared card
    /// holds exactly the shared ones, the app's card exactly the rest.
    private func disagreements(_ panel: Panel, shared: Set<Permission>) -> [String] {
        var found: [String] = []
        let sharedCard = Set(panel.cardPermissions.first { $0.card == .shared }?.permissions ?? [])
        let appCard = Set(panel.cardPermissions.first { $0.card == .app("SampleHelper") }?.permissions ?? [])
        if sharedCard != shared { found.append("Shared card \(sharedCard) ≠ record \(shared)") }
        let perApp = Set(panel.cardPermissions.flatMap(\.permissions)).subtracting(shared)
        if appCard != perApp { found.append("app card \(appCard) ≠ record \(perApp)") }
        return found
    }

    /// 3.5.1: the document lists every permission the panel shows, each
    /// shared or per-app.
    func test_3_5_1_documentListsEveryPermission() throws {
        let rows = try documentRows()
        XCTAssertEqual(Set(Panel.defaultPermissions), Set(Record.permissions),
                       "the record and the panel's own list differ")
        for entry in Record.entries {
            let cell = try XCTUnwrap(rows[entry.name], "\(entry.name) has no row in \(Record.documentPath)")
            XCTAssertTrue(["shared", "per-app"].contains(cell), cell)
        }
        XCTAssertEqual(rows.count, Record.entries.count)
    }

    /// 3.5.2: the document says how each was measured: the apps, the API,
    /// the date and the macOS version.
    func test_3_5_2_documentSaysHowItWasMeasured() throws {
        let text = try prose()
        for needle in ["SampleSuite", "SampleHelper", "SampleHelperTwo", "AXIsProcessTrustedWithOptions",
                       "notificationSettings", "AEDeterminePermissionToAutomateTarget", Record.measuredOn,
                       Record.measuredOnMacOS] {
            XCTAssertTrue(text.contains(needle), "\(needle) is not in the document")
        }
    }

    /// 3.5.3: only the sample suite's own bundles, under a scratch home.
    func test_3_5_3_onlyTheSampleSuitesBundles() throws {
        let text = try prose()
        XCTAssertTrue(text.contains("APP_TEST_HOME"))
        XCTAssertTrue(text.contains("com.agenticdevelopmentstudio.samplesuite"))
        XCTAssertTrue(text.contains("No Kitchen app and no installed app was read"))
        XCTAssertFalse(text.contains("com.agenticdevelopmentstudio.adkitchen"))
    }

    /// 3.5.4: each app reads its own state with the non-prompting checks,
    /// to the probe's output, never on screen.
    func test_3_5_4_nonPromptingChecksInEachProcess() throws {
        let text = try prose()
        for needle in ["AXTrustedCheckOptionPrompt` false", "`askUserIfNeeded` false",
                       "in its own process", "never on screen"] {
            XCTAssertTrue(text.contains(needle), needle)
        }
    }

    /// 3.5.5: every copy started with `open -g -n` and quit by pid.
    func test_3_5_5_quietLaunchQuitByPid() throws {
        let text = try prose()
        XCTAssertTrue(text.contains("`open -g -n`"))
        XCTAssertTrue(text.contains("quit by pid"))
        XCTAssertFalse(text.contains("System Events"))
    }

    /// 3.5.6: the grant only a person can make is the owner's, named as
    /// such, and a reset always names the sample bundle id.
    func test_3_5_6_personOnlyGrantIsTheOwnersStep() throws {
        let text = try prose()
        XCTAssertTrue(text.contains("grant Accessibility to the sample host `SampleSuite` alone"))
        XCTAssertTrue(text.contains("`tccutil reset Accessibility com.agenticdevelopmentstudio.samplesuite`"))
        let resets = text.components(separatedBy: "tccutil reset").dropFirst()
        for reset in resets {
            XCTAssertTrue(reset.hasPrefix(" Accessibility com.agenticdevelopmentstudio.samplesuite"), reset)
        }
    }

    /// 3.5.7: the record is a table code reads, and the document reflects it.
    func test_3_5_7_documentReflectsTheRecord() throws {
        let rows = try documentRows()
        for entry in Record.entries {
            XCTAssertEqual(rows[entry.name], scopeCell(entry.scope), entry.name)
            XCTAssertFalse(entry.evidence.isEmpty)
        }
    }

    /// 3.5.8: the Shared card holds exactly the record's shared permissions.
    func test_3_5_8_sharedCardIsExactlyTheShared() {
        let built = panel()
        let sharedCard = built.cardPermissions.first { $0.card == .shared }?.permissions ?? []
        XCTAssertEqual(Set(sharedCard), Record.shared)
    }

    /// 3.5.9: every per-app permission is in the app's card, not the Shared one.
    func test_3_5_9_perAppInTheAppsCard() {
        let built = panel()
        let appCard = Set(built.cardPermissions.first { $0.card == .app("SampleHelper") }?.permissions ?? [])
        let sharedCard = Set(built.cardPermissions.first { $0.card == .shared }?.permissions ?? [])
        for entry in Record.entries where entry.scope == .perApp {
            XCTAssertTrue(appCard.contains(entry.permission), entry.name)
            XCTAssertFalse(sharedCard.contains(entry.permission), entry.name)
        }
    }

    /// 3.5.10: the panel built from the record agrees with it, and the
    /// check fails when the grouping and the record disagree.
    func test_3_5_10_panelAndRecordAgree() {
        XCTAssertEqual(disagreements(panel(), shared: Record.shared), [])
        // A panel grouped otherwise than the record is caught.
        let wrong = panel(shared: [.accessibility])
        XCTAssertFalse(disagreements(wrong, shared: Record.shared).isEmpty)
    }

    /// 3.5.11: none shared, no Shared card; all shared, no app card.
    func test_3_5_11_cardsFollowTheRecordsExtremes() {
        let none = panel(shared: [])
        XCTAssertEqual(none.cardPermissions.map(\.card), [.app("SampleHelper")])
        let all = panel(shared: Set(Record.permissions))
        XCTAssertEqual(all.cardPermissions.map(\.card), [.shared])
        XCTAssertEqual(ComposableSettings.ScopeCard.cards(in: none.view).map(\.card), [.app("SampleHelper")])
        XCTAssertEqual(ComposableSettings.ScopeCard.cards(in: all.view).map(\.card), [.shared])
    }

    /// 3.5.12: a permission the panel shows that the record does not list is
    /// per-app, and is noticed.
    func test_3_5_12_unlistedPermissionIsPerAppAndNoticed() {
        let unlisted: Permission = .screenCapture
        XCTAssertEqual(Record.scope(of: unlisted), .perApp)
        let shown = Record.permissions + [unlisted]
        XCTAssertEqual(Record.unlisted(in: shown), [unlisted])
        XCTAssertEqual(Record.unlisted(in: Panel.defaultPermissions), [],
                       "the panel shows a permission the record does not list")
        let built = panel(permissions: shown)
        let appCard = built.cardPermissions.first { $0.card == .app("SampleHelper") }?.permissions ?? []
        XCTAssertTrue(appCard.contains(unlisted))
    }

    /// 13.2 (a): Automation of any target reads as shared, on the iTerm2
    /// measurement, and the record's evidence and the document say why.
    func test_13_2_a_automationOfAnyTargetIsShared() throws {
        for target in ["com.googlecode.iterm2", "com.apple.Terminal", "com.example.unmeasured"] {
            let permission: Permission = .automation(targetBundleID: target)
            XCTAssertEqual(Record.scope(of: permission), .shared, target)
            XCTAssertTrue(Record.isShared(permission), target)
            XCTAssertEqual(Record.entry(for: permission)?.name, "Automation (iTerm2)", target)
        }
        XCTAssertEqual(Record.scope(of: .accessibility), .perApp)
        XCTAssertEqual(Record.scope(of: .notifications), .perApp)
        let reason = "files an Apple Events grant by the asking app, not the target"
        let automation = try XCTUnwrap(Record.entry(for: .automation(targetBundleID: "com.apple.Terminal")))
        XCTAssertTrue(automation.evidence.contains(reason), automation.evidence)
        XCTAssertTrue(automation.evidence.contains("any target"), automation.evidence)
        let text = try prose()
        XCTAssertTrue(text.contains(reason), "the document does not say why Automation of any target is shared")
        XCTAssertTrue(text.contains("Automation of any target is shared"), "the document does not say so")
    }

    /// 13.2 (c): `unlisted(in:)` reports no Automation permission, for none,
    /// one and several targets, and still reports an unlisted other kind.
    func test_13_2_c_unlistedReportsNoAutomation() {
        let terminal: Permission = .automation(targetBundleID: "com.apple.Terminal")
        let other: Permission = .automation(targetBundleID: "com.example.unmeasured")
        XCTAssertEqual(Record.unlisted(in: [.accessibility, .notifications]), [])
        XCTAssertEqual(Record.unlisted(in: [terminal]), [])
        XCTAssertEqual(Record.unlisted(in: Record.permissions + [terminal, other]), [])
        XCTAssertEqual(Record.unlisted(in: [terminal, .screenCapture]), [.screenCapture])
    }

    /// 13.2 (a): a panel built with the record's predicate puts every
    /// Automation in the Shared card and nothing in both cards.
    func test_13_2_a_panelFilesEveryAutomationShared() {
        let terminal: Permission = .automation(targetBundleID: "com.apple.Terminal")
        let shown = Record.permissions + [terminal]
        let built = Panel(permissions: shown, cards: .init(appCardTitle: "SampleHelper", isShared: Record.isShared))
        let sharedCard = built.cardPermissions.first { $0.card == .shared }?.permissions ?? []
        let appCard = built.cardPermissions.first { $0.card == .app("SampleHelper") }?.permissions ?? []
        XCTAssertEqual(Set(sharedCard), [terminal, .automation(targetBundleID: "com.googlecode.iterm2")])
        XCTAssertEqual(Set(appCard), [.accessibility, .notifications])
    }
}
