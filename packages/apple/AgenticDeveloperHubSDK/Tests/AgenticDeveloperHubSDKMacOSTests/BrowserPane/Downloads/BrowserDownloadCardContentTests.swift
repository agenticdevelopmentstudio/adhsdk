import XCTest
import AgenticDeveloperHubSDKDatabase
@testable import AgenticDeveloperHubSDKMacOS

/// What a Downloads card shows (contract adbrowser-downloads 2.4, 2.5, 2.6):
/// the buttons each state gets, a link or a struck-through name, the `From`
/// line and the status words.
final class BrowserDownloadCardContentTests: XCTestCase {

    private let source = URL(string: "https://files.example.com/pub/report.pdf")

    private func entry(
        _ state: BrowserDownloadState, path: String? = "/tmp/report.pdf", source: URL?? = nil,
        received: Int64 = 0, expected: Int64? = nil
    ) -> BrowserDownloadEntry {
        BrowserDownloadEntry(
            fileName: "report.pdf", destinationPath: path, sourceURL: source ?? self.source,
            state: state, receivedBytes: received, expectedBytes: expected)
    }

    // 2.4.1, 2.4.2, 2.4.4, 2.4.6
    func testAFinishedDownloadWhoseFileIsThereIsALinkWithItsOriginAndThreeButtons() {
        let card = BrowserDownloadCardContent(entry: entry(.finished), fileExists: { _ in true })
        XCTAssertTrue(card.nameIsLink)
        XCTAssertFalse(card.nameIsStruckThrough)
        XCTAssertEqual(card.icon, .file(path: "/tmp/report.pdf", fileName: "report.pdf"))
        XCTAssertEqual(card.fromLine, "From files.example.com")
        XCTAssertEqual(card.buttons, [.copyLink, .showInFolder, .remove])
        XCTAssertNil(card.status)
        XCTAssertTrue(card.progress == nil)
        XCTAssertEqual(card.fileURL?.path, "/tmp/report.pdf")
    }

    // 2.4.5
    func testNoKnownSourceMeansNoFromLine() {
        let card = BrowserDownloadCardContent(entry: entry(.finished, source: .some(nil)), fileExists: { _ in true })
        XCTAssertNil(card.fromLine)
        XCTAssertNil(card.sourceURL)
    }

    func testTheOriginKeepsAPortThatIsNotTheDefault() {
        XCTAssertEqual(BrowserDownloadCardContent.origin(of: URL(string: "http://127.0.0.1:8080/a.zip")),
                       "127.0.0.1:8080")
        XCTAssertNil(BrowserDownloadCardContent.origin(of: URL(string: "data:text/plain,hi")))
    }

    // 2.4.12
    func testAFinishedDownloadWhoseFileIsGoneIsStruckThroughNotALink() {
        let card = BrowserDownloadCardContent(entry: entry(.finished), fileExists: { _ in false })
        XCTAssertFalse(card.nameIsLink)
        XCTAssertTrue(card.nameIsStruckThrough)
        XCTAssertEqual(card.icon, .file(path: nil, fileName: "report.pdf"))
    }

    // 2.5.1–2.5.6
    func testACanceledDownloadIsAWarningStruckThroughWithMoreInPlaceOfShowInFolder() {
        let card = BrowserDownloadCardContent(entry: entry(.canceled, path: nil), fileExists: { _ in true })
        XCTAssertEqual(card.icon, .warning)
        XCTAssertTrue(card.nameIsStruckThrough)
        XCTAssertFalse(card.nameIsLink)
        XCTAssertEqual(card.status, "Canceled")
        XCTAssertEqual(card.buttons, [.copyLink, .more, .remove])
        XCTAssertFalse(card.buttons.contains(.showInFolder))
    }

    func testAFailedDownloadSaysFailed() {
        let card = BrowserDownloadCardContent(entry: entry(.failed), fileExists: { _ in true })
        XCTAssertEqual(card.icon, .warning)
        XCTAssertTrue(card.nameIsStruckThrough)
        XCTAssertEqual(card.status, "Failed")
        XCTAssertEqual(card.buttons, [.copyLink, .more, .remove])
    }

    // 2.6.2, 2.6.9
    func testARunningDownloadShowsItsProgress() {
        let known = BrowserDownloadCardContent(entry: entry(.running, received: 500, expected: 2000))
        XCTAssertEqual(known.progress, .some(0.25))
        XCTAssertEqual(known.status, BrowserDownloadCardContent.progressText(received: 500, expected: 2000))
        XCTAssertTrue(known.status?.contains(" of ") == true)
        XCTAssertEqual(known.buttons, [.copyLink, .cancel])

        let unknown = BrowserDownloadCardContent(entry: entry(.running, received: 500, expected: nil))
        XCTAssertEqual(unknown.progress, .some(nil), "indeterminate")
        XCTAssertFalse(unknown.status?.contains(" of ") == true)
    }

    // 2.7: every card control's id and label.
    func testEachButtonHasItsIdentifierAndALabel() {
        XCTAssertEqual(BrowserDownloadCardContent.Button.copyLink.accessibilityID, "browser-downloads.copy-link")
        XCTAssertEqual(BrowserDownloadCardContent.Button.showInFolder.accessibilityID,
                       "browser-downloads.show-in-folder")
        XCTAssertEqual(BrowserDownloadCardContent.Button.more.accessibilityID, "browser-downloads.more")
        XCTAssertEqual(BrowserDownloadCardContent.Button.remove.accessibilityID, "browser-downloads.remove")
        for button in BrowserDownloadCardContent.Button.allCases {
            XCTAssertFalse(button.label.isEmpty, "\(button) has no label")
        }
    }
}
