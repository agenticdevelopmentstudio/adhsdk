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

    // MARK: - 1.6 (c) a clicked link in a frame, through the action policy

    /// `<a download>` never reaches the response policy: WebKit marks its
    /// action `shouldPerformDownload`, which the action policy
    /// (`BrowserActionPolicy`, read by `WebKitBrowserEngine`'s action
    /// decision) answers with a download before any response.
    func testAClickedDownloadLinkInAFrameDownloadsThroughTheActionPolicy() {
        let action = BrowserActionPolicy.decide(
            isMainFrame: false, isLinkActivated: true, shouldPerformDownload: true)
        XCTAssertEqual(action.load, .download)
        XCTAssertFalse(action.isUserFrameRequest, "already a download; no response to wait for")
    }

    func testADownloadActionDownloadsInTheMainFrameAndANewWindowToo() {
        XCTAssertEqual(BrowserActionPolicy.decide(
            isMainFrame: true, isLinkActivated: true, shouldPerformDownload: true).load, .download)
        XCTAssertEqual(BrowserActionPolicy.decide(
            isMainFrame: nil, isLinkActivated: true, shouldPerformDownload: true).load, .download)
        XCTAssertEqual(BrowserActionPolicy.decide(
            isMainFrame: false, isLinkActivated: false, shouldPerformDownload: true).load, .download)
    }

    /// A plain link clicked in a frame: the action loads it and remembers it
    /// as asked for, and its undisplayable response is then saved.
    func testAPlainLinkClickedInAFrameDownloadsItsUndisplayableResponse() {
        let action = BrowserActionPolicy.decide(
            isMainFrame: false, isLinkActivated: true, shouldPerformDownload: false)
        XCTAssertEqual(action, BrowserActionPolicy(load: .allow, isUserFrameRequest: true))
        let requests = BrowserUserFrameRequests()
        let file = URL(string: "https://example.com/archive.zip")!
        if action.isUserFrameRequest { requests.note(file) }
        XCTAssertEqual(decide(main: false, canShow: false, user: requests.take(file)), .download)
    }

    /// 1.6 (a) through the action policy: an iframe the page pointed at a
    /// file is no click, so nothing is remembered and nothing is saved.
    func testAFrameLoadNobodyClickedIsNotRememberedAndSavesNothing() {
        let action = BrowserActionPolicy.decide(
            isMainFrame: false, isLinkActivated: false, shouldPerformDownload: false)
        XCTAssertEqual(action, BrowserActionPolicy(load: .allow, isUserFrameRequest: false))
        let requests = BrowserUserFrameRequests()
        let file = URL(string: "https://example.com/archive.zip")!
        if action.isUserFrameRequest { requests.note(file) }
        XCTAssertEqual(decide(main: false, canShow: false, user: requests.take(file)), .ignore)
    }

    func testAMainFrameLinkIsNotRememberedAsAFrameRequest() {
        let loads = BrowserActionPolicy(load: .allow, isUserFrameRequest: false)
        XCTAssertEqual(BrowserActionPolicy.decide(
            isMainFrame: true, isLinkActivated: true, shouldPerformDownload: false), loads)
        XCTAssertEqual(BrowserActionPolicy.decide(
            isMainFrame: nil, isLinkActivated: true, shouldPerformDownload: false), loads)
    }

    /// What the response policy does see for a clicked link is remembered by
    /// address.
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

    // MARK: - f7 the click is joined across fragments and redirects

    private func frame(_ document: String, host: String = "example.com") -> BrowserFrameKey {
        BrowserFrameKey(
            documentURL: URL(string: document), originScheme: "https", originHost: host, originPort: 0)
    }

    /// A `#fragment` never reaches the server, so the response's address
    /// has none; the click is still found, either way round.
    func testAFragmentClickIsMatched() {
        let requests = BrowserUserFrameRequests()
        let inFrame = frame("https://example.com/frame.html")
        requests.note(URL(string: "https://example.com/file.zip#part")!, frame: inFrame)
        XCTAssertTrue(requests.take(URL(string: "https://example.com/file.zip")!))
        XCTAssertFalse(requests.take(URL(string: "https://example.com/file.zip")!), "one click answers one response")

        requests.note(URL(string: "https://example.com/other.zip")!, frame: inFrame)
        XCTAssertTrue(requests.take(URL(string: "https://example.com/other.zip#top")!))
    }

    /// A link to a download page redirected to a CDN: the hop WebKit asks
    /// about in the same frame, not as a click, joins the click's chain, the
    /// final address's response is the user's, and it takes the whole chain.
    func testARedirectHopInTheSameFrameIsMatchedAndConsumesTheChain() {
        let requests = BrowserUserFrameRequests()
        let clicked = URL(string: "https://example.com/download?id=7")!
        let cdn = URL(string: "https://cdn.example.net/files/archive.zip")!
        requests.note(clicked, frame: frame("https://example.com/frame.html#list"))
        let hopAction = BrowserActionPolicy.decide(
            isMainFrame: false, isLinkActivated: false, shouldPerformDownload: false)
        XCTAssertFalse(hopAction.isUserFrameRequest)
        // The frame still shows the page the link was in (its fragment aside).
        XCTAssertTrue(requests.noteFrameAction(cdn, frame: frame("https://example.com/frame.html")))
        XCTAssertEqual(decide(main: false, canShow: false, user: requests.take(cdn)), .download)
        XCTAssertFalse(requests.take(clicked), "taking one address of a chain takes all of it")
        XCTAssertFalse(requests.take(cdn))
        XCTAssertFalse(requests.noteFrameAction(cdn, frame: frame("https://example.com/frame.html")),
                       "no click waits any more, so nothing is adopted")
    }

    /// A frame load in another frame (another document or another origin)
    /// is no hop of the click, so a page that points a second iframe at a
    /// file while a click waits still saves nothing.
    func testAFrameActionInADifferentFrameIsNotAdoptedAndItsDownloadIsIgnored() {
        let requests = BrowserUserFrameRequests()
        requests.note(URL(string: "https://example.com/page.html")!, frame: frame("https://example.com/frame.html"))
        let file = URL(string: "https://ads.example.org/payload.zip")!
        XCTAssertFalse(requests.noteFrameAction(file, frame: frame("https://example.com/other-frame.html")))
        XCTAssertFalse(requests.noteFrameAction(
            file, frame: frame("https://example.com/frame.html", host: "ads.example.org")))
        XCTAssertEqual(decide(main: false, canShow: false, user: requests.take(file)), .ignore)
        XCTAssertTrue(requests.take(URL(string: "https://example.com/page.html")!), "the click itself still waits")
    }

    /// A click noted with no frame (the old `note(_:)`) adopts no hops.
    func testAClickWithNoFrameAdoptsNoHops() {
        let requests = BrowserUserFrameRequests()
        requests.note(URL(string: "https://example.com/a")!)
        XCTAssertFalse(requests.noteFrameAction(
            URL(string: "https://example.com/b")!, frame: frame("https://example.com/frame.html")))
    }
}
