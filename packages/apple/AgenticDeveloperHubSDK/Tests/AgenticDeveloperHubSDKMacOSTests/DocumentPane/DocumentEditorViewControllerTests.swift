import AppKit
import XCTest
import AgenticDeveloperHubSDKCore
@testable import AgenticDeveloperHubSDKLanguage
@testable import AgenticDeveloperHubSDKMacOS

@MainActor
final class DocumentEditorViewControllerTests: XCTestCase {

    private func makeController(store: PaneStateStore = EphemeralPaneStateStore(),
                                accessibilityScope: String? = nil)
        -> DocumentEditorViewController {
        // Opening a `.md` file starts a load task that runs `LanguageDetection`
        // on a later main-queue turn — inside whichever test spins the run loop
        // next — and its first `CodeLanguage` traps without the override.
        ensureEditorLanguageResourcesLocated()
        return DocumentEditorViewController(
            store: store,
            documentStore: TextDocumentStore(),
            saveScheduler: TextDocumentSaveScheduler(write: { _ in }),
            languageServices: nil,
            rootURL: URL(fileURLWithPath: "/tmp"),
            accessibilityScope: accessibilityScope
        )
    }

    func testAnEmptyEditorIsTitledUntitled() {
        XCTAssertEqual(makeController().paneTitle, "Untitled")
    }

    func testTheTitleIsTheFileName() {
        let controller = makeController()
        controller.fileURL = URL(fileURLWithPath: "/tmp/example/Readme.md")
        XCTAssertEqual(controller.paneTitle, "Readme.md")
    }

    // MARK: - Back and forward

    func testAFreshEditorCanGoNowhere() {
        let controller = makeController()
        XCTAssertFalse(controller.canGoBack)
        XCTAssertFalse(controller.canGoForward)
        XCTAssertFalse(controller.backForward.canGoBack)
        XCTAssertFalse(controller.backForward.canGoForward)
    }

    /// Two opens make a trail of two; back and forward walk it without adding
    /// to it, and the control's segments follow every step.
    func testBackAndForwardAfterTwoOpens() {
        let store = EphemeralPaneStateStore()
        let controller = makeController(store: store)
        controller.fileURL = URL(fileURLWithPath: "/tmp/example/A.swift")
        controller.fileURL = URL(fileURLWithPath: "/tmp/example/B.swift")
        XCTAssertTrue(controller.backForward.canGoBack)
        XCTAssertFalse(controller.backForward.canGoForward)

        controller.goBack()
        XCTAssertEqual(controller.fileURL?.lastPathComponent, "A.swift")
        XCTAssertEqual(
            store.paneStateValue(forKey: DocumentEditorViewController.fileURLKey),
            "/tmp/example/A.swift", "a step is what the editor shows, so it is what it remembers")
        XCTAssertFalse(controller.backForward.canGoBack)
        XCTAssertTrue(controller.backForward.canGoForward)

        controller.goForward()
        XCTAssertEqual(controller.fileURL?.lastPathComponent, "B.swift")
        XCTAssertTrue(controller.backForward.canGoBack)
        XCTAssertFalse(controller.backForward.canGoForward, "stepping forward pushed nothing")
    }

    /// Opening a file after going back drops the files ahead, as a browser does.
    func testOpeningAfterGoingBackDropsTheForwardTrail() {
        let controller = makeController()
        controller.fileURL = URL(fileURLWithPath: "/tmp/example/A.swift")
        controller.fileURL = URL(fileURLWithPath: "/tmp/example/B.swift")
        controller.goBack()

        controller.fileURL = URL(fileURLWithPath: "/tmp/example/C.swift")

        XCTAssertFalse(controller.canGoForward)
        controller.goBack()
        XCTAssertEqual(controller.fileURL?.lastPathComponent, "A.swift")
    }

    /// The control comes first in the row where a pane's title bar would be,
    /// then the breadcrumb.
    func testTheControlLeadsTheBreadcrumbRow() throws {
        let controller = makeController()
        controller.loadViewIfNeeded()
        let row = try XCTUnwrap(controller.backForward.superview as? NSStackView)
        XCTAssertEqual(row.orientation, .horizontal)
        XCTAssertTrue(row.arrangedSubviews.first === controller.backForward)
        XCTAssertTrue(row.arrangedSubviews.dropFirst().first is BreadcrumbView)
    }

