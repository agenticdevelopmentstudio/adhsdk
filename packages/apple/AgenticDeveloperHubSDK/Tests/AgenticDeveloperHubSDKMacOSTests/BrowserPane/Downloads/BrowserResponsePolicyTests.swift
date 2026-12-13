import XCTest
@testable import AgenticDeveloperHubSDKMacOS

/// The response policy (contract adbrowser-downloads, criteria 1.5 and 1.6):
/// an attachment in the main frame is saved even when WebKit could show it;
/// a frame's undisplayable or attachment response is saved only when the
/// user asked for it.
@MainActor
final class BrowserResponsePolicyTests: XCTestCase {

    private func decide(
        main: Bool, canShow: Bool, disposition: String? = nil, user: Bool = false
    ) -> BrowserResponsePolicy {
        BrowserResponsePolicy.decide(
            isMainFrame: main, canShowMIMEType: canShow, contentDisposition: disposition, userRequested: user)
    }

    // MARK: - 1.5 attachments in the main frame

    /// A PDF, a text file and an image are all types WebKit can show.
    func testAnAttachmentOfADisplayableTypeIsDownloaded() {
        for disposition in ["attachment", "attachment; filename=\"report.pdf\"", "attachment; filename=notes.txt",
                            "attachment;filename*=UTF-8''photo%20one.png"] {
            XCTAssertEqual(decide(main: true, canShow: true, disposition: disposition), .download, disposition)
        }
    }

    func testTheSameTypesInlineAreShown() {
        XCTAssertEqual(decide(main: true, canShow: true, disposition: "inline"), .show)
        XCTAssertEqual(decide(main: true, canShow: true, disposition: "inline; filename=report.pdf"), .show)
    }

    func testNoDispositionOnADisplayableTypeIsShown() {
        XCTAssertEqual(decide(main: true, canShow: true, disposition: nil), .show)
        XCTAssertEqual(decide(main: true, canShow: true, disposition: ""), .show)
    }

    func testTheDispositionIsMatchedWithoutRegardToCaseOrSpaces() {
        for disposition in ["ATTACHMENT", "Attachment; filename=a.pdf", "  attachment ;filename=a.pdf"] {
            XCTAssertTrue(BrowserResponsePolicy.isAttachment(disposition), disposition)
        }
        for disposition in ["inline", "attachments", "form-data; name=attachment", "filename=attachment"] {
            XCTAssertFalse(BrowserResponsePolicy.isAttachment(disposition), disposition)
        }
        XCTAssertFalse(BrowserResponsePolicy.isAttachment(nil))
    }

    func testAnUndisplayableMainFrameResponseIsStillDownloaded() {
        XCTAssertEqual(decide(main: true, canShow: false), .download)
        XCTAssertEqual(decide(main: true, canShow: false, disposition: "inline"), .download)
    }

    // MARK: - 1.6 frames

    func testAFramesUndisplayableResponseStartsNoDownload() {
        XCTAssertEqual(decide(main: false, canShow: false), .ignore)
    }

    func testAFramesAttachmentStartsNoDownloadUnlessAskedFor() {
        XCTAssertEqual(decide(main: false, canShow: true, disposition: "attachment"), .ignore)
        XCTAssertEqual(decide(main: false, canShow: true, disposition: "attachment", user: true), .download)
    }

    func testAFramesDisplayableResponseIsShownAsBefore() {
        XCTAssertEqual(decide(main: false, canShow: true), .show)
        XCTAssertEqual(decide(main: false, canShow: true, user: true), .show)
    }

    func testALinkTheUserActivatedInAFrameStillDownloads() {
        XCTAssertEqual(decide(main: false, canShow: false, user: true), .download)
    }

    /// `<a download>` never reaches the response policy: WebKit marks its
    /// action `shouldPerformDownload`, which the action policy answers with a
    /// download before any response (see `WebKitBrowserEngine`). What the
    /// response policy does see for a clicked link is remembered by address.
    func testTheUserFrameRequestsAnswerOnceByAddress() {
        let requests = BrowserUserFrameRequests()
        let file = URL(string: "https://example.com/file.zip")!
        XCTAssertFalse(requests.take(file), "nothing asked for yet")
        requests.note(file)
        XCTAssertFalse(requests.take(URL(string: "https://example.com/other.zip")!))
        XCTAssertTrue(requests.take(file))
        XCTAssertFalse(requests.take(file), "one click answers one response")
        XCTAssertFalse(requests.take(nil))
    }

    func testTheUserFrameRequestsForgetTheOldestPastTheirLimit() {
        let requests = BrowserUserFrameRequests()
        let first = URL(string: "https://example.com/0")!
        requests.note(first)
        for index in 1...16 { requests.note(URL(string: "https://example.com/\(index)")!) }
        XCTAssertFalse(requests.take(first))
        XCTAssertTrue(requests.take(URL(string: "https://example.com/16")!))
    }
}