    func testSettingAFilePersistsIt() {
        let store = EphemeralPaneStateStore()
        let controller = makeController(store: store)

        controller.fileURL = URL(fileURLWithPath: "/tmp/example/Readme.md")

        XCTAssertEqual(
            store.paneStateValue(forKey: DocumentEditorViewController.fileURLKey),
            "/tmp/example/Readme.md"
        )
    }

    func testClearingTheDocumentDeletesTheStoredPathAndKeepsThePane() {
        let store = EphemeralPaneStateStore()
        let controller = makeController(store: store)
        controller.fileURL = URL(fileURLWithPath: "/tmp/example/Readme.md")

        controller.clearDocument()

        XCTAssertNil(controller.fileURL)
        XCTAssertNil(store.paneStateValue(forKey: DocumentEditorViewController.fileURLKey))
        XCTAssertEqual(controller.paneTitle, "Untitled")
    }

    func testAStoredPathIsRestoredOnConstruction() {
        // Unlike every other test here, restoring on construction checks the
        // file is still there (see `testAStoredPathThatNoLongerExistsRestoresAnEmptyEditor`
        // below), so this is the one test in the file that needs a real file on disk.
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("DocumentEditorViewControllerTests-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let fileURL = directory.appendingPathComponent("Readme.md")
        try? "hello".write(to: fileURL, atomically: true, encoding: .utf8)

        let store = EphemeralPaneStateStore()
        store.setPaneStateValue(fileURL.path, forKey: DocumentEditorViewController.fileURLKey)

        let controller = makeController(store: store)

        XCTAssertEqual(controller.fileURL?.path, fileURL.path)
    }

    func testAStoredPathThatNoLongerExistsRestoresAnEmptyEditor() {
        let store = EphemeralPaneStateStore()
        store.setPaneStateValue("/tmp/definitely/not/here-\(UUID().uuidString).swift",
                                forKey: DocumentEditorViewController.fileURLKey)

        let controller = makeController(store: store)

        XCTAssertNil(controller.fileURL, "a missing file restores as an empty editor, not a missing pane")
        XCTAssertEqual(controller.paneTitle, "Untitled")
    }

    func testTheGearOffersThreeTogglesAndAReset() {
        let rows = makeController().makePaneOptionRows()
        XCTAssertEqual(rows.filter { $0 is WindowOptionsToggle }.count, 3)
        XCTAssertEqual(rows.filter { ($0 as? NSButton)?.title == "Reset to Defaults" }.count, 1)
    }

    /// Two editors side by side, each with its own gear: flipping one pane's
    /// "Show line numbers" leaves the other following the app-wide setting.
    /// The gear is a *pane* control — that is the whole reason an editor holds
    /// an `EditorOptionsOverride` of its own rather than writing the global.
    ///
    /// Driven through the row the gear actually shows, by clicking its
    /// checkbox, because the claim is about the control and not about the model
    /// underneath it. `performClick` flips the state and sends the action, which
    /// is exactly what a mouse does.
    func testOnePanesGearDoesNotTouchAnotherPanes() throws {
        let first = makeController()
        let second = makeController()
        let global = UserSettings.editorShowLineNumbers.value

        try click(lineNumbersRowOf: first)

        XCTAssertEqual(first.options.showLineNumbers, !global, "the pane that was asked changed")
        XCTAssertTrue(first.options.isOverridden)
        XCTAssertEqual(second.options.showLineNumbers, global, "and only that pane")
        XCTAssertFalse(second.options.isOverridden)
    }

    /// Reset is the same control with the same reach: it hands *this* pane back
    /// to the app-wide setting and says nothing about any other pane — nor
    /// about the global itself, which a pane must never write.
    func testOnePanesResetDoesNotTouchAnotherPanesOrTheGlobal() throws {
        let first = makeController()
        let second = makeController()
        let global = UserSettings.editorShowLineNumbers.value
        try click(lineNumbersRowOf: first)
        try click(lineNumbersRowOf: second)
        XCTAssertTrue(second.options.isOverridden)

        let reset = try XCTUnwrap(first.makePaneOptionRows().compactMap { $0 as? NSButton }.first)
        reset.performClick(nil)

        XCTAssertFalse(first.options.isOverridden, "the pane that was asked follows the app again")
        XCTAssertTrue(second.options.isOverridden, "and only that pane")
        XCTAssertEqual(second.options.showLineNumbers, !global)
        XCTAssertEqual(UserSettings.editorShowLineNumbers.value, global,
                       "a pane control never writes the app-wide setting")
    }

    /// The first toggle the gear shows is "Show line numbers"; clicking its
    /// checkbox is what a mouse in that dialog does.
    private func click(lineNumbersRowOf controller: DocumentEditorViewController) throws {
        let row = try XCTUnwrap(
            controller.makePaneOptionRows().compactMap { $0 as? WindowOptionsToggle }.first)
        let checkbox = try XCTUnwrap(row.subviews.compactMap { $0 as? NSButton }.first)
        checkbox.performClick(nil)
    }

    func testTheResetButtonIsDisabledUntilSomethingIsOverridden() throws {
        let controller = makeController()
        let disabled = try XCTUnwrap(
            controller.makePaneOptionRows().compactMap { $0 as? NSButton }.first)
        XCTAssertFalse(disabled.isEnabled)

        controller.options.setShowOverview(false)

        let enabled = try XCTUnwrap(
            controller.makePaneOptionRows().compactMap { $0 as? NSButton }.first)
        XCTAssertTrue(enabled.isEnabled)
    }

    // MARK: - Accessibility scope (applescript-read-write 1.9)

    /// Two editors side by side carry different names, each from its own
    /// scope (the host passes the editor's persisted layout node id).
    func testAScopedEditorCarriesItsScopeInEveryIdentifier() {
        XCTAssertEqual(DocumentEditorViewController.accessibilityID("back-forward", scope: "N"),
                       "document.N.back-forward")
        XCTAssertEqual(DocumentEditorViewController.accessibilityID("markdown-layout", scope: "N"),
                       "document.N.markdown-layout")
        XCTAssertEqual(DocumentEditorViewController.markdownTabKeyPrefix(scope: "N"), "document.N")
        XCTAssertEqual(DocumentEditorViewController.breadcrumbScope(scope: "N"), "editor.N")
        let first = makeController(accessibilityScope: "A")
        let second = makeController(accessibilityScope: "B")
        XCTAssertEqual(first.backForward.accessibilityIdentifier(), "document.A.back-forward")
        XCTAssertNotEqual(first.backForward.accessibilityIdentifier(), second.backForward.accessibilityIdentifier())
    }

    /// Without a scope the names are the unscoped ones, as before.
    func testAnUnscopedEditorKeepsTheSurfaceNames() {
        XCTAssertEqual(DocumentEditorViewController.accessibilityID("back-forward", scope: nil),
                       "document.back-forward")
        XCTAssertNil(DocumentEditorViewController.markdownTabKeyPrefix(scope: nil))
        XCTAssertEqual(DocumentEditorViewController.breadcrumbScope(scope: nil), "editor")
        XCTAssertEqual(makeController().backForward.accessibilityIdentifier(), "document.back-forward")
    }

    /// The source editor's text view and a Markdown file's two text areas are
    /// named by the same scope as the rest of the editor, so two editors in one
    /// window never share a text id (applescript-read-write 1.9).
    func testTheTextIdentifiersCarryTheScope() {
        XCTAssertEqual(DocumentEditorViewController.accessibilityID("text", scope: "N"), "document.N.text")
        XCTAssertEqual(DocumentEditorViewController.accessibilityID("text", scope: nil), "document.text")
        let prefix = DocumentEditorViewController.markdownTabKeyPrefix(scope: "N")
        let pane = MarkdownPaneViewController(accessibilityID: "document.N.markdown-layout", tabKeyPrefix: prefix)
        XCTAssertEqual(pane.sourceTextIdentifier, "document.N.markdown.text")
        XCTAssertEqual(pane.previewTextIdentifier, "document.N.preview.text")
    }

    /// The Notations pane's fixed surface keeps its fixed text names, and a
    /// subject changes the label, never the identifier.
    func testAMarkdownPaneNamesItsTextAreas() {
        let pane = MarkdownPaneViewController(accessibilityID: "notations-pane.layout")
        XCTAssertEqual(pane.sourceTextIdentifier, "notations-pane.markdown.text")
        XCTAssertEqual(pane.previewTextIdentifier, "notations-pane.preview.text")
        pane.accessibilitySubject = "alpha.md"
        XCTAssertEqual(pane.sourceTextIdentifier, "notations-pane.markdown.text")
    }
}
