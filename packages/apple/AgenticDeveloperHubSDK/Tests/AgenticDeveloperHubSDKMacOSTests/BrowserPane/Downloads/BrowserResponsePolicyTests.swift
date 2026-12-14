import WebKit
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
            isMainFrame: false, isUserActivation: true, shouldPerformDownload: true,
            hadRecentUserInput: true, continuesUserChain: false)
        XCTAssertEqual(action.load, .download)
        XCTAssertFalse(action.isUserFrameRequest, "already a download; no response to wait for")
    }

    func testADownloadActionDownloadsInTheMainFrameAndANewWindowToo() {
        XCTAssertEqual(BrowserActionPolicy.decide(
            isMainFrame: true, isUserActivation: true, shouldPerformDownload: true,
            hadRecentUserInput: false, continuesUserChain: false).load, .download)
        XCTAssertEqual(BrowserActionPolicy.decide(
            isMainFrame: nil, isUserActivation: true, shouldPerformDownload: true,
            hadRecentUserInput: false, continuesUserChain: false).load, .download)
        XCTAssertEqual(BrowserActionPolicy.decide(
            isMainFrame: false, isUserActivation: false, shouldPerformDownload: true,
            hadRecentUserInput: true, continuesUserChain: false).load, .download)
    }

    /// A plain link clicked in a frame: the action loads it and remembers it
    /// as asked for, and its undisplayable response is then saved.
    func testAPlainLinkClickedInAFrameDownloadsItsUndisplayableResponse() {
        let action = BrowserActionPolicy.decide(
            isMainFrame: false, isUserActivation: true, shouldPerformDownload: false,
            hadRecentUserInput: true, continuesUserChain: false)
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
            isMainFrame: false, isUserActivation: false, shouldPerformDownload: false,
            hadRecentUserInput: true, continuesUserChain: false)
        XCTAssertEqual(action, BrowserActionPolicy(load: .allow, isUserFrameRequest: false))
        let requests = BrowserUserFrameRequests()
        let file = URL(string: "https://example.com/archive.zip")!
        if action.isUserFrameRequest { requests.note(file) }
        XCTAssertEqual(decide(main: false, canShow: false, user: requests.take(file)), .ignore)
    }

    func testAMainFrameLinkIsNotRememberedAsAFrameRequest() {
        let loads = BrowserActionPolicy(load: .allow, isUserFrameRequest: false)
        XCTAssertEqual(BrowserActionPolicy.decide(
            isMainFrame: true, isUserActivation: true, shouldPerformDownload: false,
            hadRecentUserInput: false, continuesUserChain: false), loads)
        XCTAssertEqual(BrowserActionPolicy.decide(
            isMainFrame: nil, isUserActivation: true, shouldPerformDownload: false,
            hadRecentUserInput: false, continuesUserChain: false), loads)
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

    /// A link to a download page redirected to a CDN: WebKit asks about the
    /// hop with the click's own action (`.linkActivated`, same frame), so it
    /// joins the click's chain, the final address's response is the user's,
    /// and it takes the whole chain.
    func testARedirectHopInTheSameFrameIsMatchedAndConsumesTheChain() {
        let requests = BrowserUserFrameRequests()
        let clicked = URL(string: "https://example.com/download?id=7")!
        let cdn = URL(string: "https://cdn.example.net/files/archive.zip")!
        requests.note(clicked, frame: frame("https://example.com/frame.html#list"))
        let hopAction = BrowserActionPolicy.decide(
            isMainFrame: false, isUserActivation: true, shouldPerformDownload: false,
            hadRecentUserInput: false,
            continuesUserChain: requests.hasChain(in: frame("https://example.com/frame.html")))
        XCTAssertTrue(hopAction.isUserFrameRequest,
                      "a redirect hop carries the click's navigation type and continues its chain, input or not")
        // The frame still shows the page the link was in (its fragment aside).
        XCTAssertTrue(requests.note(cdn, frame: frame("https://example.com/frame.html")))
        XCTAssertEqual(decide(main: false, canShow: false, user: requests.take(cdn)), .download)
        XCTAssertFalse(requests.take(clicked), "taking one address of a chain takes all of it")
        XCTAssertFalse(requests.take(cdn))
    }

    /// A user-clicked `#fragment` link to a file in another document,
    /// redirected: still a download.
    func testAFragmentLinkRedirectedIsStillTheUsers() {
        let requests = BrowserUserFrameRequests()
        let inFrame = frame("https://example.com/frame.html")
        XCTAssertTrue(requests.note(URL(string: "https://example.com/get?f=1#notes")!, frame: inFrame))
        XCTAssertTrue(requests.note(URL(string: "https://cdn.example.net/f1.zip")!, frame: inFrame))
        XCTAssertEqual(decide(main: false, canShow: false,
                              user: requests.take(URL(string: "https://cdn.example.net/f1.zip")!)), .download)
    }

    /// A frame action in another frame (another document or another
    /// origin) touches nothing, so a page that points a second iframe at a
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

    /// A click noted with no frame (the old `note(_:)`) joins nothing: a
    /// later click elsewhere is its own chain.
    func testAClickWithNoFrameAdoptsNoHops() {
        let requests = BrowserUserFrameRequests()
        requests.note(URL(string: "https://example.com/a")!)
        XCTAssertFalse(requests.noteFrameAction(
            URL(string: "https://example.com/b")!, frame: frame("https://example.com/frame.html")))
        XCTAssertFalse(requests.take(URL(string: "https://example.com/b")!))
        XCTAssertTrue(requests.take(URL(string: "https://example.com/a")!))
    }

    // MARK: - f10 nothing the user did not click is adopted

    /// Reviewer scenario 1: a click waits (its response never came), and a
    /// later load the page starts in the same frame is not a hop of it: it
    /// is never adopted. Its address is not the click's, so it drops
    /// nothing; the click still answers only its own address.
    func testALaterNonClickLoadInTheSameFrameIsNeverAdopted() {
        let requests = BrowserUserFrameRequests()
        let inFrame = frame("https://example.com/frame.html")
        requests.note(URL(string: "https://example.com/page.html")!, frame: inFrame)
        let file = URL(string: "https://ads.example.org/payload.zip")!
        XCTAssertFalse(requests.noteFrameAction(file, frame: inFrame), "an unrelated address drops nothing")
        XCTAssertEqual(decide(main: false, canShow: false, user: requests.take(file)), .ignore)
        XCTAssertTrue(requests.take(URL(string: "https://example.com/page.html")!),
                      "the click answers its own address alone")
    }

    /// Reviewer scenario 2: a click whose response never comes does not wait
    /// for ever; past the window it answers nothing.
    func testAPendingClickExpiresAfterTheWindow() {
        var clock: TimeInterval = 1_000
        let requests = BrowserUserFrameRequests(window: 30, now: { clock })
        let inFrame = frame("https://example.com/frame.html")
        let file = URL(string: "https://example.com/file.zip")!
        requests.note(file, frame: inFrame)
        clock += 31
        XCTAssertFalse(requests.take(file), "an expired click answers nothing")
        // An expired chain is not joined either: a new click starts afresh.
        requests.note(URL(string: "https://example.com/a.zip")!, frame: inFrame)
        clock += 31
        requests.note(URL(string: "https://example.com/b.zip")!, frame: inFrame)
        XCTAssertFalse(requests.take(URL(string: "https://example.com/a.zip")!))
        XCTAssertTrue(requests.take(URL(string: "https://example.com/b.zip")!))
    }

    /// Each hop restarts the window, so a slow redirect chain still lands.
    func testEachHopRestartsTheWindow() {
        var clock: TimeInterval = 1_000
        let requests = BrowserUserFrameRequests(window: 30, now: { clock })
        let inFrame = frame("https://example.com/frame.html")
        requests.note(URL(string: "https://example.com/get")!, frame: inFrame)
        clock += 20
        requests.note(URL(string: "https://cdn.example.net/f.zip")!, frame: inFrame)
        clock += 20
        XCTAssertTrue(requests.take(URL(string: "https://cdn.example.net/f.zip")!))
    }

    /// Reviewer scenario 3: sibling `about:srcdoc` or `about:blank` frames
    /// share an address, so they never share a chain: a click in one is not
    /// joined by a click in another, and a load in one drops nothing.
    func testSrcdocAndBlankFramesNeverShareAChain() {
        for document in ["about:srcdoc", "about:blank"] {
            let requests = BrowserUserFrameRequests()
            let sibling = frame(document)
            let clicked = URL(string: "https://example.com/file.zip")!
            requests.note(clicked, frame: sibling)
            let other = URL(string: "https://ads.example.org/other.zip")!
            XCTAssertFalse(requests.noteFrameAction(other, frame: sibling), document)
            XCTAssertEqual(decide(main: false, canShow: false, user: requests.take(other)), .ignore, document)
            XCTAssertTrue(requests.take(clicked), "\(document): the click is untouched by a sibling's load")
            // Two clicks in such frames are two chains: taking one leaves the other.
            requests.note(URL(string: "https://example.com/1.zip")!, frame: sibling)
            requests.note(URL(string: "https://example.com/2.zip")!, frame: sibling)
            XCTAssertTrue(requests.take(URL(string: "https://example.com/1.zip")!), document)
            XCTAssertTrue(requests.take(URL(string: "https://example.com/2.zip")!), document)
        }
        XCTAssertFalse(frame("about:srcdoc").identifiesAFrame)
        XCTAssertFalse(BrowserFrameKey(documentURL: nil, originScheme: "", originHost: "", originPort: 0)
            .identifiesAFrame)
        XCTAssertTrue(frame("https://example.com/frame.html").identifiesAFrame)
    }

    /// A click to a `#fragment` of the frame's own document is a
    /// same-document navigation: no response comes, so nothing is
    /// remembered that a later load of that address could claim.
    func testASameDocumentFragmentClickIsNotRemembered() {
        let requests = BrowserUserFrameRequests()
        let inFrame = frame("https://example.com/frame.html")
        XCTAssertFalse(requests.note(URL(string: "https://example.com/frame.html#section")!, frame: inFrame))
        XCTAssertFalse(requests.take(URL(string: "https://example.com/frame.html")!))
        XCTAssertFalse(requests.noteFrameAction(URL(string: "https://example.com/x.zip")!, frame: inFrame),
                       "no chain was made to drop")
    }

    /// The response answers the chain once: after it, a hop-shaped load in
    /// that frame finds nothing to join.
    func testAResponseClearsTheClicksChain() {
        let requests = BrowserUserFrameRequests()
        let inFrame = frame("https://example.com/frame.html")
        let file = URL(string: "https://example.com/file.zip")!
        requests.note(file, frame: inFrame)
        XCTAssertTrue(requests.take(file))
        XCTAssertFalse(requests.noteFrameAction(URL(string: "https://example.com/next.zip")!, frame: inFrame))
        XCTAssertFalse(requests.take(URL(string: "https://example.com/next.zip")!))
    }

    // MARK: - f11 a slow server's clicked download still matches

    /// The default window is minutes, not seconds: a clicked export whose
    /// server takes several minutes to send its headers is still the user's.
    func testASlowServersClickedDownloadStillMatchesByDefault() {
        var clock: TimeInterval = 1_000
        let requests = BrowserUserFrameRequests(now: { clock })
        XCTAssertGreaterThanOrEqual(requests.window, 300, "the window outlasts a generated export")
        let export = URL(string: "https://example.com/export?format=csv")!
        requests.note(export, frame: frame("https://example.com/frame.html"))
        clock += 4 * 60
        XCTAssertEqual(decide(main: false, canShow: false, user: requests.take(export)), .download)
    }

    /// Abandoned clicks are still bounded past the default window.
    func testAnAbandonedClickStillExpiresPastTheDefaultWindow() {
        var clock: TimeInterval = 1_000
        let requests = BrowserUserFrameRequests(now: { clock })
        let file = URL(string: "https://example.com/file.zip")!
        requests.note(file, frame: frame("https://example.com/frame.html"))
        clock += BrowserUserFrameRequests.defaultWindow + 1
        XCTAssertFalse(requests.take(file))
    }

    // MARK: - f12 a non-click action drops only a load it replaces

    /// A script setting `location.hash` in the frame is a same-document
    /// navigation that replaces no load: the clicked download still lands.
    func testAScriptFragmentNavigationKeepsTheFramesClick() {
        let requests = BrowserUserFrameRequests()
        let inFrame = frame("https://example.com/frame.html")
        let file = URL(string: "https://example.com/file.zip")!
        requests.note(file, frame: inFrame)
        XCTAssertFalse(requests.noteFrameAction(URL(string: "https://example.com/frame.html#step2")!, frame: inFrame))
        XCTAssertEqual(decide(main: false, canShow: false, user: requests.take(file)), .download)
    }

    /// A non-click load to a fragment of a *different* document is a real
    /// load, but not of the click's address: it is never adopted and drops
    /// nothing.
    func testANonClickFragmentLoadOfAnotherDocumentKeepsAnUnrelatedClick() {
        let requests = BrowserUserFrameRequests()
        let inFrame = frame("https://example.com/frame.html")
        let file = URL(string: "https://example.com/file.zip")!
        requests.note(file, frame: inFrame)
        let other = URL(string: "https://example.com/other.html#top")!
        XCTAssertFalse(requests.noteFrameAction(other, frame: inFrame))
        XCTAssertFalse(requests.take(other), "never adopted")
        XCTAssertEqual(decide(main: false, canShow: false, user: requests.take(file)), .download)
    }

    /// A non-click load of one of the chain's addresses, with a fragment the
    /// match ignores, would pass for the click's response: it drops the chain.
    func testANonClickFragmentLoadOfAChainAddressDropsTheClick() {
        let requests = BrowserUserFrameRequests()
        let inFrame = frame("https://example.com/frame.html")
        let file = URL(string: "https://example.com/file.zip")!
        requests.note(file, frame: inFrame)
        XCTAssertTrue(requests.noteFrameAction(URL(string: "https://example.com/file.zip#auto")!, frame: inFrame))
        XCTAssertEqual(decide(main: false, canShow: false, user: requests.take(file)), .ignore)
    }

    /// `WKFrameInfo` names no frame, so a sibling iframe showing the same
    /// document has the same key. Its unrelated non-click load (a refresh,
    /// an ad rotation) drops nothing: the other frame's clicked download is
    /// kept, and the sibling's load is never adopted.
    func testASiblingFrameWithTheSameDocumentKeepsTheOtherFramesClickedDownload() {
        let requests = BrowserUserFrameRequests()
        let first = frame("https://example.com/widget.html")
        let sibling = frame("https://example.com/widget.html")
        XCTAssertEqual(first, sibling, "no public fact tells the two apart")
        let file = URL(string: "https://example.com/file.zip")!
        requests.note(file, frame: first)
        let refresh = URL(string: "https://example.com/widget.html?refresh=1")!
        XCTAssertFalse(requests.noteFrameAction(refresh, frame: sibling), "an unrelated load drops nothing")
        XCTAssertFalse(requests.take(refresh), "the sibling's load is never adopted")
        XCTAssertEqual(decide(main: false, canShow: false, user: requests.take(file)), .download,
                       "the clicked download is kept")
    }

    /// A non-click load of an address a click waits for, in a sibling with
    /// the same key, is not adopted: it drops the chain, so its response is
    /// not taken as the click's.
    func testANonClickLoadOfTheClickedAddressInASiblingDropsTheChain() {
        let requests = BrowserUserFrameRequests()
        let first = frame("https://example.com/widget.html")
        let file = URL(string: "https://example.com/file.zip")!
        requests.note(file, frame: first)
        XCTAssertTrue(requests.noteFrameAction(file, frame: frame("https://example.com/widget.html")))
        XCTAssertEqual(decide(main: false, canShow: false, user: requests.take(file)), .ignore)
    }

    /// The same holds in an unrelated frame (another document, another
    /// origin) and against a redirect hop's address: any address of a chain
    /// that a non-click load fetches drops the whole chain, since `take`
    /// matches by address alone.
    func testANonClickLoadOfAnyChainAddressInAnotherFrameDropsTheChain() {
        let requests = BrowserUserFrameRequests()
        let inFrame = frame("https://example.com/frame.html")
        let clicked = URL(string: "https://example.com/get?id=7")!
        let cdn = URL(string: "https://cdn.example.net/f7.zip")!
        requests.note(clicked, frame: inFrame)
        requests.note(cdn, frame: inFrame)
        let adFrame = frame("https://ads.example.org/ad.html", host: "ads.example.org")
        XCTAssertTrue(requests.noteFrameAction(cdn, frame: adFrame))
        XCTAssertFalse(requests.take(cdn))
        XCTAssertFalse(requests.take(clicked), "the whole chain went")
    }

    /// `about:` frames share no chain, but a non-click load of a waiting
    /// click's address in one still drops it, and so does one against a
    /// click noted with no frame: the response would match either.
    func testANonClickLoadOfAChainAddressDropsAboutFrameAndFramelessClicks() {
        for document in ["about:srcdoc", "about:blank"] {
            let requests = BrowserUserFrameRequests()
            let file = URL(string: "https://example.com/file.zip")!
            requests.note(file, frame: frame(document))
            XCTAssertTrue(requests.noteFrameAction(file, frame: frame(document)), document)
            XCTAssertFalse(requests.take(file), document)
        }
        let requests = BrowserUserFrameRequests()
        let file = URL(string: "https://example.com/file.zip")!
        requests.note(file)
        XCTAssertTrue(requests.noteFrameAction(file, frame: frame("https://example.com/frame.html")))
        XCTAssertFalse(requests.take(file))
    }

    /// A non-click load drops only the chains holding its address: another
    /// click waiting in the same frame's key for a different address stays.
    func testANonClickLoadDropsOnlyTheChainsHoldingItsAddress() {
        let requests = BrowserUserFrameRequests()
        let first = URL(string: "https://example.com/first.zip")!
        let second = URL(string: "https://example.com/second.zip")!
        requests.note(first, frame: frame("about:srcdoc"))
        requests.note(second, frame: frame("about:srcdoc"))
        XCTAssertTrue(requests.noteFrameAction(first, frame: frame("about:srcdoc")))
        XCTAssertFalse(requests.take(first))
        XCTAssertTrue(requests.take(second))
    }

    /// A script setting `location.hash` to a fragment of the frame's own
    /// document drops nothing, even when that document's address is a
    /// waiting click's: a same-document navigation brings no response.
    func testASameDocumentFragmentNeverDropsEvenAChainHoldingTheDocument() {
        let requests = BrowserUserFrameRequests()
        let page = URL(string: "https://example.com/frame.html")!
        requests.note(page, frame: frame("https://example.com/list.html"))
        XCTAssertFalse(requests.noteFrameAction(
            URL(string: "https://example.com/frame.html#s2")!, frame: frame("https://example.com/frame.html")))
        XCTAssertTrue(requests.take(page))
    }

    // MARK: - f13 a response takes only the addresses that led to it

    /// Reviewer order: a click in one iframe and a click in a sibling with
    /// the same key join one chain `[X, Y]`; the first frame's response at
    /// `X` takes `X` alone, and the sibling's clicked download at `Y` still
    /// lands.
    func testASiblingsClickSurvivesTheFirstClicksResponse() {
        let requests = BrowserUserFrameRequests()
        let widget = frame("https://example.com/widget.html")
        let first = URL(string: "https://example.com/first.zip")!
        let second = URL(string: "https://example.com/second.zip")!
        requests.note(first, frame: widget)
        requests.note(second, frame: frame("https://example.com/widget.html"))
        XCTAssertEqual(decide(main: false, canShow: false, user: requests.take(first)), .download)
        XCTAssertEqual(decide(main: false, canShow: false, user: requests.take(second)), .download,
                       "the sibling's click waits for its own response")
        XCTAssertFalse(requests.take(first))
        XCTAssertFalse(requests.take(second))
    }

    /// A redirect chain `[X, X']` answered at `X'` clears both addresses.
    func testARedirectChainAnsweredAtItsLastHopClearsEveryAddress() {
        let requests = BrowserUserFrameRequests()
        let inFrame = frame("https://example.com/frame.html")
        let clicked = URL(string: "https://example.com/get?id=1")!
        let cdn = URL(string: "https://cdn.example.net/1.zip")!
        requests.note(clicked, frame: inFrame)
        requests.note(cdn, frame: inFrame)
        XCTAssertTrue(requests.take(cdn))
        XCTAssertFalse(requests.take(clicked), "the hop's click went with it")
    }

    /// A click replaced by a re-click in the same frame, `[X, Y]`, answered
    /// at `Y`, clears both: the replaced click answers nothing later.
    func testAReClickAnsweredAtTheLaterAddressClearsTheReplacedClick() {
        let requests = BrowserUserFrameRequests()
        let inFrame = frame("https://example.com/frame.html")
        let replaced = URL(string: "https://example.com/a.zip")!
        let reClick = URL(string: "https://example.com/b.zip")!
        requests.note(replaced, frame: inFrame)
        requests.note(reClick, frame: inFrame)
        XCTAssertTrue(requests.take(reClick))
        XCTAssertFalse(requests.take(replaced))
    }

    /// A middle hop's response takes the addresses before it and keeps the
    /// later ones, which are still within the chain's cap and window.
    func testTakingAMiddleAddressKeepsTheLaterOnesUntilTheWindow() {
        var clock: TimeInterval = 1_000
        let requests = BrowserUserFrameRequests(window: 30, now: { clock })
        let inFrame = frame("https://example.com/frame.html")
        let addresses = (0..<3).map { URL(string: "https://example.com/\($0).zip")! }
        for address in addresses { requests.note(address, frame: inFrame) }
        XCTAssertTrue(requests.take(addresses[1]))
        XCTAssertFalse(requests.take(addresses[0]))
        clock += 31
        XCTAssertFalse(requests.take(addresses[2]), "what is kept still expires with the window")
    }

    // MARK: - f14 an unclicked load never passes for a later click

    /// Reviewer order: an unclicked load of `X` starts, then the user clicks
    /// `X` in a sibling; the unclicked response arrives first and is not
    /// saved, and the click's own response after it is.
    func testAnUnclickedLoadStartedBeforeAClickIsNotTakenAsTheClick() {
        let requests = BrowserUserFrameRequests()
        let widget = frame("https://example.com/widget.html")
        let file = URL(string: "https://example.com/file.zip")!
        XCTAssertFalse(requests.noteFrameAction(file, frame: widget), "no chain to drop yet")
        requests.note(file, frame: frame("https://example.com/widget.html"))
        XCTAssertEqual(decide(main: false, canShow: false, user: requests.take(file)), .ignore,
                       "the unclicked load's response is not the user's")
        XCTAssertEqual(decide(main: false, canShow: false, user: requests.take(file)), .download,
                       "the click's own response still is")
    }

    /// The same frame's click replaces the unclicked load, whose response
    /// never comes: the click's response is consumed as the unclicked
    /// load's, and nothing is saved (the documented side to err on).
    func testAClickReplacingAnUnclickedLoadOfItsAddressSavesNothing() {
        let requests = BrowserUserFrameRequests()
        let inFrame = frame("https://example.com/frame.html")
        let file = URL(string: "https://example.com/file.zip#a")!
        requests.noteFrameAction(file, frame: inFrame)
        requests.note(file, frame: inFrame)
        XCTAssertEqual(decide(main: false, canShow: false,
                              user: requests.take(URL(string: "https://example.com/file.zip")!)), .ignore)
    }

    /// An unclicked load of a chain address that starts after the click
    /// still drops the chain, and a click made after that load cannot take
    /// its response.
    func testAnUnclickedLoadAfterTheClickDropsItAndIsRememberedForALaterClick() {
        let requests = BrowserUserFrameRequests()
        let inFrame = frame("https://example.com/frame.html")
        let file = URL(string: "https://example.com/file.zip")!
        requests.note(file, frame: inFrame)
        XCTAssertTrue(requests.noteFrameAction(file, frame: frame("https://example.com/ad.html")))
        requests.note(file, frame: inFrame)
        XCTAssertFalse(requests.take(file), "the unclicked load's response is not the new click's")
        XCTAssertTrue(requests.take(file), "the new click's own response is")
    }

    /// Unclicked loads are bounded like clicks: they expire with the window
    /// and keep at most sixteen, the oldest going first.
    func testUnclickedLoadsExpireAndAreCapped() {
        var clock: TimeInterval = 1_000
        let requests = BrowserUserFrameRequests(window: 30, now: { clock })
        let inFrame = frame("https://example.com/frame.html")
        let file = URL(string: "https://example.com/file.zip")!
        requests.noteFrameAction(file, frame: inFrame)
        clock += 31
        requests.note(file, frame: inFrame)
        XCTAssertTrue(requests.take(file), "an expired unclicked load answers nothing")

        let oldest = URL(string: "https://example.com/u0")!
        requests.noteFrameAction(oldest, frame: inFrame)
        for index in 1...16 {
            requests.noteFrameAction(URL(string: "https://example.com/u\(index)")!, frame: inFrame)
        }
        requests.note(oldest, frame: frame("about:srcdoc"))
        XCTAssertTrue(requests.take(oldest), "the oldest unclicked load went past the cap")
    }

    /// A same-document fragment is not an unclicked load: a click to the
    /// document's address keeps its response.
    func testASameDocumentFragmentIsNotRememberedAsAnUnclickedLoad() {
        let requests = BrowserUserFrameRequests()
        let page = URL(string: "https://example.com/frame.html")!
        XCTAssertFalse(requests.noteFrameAction(
            URL(string: "https://example.com/frame.html#s2")!, frame: frame("https://example.com/frame.html")))
        requests.note(page, frame: frame("https://example.com/list.html"))
        XCTAssertTrue(requests.take(page))
    }

    // MARK: - f15 a frame's link activation is the user's only after real input

    private func frameAction(
        link: Bool = true, download: Bool = false, input: BrowserRecentUserInput,
        chain: Bool = false
    ) -> BrowserActionPolicy {
        BrowserActionPolicy.decide(
            isMainFrame: false, isUserActivation: link, shouldPerformDownload: download,
            continuesUserChain: chain, consumeUserInput: { input.consume() })
    }

    /// A real, delivered mouse-up just before the frame's `.linkActivated`:
    /// the click is the user's, remembered, and its file is saved.
    func testAFrameClickWithARecentRealInputIsTheUsers() {
        var clock: TimeInterval = 1_000
        let input = BrowserRecentUserInput(now: { clock })
        input.record(.mouse, "mouseUp", delivered: true, synthesized: false)
        clock += 0.05
        let action = frameAction(input: input)
        XCTAssertEqual(action, BrowserActionPolicy(load: .allow, isUserFrameRequest: true))
        let requests = BrowserUserFrameRequests()
        let file = URL(string: "https://example.com/report.zip")!
        if action.isUserFrameRequest { requests.note(file, frame: frame("https://example.com/frame.html")) }
        XCTAssertEqual(decide(main: false, canShow: false, user: requests.take(file)), .download)
    }

    /// A key press (Return on a focused link) counts as a real input too.
    func testAFrameLinkActivatedByARecentKeyDownIsTheUsers() {
        let input = BrowserRecentUserInput()
        input.record(.keyboard, "keyDown", delivered: true, synthesized: false)
        XCTAssertTrue(frameAction(input: input).isUserFrameRequest)
    }

    /// A script's `anchor.click()` in an iframe with no input behind it is
    /// `.linkActivated` to WebKit, but it is not the user's: it is an
    /// unclicked load, remembered as such, and its file is not saved.
    func testAFrameLinkActivatedWithNoRecentInputIsNotTheUsers() {
        let input = BrowserRecentUserInput()
        let action = frameAction(input: input)
        XCTAssertEqual(action, BrowserActionPolicy(load: .allow, isUserFrameRequest: false))
        let requests = BrowserUserFrameRequests()
        let inFrame = frame("https://example.com/ad.html")
        let file = URL(string: "https://example.com/payload.zip")!
        if action.isUserFrameRequest {
            requests.note(file, frame: inFrame)
        } else {
            requests.noteFrameAction(file, frame: inFrame)
        }
        XCTAssertEqual(decide(main: false, canShow: false, user: requests.take(file)), .ignore)
    }

    /// The agent's synthesized input, an input the gate did not deliver,
    /// and an event that activates nothing (a mouse-down, a scroll, a
    /// key-up) are no evidence of the user.
    func testASynthesizedOrUndeliveredInputDoesNotCount() {
        let synthesized = BrowserRecentUserInput()
        synthesized.record(.mouse, "mouseUp", delivered: true, synthesized: true)
        XCTAssertFalse(synthesized.hasGrant)
        XCTAssertFalse(frameAction(input: synthesized).isUserFrameRequest)

        let blocked = BrowserRecentUserInput()
        blocked.record(.mouse, "mouseUp", delivered: false, synthesized: false)
        blocked.record(.keyboard, "keyDown", delivered: false, synthesized: false)
        XCTAssertFalse(blocked.hasGrant)
        XCTAssertFalse(frameAction(input: blocked).isUserFrameRequest)

        let other = BrowserRecentUserInput()
        for event in ["mouseDown", "scrollWheel", "keyUp", "flagsChanged", "mouseDragged"] {
            other.record(.mouse, event, delivered: true, synthesized: false)
        }
        XCTAssertFalse(other.hasGrant)
    }

    /// A script clicking an `<a download>` in an iframe with no input behind
    /// it saves nothing: the action is canceled. After a real input it is a
    /// download, and in the main frame it stays a download as before.
    func testAFrameDownloadLinkWithNoRecentInputIsNotDownloaded() {
        let idle = BrowserRecentUserInput()
        XCTAssertEqual(frameAction(download: true, input: idle),
                       BrowserActionPolicy(load: .cancel, isUserFrameRequest: false))
        XCTAssertEqual(frameAction(link: false, download: true, input: idle).load, .cancel)
        XCTAssertEqual(frameAction(download: true, input: idle, chain: true).load, .cancel,
                       "a chain waiting in the frame is no evidence for a download link")

        let pressed = BrowserRecentUserInput()
        pressed.record(.mouse, "mouseUp", delivered: true, synthesized: false)
        XCTAssertEqual(frameAction(download: true, input: pressed).load, .download)
        XCTAssertEqual(BrowserActionPolicy.decide(
            isMainFrame: true, isUserActivation: true, shouldPerformDownload: true,
            hadRecentUserInput: false, continuesUserChain: false).load, .download,
                       "the main frame is unchanged")
    }

    /// The grant's window boundary: a grant exactly `window` seconds old
    /// still counts, a moment later it does not, and a clock that went
    /// backwards counts nothing.
    func testTheRecentInputWindowBoundary() {
        var clock: TimeInterval = 1_000
        let input = BrowserRecentUserInput(window: 10, now: { clock })
        XCTAssertFalse(input.hasGrant, "no input yet")
        input.record(.mouse, "mouseUp", delivered: true, synthesized: false)
        XCTAssertTrue(input.hasGrant)
        clock += 10
        XCTAssertTrue(input.hasGrant, "exactly the window")
        XCTAssertTrue(frameAction(input: input).isUserFrameRequest)

        input.record(.mouse, "mouseUp", delivered: true, synthesized: false)
        clock += 10.001
        XCTAssertFalse(input.hasGrant, "past the window")
        XCTAssertFalse(frameAction(input: input).isUserFrameRequest)

        input.record(.mouse, "mouseUp", delivered: true, synthesized: false)
        clock -= 5
        XCTAssertFalse(input.hasGrant, "an input in the future is no evidence")
        XCTAssertEqual(BrowserRecentUserInput.defaultWindow, 10)
    }

    // MARK: - f18 one real input grants one frame activation

    /// A busy page: the real click's policy check comes 5 s after its
    /// mouse-up. The grant is still waiting, so the click is the user's
    /// and its file is saved.
    func testARealClickWhosePolicyCheckComesFiveSecondsLaterIsStillTheUsers() {
        var clock: TimeInterval = 1_000
        let input = BrowserRecentUserInput(now: { clock })
        input.record(.mouse, "mouseUp", delivered: true, synthesized: false)
        clock += 5
        let action = frameAction(input: input)
        XCTAssertEqual(action, BrowserActionPolicy(load: .allow, isUserFrameRequest: true))
        let requests = BrowserUserFrameRequests(now: { clock })
        let file = URL(string: "https://example.com/report.zip")!
        requests.note(file, frame: frame("https://example.com/frame.html"))
        XCTAssertEqual(decide(main: false, canShow: false, user: requests.take(file)), .download)
    }

    /// One input grants one activation: the first frame `.linkActivated` or
    /// `<a download>` spends it, and a second one right after (a script's
    /// `anchor.click()` riding the same click) is not the user's. Two
    /// inputs grant two.
    func testOneInputGrantsOneActivation() {
        let input = BrowserRecentUserInput()
        input.record(.mouse, "mouseUp", delivered: true, synthesized: false)
        XCTAssertTrue(frameAction(input: input).isUserFrameRequest, "the real click spends the grant")
        XCTAssertFalse(frameAction(input: input).isUserFrameRequest, "nothing left for a second activation")
        XCTAssertEqual(frameAction(download: true, input: input).load, .cancel)

        input.record(.mouse, "mouseUp", delivered: true, synthesized: false)
        XCTAssertEqual(frameAction(download: true, input: input).load, .download, "a download link spends one too")
        XCTAssertFalse(input.hasGrant)

        input.record(.mouse, "mouseUp", delivered: true, synthesized: false)
        input.record(.keyboard, "keyDown", delivered: true, synthesized: false)
        XCTAssertTrue(frameAction(input: input).isUserFrameRequest)
        XCTAssertTrue(frameAction(input: input).isUserFrameRequest)
        XCTAssertFalse(frameAction(input: input).isUserFrameRequest)
    }

    /// Only an action that needs a grant spends one: a hop that continues a
    /// click chain, a main-frame action and a frame load that is not a link
    /// leave it for the activation it belongs to. The agent's synthesized
    /// input and an undelivered one grant nothing to spend.
    func testOnlyAnActivationThatNeedsAGrantSpendsIt() {
        let input = BrowserRecentUserInput()
        input.record(.mouse, "mouseUp", delivered: true, synthesized: false)
        XCTAssertTrue(frameAction(input: input, chain: true).isUserFrameRequest, "a hop needs no grant")
        XCTAssertFalse(frameAction(link: false, input: input).isUserFrameRequest)
        XCTAssertEqual(BrowserActionPolicy.decide(
            isMainFrame: true, isUserActivation: true, shouldPerformDownload: false,
            continuesUserChain: false, consumeUserInput: { input.consume() }).load, .allow)
        XCTAssertEqual(BrowserActionPolicy.decide(
            isMainFrame: nil, isUserActivation: true, shouldPerformDownload: true,
            continuesUserChain: false, consumeUserInput: { input.consume() }).load, .download)
        XCTAssertTrue(input.hasGrant, "none of them spent the grant")
        XCTAssertTrue(frameAction(input: input).isUserFrameRequest)

        input.record(.mouse, "mouseUp", delivered: true, synthesized: true)
        input.record(.mouse, "otherMouseUp", delivered: false, synthesized: false)
        XCTAssertFalse(input.hasGrant)
        XCTAssertFalse(BrowserActionPolicy.needsUserInput(
            isMainFrame: false, isUserActivation: true, shouldPerformDownload: false, continuesUserChain: true))
        XCTAssertTrue(BrowserActionPolicy.needsUserInput(
            isMainFrame: false, isUserActivation: false, shouldPerformDownload: true, continuesUserChain: true))
    }

    /// A clicked link's slow redirect hop arrives long after the input, in
    /// the frame whose click still waits: it continues the chain and the
    /// file is saved. The same `.linkActivated` in a frame with no chain,
    /// or an `about:` frame, is unclicked.
    func testASlowRedirectHopContinuesTheClicksChainWithoutInput() {
        var clock: TimeInterval = 1_000
        let input = BrowserRecentUserInput(now: { clock })
        let requests = BrowserUserFrameRequests(now: { clock })
        let inFrame = frame("https://example.com/frame.html")
        let clicked = URL(string: "https://example.com/export?id=1")!
        let hop = URL(string: "https://cdn.example.net/export-1.zip")!
        input.record(.mouse, "mouseUp", delivered: true, synthesized: false)
        XCTAssertTrue(frameAction(input: input, chain: requests.hasChain(in: inFrame)).isUserFrameRequest)
        requests.note(clicked, frame: inFrame)
        clock += 30
        let hopAction = frameAction(input: input, chain: requests.hasChain(in: inFrame))
        XCTAssertTrue(hopAction.isUserFrameRequest)
        requests.note(hop, frame: inFrame)
        XCTAssertEqual(decide(main: false, canShow: false, user: requests.take(hop)), .download)

        XCTAssertFalse(requests.hasChain(in: inFrame), "the response took the chain")
        XCTAssertFalse(frameAction(input: input, chain: requests.hasChain(in: inFrame)).isUserFrameRequest)
        requests.note(clicked, frame: frame("about:srcdoc"))
        XCTAssertFalse(requests.hasChain(in: frame("about:srcdoc")), "an about: frame continues nothing")
    }

    // MARK: - f16 an unclicked load's response takes its earlier hops

    /// Reviewer order: an unclicked load of `X` is redirected to `X'` in
    /// its frame and answered at `X'`; then the user clicks `X`. The
    /// response took the unclicked hop `X` too, so the click's response at
    /// `X` is the user's.
    func testAnUnclickedRedirectAnsweredAtItsHopLeavesNoEarlierAddress() {
        let requests = BrowserUserFrameRequests()
        let widget = frame("https://example.com/widget.html")
        let start = URL(string: "https://example.com/file.zip")!
        let hop = URL(string: "https://cdn.example.net/file.zip")!
        requests.noteFrameAction(start, frame: widget)
        requests.noteFrameAction(hop, frame: widget)
        XCTAssertEqual(decide(main: false, canShow: false, user: requests.take(hop)), .ignore,
                       "the unclicked load's own response")
        requests.note(start, frame: frame("https://example.com/list.html"))
        XCTAssertEqual(decide(main: false, canShow: false, user: requests.take(start)), .download,
                       "no stale unclicked hop swallows the click's response")
    }

    /// An unclicked chain is taken only up to the answering address: a later
    /// unclicked load in the same frame key still waits for its response.
    func testAnUnclickedChainKeepsTheAddressesAfterTheAnsweringOne() {
        let requests = BrowserUserFrameRequests()
        let widget = frame("https://example.com/widget.html")
        let first = URL(string: "https://example.com/a.zip")!
        let later = URL(string: "https://example.com/b.zip")!
        requests.noteFrameAction(first, frame: widget)
        requests.noteFrameAction(later, frame: widget)
        XCTAssertFalse(requests.take(first))
        requests.note(later, frame: frame("https://example.com/list.html"))
        XCTAssertFalse(requests.take(later), "the later unclicked load still answers first")
        XCTAssertTrue(requests.take(later), "then the click's own response")
    }

    /// Unclicked loads in `about:` frames never share a chain: answering one
    /// leaves the other's address waiting.
    func testUnclickedLoadsInAboutFramesNeverShareAChain() {
        for document in ["about:srcdoc", "about:blank"] {
            let requests = BrowserUserFrameRequests()
            let first = URL(string: "https://example.com/1.zip")!
            let second = URL(string: "https://example.com/2.zip")!
            requests.noteFrameAction(first, frame: frame(document))
            requests.noteFrameAction(second, frame: frame(document))
            XCTAssertFalse(requests.take(second), document)
            requests.note(first, frame: frame("https://example.com/list.html"))
            XCTAssertFalse(requests.take(first), "\(document): the other frame's unclicked load still answers")
            XCTAssertTrue(requests.take(first), document)
        }
    }

    /// Each unclicked hop restarts its chain's window, as a click's does.
    func testEachUnclickedHopRestartsTheWindow() {
        var clock: TimeInterval = 1_000
        let requests = BrowserUserFrameRequests(window: 30, now: { clock })
        let widget = frame("https://example.com/widget.html")
        let start = URL(string: "https://example.com/get")!
        let hop = URL(string: "https://cdn.example.net/f.zip")!
        requests.noteFrameAction(start, frame: widget)
        clock += 20
        requests.noteFrameAction(hop, frame: widget)
        clock += 20
        requests.note(hop, frame: frame("https://example.com/list.html"))
        XCTAssertFalse(requests.take(hop), "the unclicked chain is still alive")
        XCTAssertTrue(requests.take(hop))
    }

    // MARK: - f19 every window is on the monotonic clock

    /// Both seams default to the monotonic clock, `systemUptime`, never the
    /// wall clock, so a clock step neither ages nor revives a grant or a
    /// chain.
    func testTheClockSeamsAreMonotonic() {
        let before = ProcessInfo.processInfo.systemUptime
        let reading = BrowserRecentUserInput.uptime()
        let after = ProcessInfo.processInfo.systemUptime
        XCTAssertGreaterThanOrEqual(reading, before)
        XCTAssertLessThanOrEqual(reading, after)

        let input = BrowserRecentUserInput()
        input.record(.mouse, "mouseUp", delivered: true, synthesized: false)
        XCTAssertTrue(input.hasGrant, "a grant on the default clock is fresh")
        XCTAssertTrue(input.consume())

        let requests = BrowserUserFrameRequests()
        let inFrame = frame("https://example.com/frame.html")
        requests.note(URL(string: "https://example.com/export?id=1")!, frame: inFrame)
        XCTAssertTrue(requests.hasChain(in: inFrame), "a chain on the default clock is fresh")
    }

    // MARK: - f17 an orphaned chain grants no trust

    /// A click whose load died (no response ever comes), then the page is
    /// reloaded: the main frame's navigation clears every chain and every
    /// grant, so a script's `anchor.click()` in the same frame afterwards,
    /// with no input, continues nothing and its file is not saved, and the
    /// orphaned click's address answers nothing either.
    func testAnOrphanedChainAndAReloadGrantNothing() {
        let input = BrowserRecentUserInput()
        let requests = BrowserUserFrameRequests()
        let inFrame = frame("https://example.com/frame.html")
        let clicked = URL(string: "https://example.com/export?id=1")!
        let scripted = URL(string: "https://evil.example/payload.zip")!
        input.record(.mouse, "mouseUp", delivered: true, synthesized: false)
        input.record(.mouse, "mouseUp", delivered: true, synthesized: false)
        XCTAssertTrue(frameAction(input: input, chain: requests.hasChain(in: inFrame)).isUserFrameRequest)
        requests.note(clicked, frame: inFrame)
        requests.noteFrameAction(URL(string: "https://example.com/ad.html")!, frame: inFrame)

        // The main frame reloads (WebKitBrowserEngine's navigation start
        // and commit).
        requests.clear()
        input.clear()
        XCTAssertFalse(input.hasGrant, "the second click's grant went with the page")
        XCTAssertFalse(requests.hasChain(in: inFrame), "the orphaned chain went with the page")
        let action = frameAction(input: input, chain: requests.hasChain(in: inFrame))
        XCTAssertFalse(action.isUserFrameRequest)
        if action.isUserFrameRequest {
            requests.note(scripted, frame: inFrame)
        } else {
            requests.noteFrameAction(scripted, frame: inFrame)
        }
        XCTAssertEqual(decide(main: false, canShow: false, user: requests.take(scripted)), .ignore)
        XCTAssertFalse(requests.take(clicked), "the orphaned click's address answers nothing")
    }

    /// A `.linkActivated` in the frame after the hop window has passed since
    /// the chain was last touched is not continued: a dead chain makes no
    /// later script's click the user's, though the chain still waits for its
    /// own response by address within the memory window.
    func testAHopAfterTheHopWindowIsNotContinued() {
        var clock: TimeInterval = 1_000
        let input = BrowserRecentUserInput(now: { clock })
        let requests = BrowserUserFrameRequests(now: { clock })
        let inFrame = frame("https://example.com/frame.html")
        let clicked = URL(string: "https://example.com/export?id=1")!
        requests.note(clicked, frame: inFrame)
        clock += BrowserUserFrameRequests.defaultHopWindow
        XCTAssertTrue(requests.hasChain(in: inFrame), "exactly the hop window still continues")
        clock += 0.001
        XCTAssertFalse(requests.hasChain(in: inFrame), "past the hop window")
        XCTAssertFalse(frameAction(input: input, chain: requests.hasChain(in: inFrame)).isUserFrameRequest)
        XCTAssertTrue(requests.take(clicked), "the click's own response still matches by address")

        XCTAssertEqual(BrowserUserFrameRequests.defaultHopWindow, 60)
        XCTAssertLessThan(BrowserUserFrameRequests.defaultHopWindow, BrowserUserFrameRequests.defaultWindow)
        XCTAssertEqual(BrowserUserFrameRequests(window: 30).hopWindow, 30, "never longer than the memory window")
    }

    /// Each hop restarts the hop window: a redirect chain whose every hop
    /// comes within a minute of the one before is continued to its end,
    /// however long the whole chain takes.
    func testEachHopRestartsTheHopWindow() {
        var clock: TimeInterval = 1_000
        let input = BrowserRecentUserInput(now: { clock })
        let requests = BrowserUserFrameRequests(now: { clock })
        let inFrame = frame("https://example.com/frame.html")
        input.record(.mouse, "mouseUp", delivered: true, synthesized: false)
        XCTAssertTrue(frameAction(input: input, chain: requests.hasChain(in: inFrame)).isUserFrameRequest)
        requests.note(URL(string: "https://example.com/export?id=1")!, frame: inFrame)
        var last = URL(string: "https://example.com/export?id=1")!
        for hop in 1...3 {
            clock += 50
            XCTAssertTrue(frameAction(input: input, chain: requests.hasChain(in: inFrame)).isUserFrameRequest,
                          "hop \(hop)")
            last = URL(string: "https://cdn.example.net/step-\(hop)")!
            requests.note(last, frame: inFrame)
        }
        XCTAssertEqual(decide(main: false, canShow: false, user: requests.take(last)), .download)
    }

    // MARK: - f20 a form the user submits in a frame is a user activation

    /// The action as the engine decides it: the navigation type goes through
    /// `isUserActivation`, the one choke point, and one grant is spent.
    private func frameAction(
        type: WKNavigationType, main: Bool? = false, input: BrowserRecentUserInput, chain: Bool = false
    ) -> BrowserActionPolicy {
        BrowserActionPolicy.decide(
            isMainFrame: main, isUserActivation: BrowserActionPolicy.isUserActivation(type),
            shouldPerformDownload: false, continuesUserChain: chain, consumeUserInput: { input.consume() })
    }

    /// A link and a form submission, first or again, are a user's
    /// activation; a reload, back/forward and `.other` (a page setting
    /// `src`) never are.
    func testTheUserActivationTypesAreLinksAndFormSubmissions() {
        for type: WKNavigationType in [.linkActivated, .formSubmitted, .formResubmitted] {
            XCTAssertTrue(BrowserActionPolicy.isUserActivation(type), "\(type.rawValue)")
        }
        for type: WKNavigationType in [.reload, .backForward, .other] {
            XCTAssertFalse(BrowserActionPolicy.isUserActivation(type), "\(type.rawValue)")
        }
    }

    /// A real click on an iframe's submit button (an Export CSV form whose
    /// POST answers `attachment`): the submission spends the click's grant,
    /// is remembered, and its attachment is saved. A resubmission is the same.
    func testAFrameFormSubmitWithAGrantDownloads() {
        for type: WKNavigationType in [.formSubmitted, .formResubmitted] {
            var clock: TimeInterval = 1_000
            let input = BrowserRecentUserInput(now: { clock })
            let requests = BrowserUserFrameRequests(now: { clock })
            let inFrame = frame("https://example.com/reports.html")
            let export = URL(string: "https://example.com/export")!
            input.record(.mouse, "mouseUp", delivered: true, synthesized: false)
            clock += 0.05
            let action = frameAction(type: type, input: input, chain: requests.hasChain(in: inFrame))
            XCTAssertEqual(action, BrowserActionPolicy(load: .allow, isUserFrameRequest: true), "\(type.rawValue)")
            requests.note(export, frame: inFrame)
            XCTAssertEqual(decide(main: false, canShow: true, disposition: "attachment; filename=report.csv",
                                  user: requests.take(export)), .download, "\(type.rawValue)")
            XCTAssertFalse(frameAction(type: type, input: input).isUserFrameRequest,
                           "the submission spent the one grant")
        }
    }

    /// A script's `form.submit()` in an iframe with no real input behind it
    /// is `.formSubmitted` to WebKit, but not the user's: an unclicked load,
    /// and its attachment is not saved, just like a script's `anchor.click()`.
    func testAFrameFormSubmitWithoutAGrantDoesNotDownload() {
        let input = BrowserRecentUserInput()
        let requests = BrowserUserFrameRequests()
        let inFrame = frame("https://example.com/ad.html")
        let export = URL(string: "https://example.com/export")!
        let action = frameAction(type: .formSubmitted, input: input, chain: requests.hasChain(in: inFrame))
        XCTAssertEqual(action, BrowserActionPolicy(load: .allow, isUserFrameRequest: false))
        requests.noteFrameAction(export, frame: inFrame)
        XCTAssertEqual(decide(main: false, canShow: true, disposition: "attachment",
                              user: requests.take(export)), .ignore)
    }

    /// WebKit asks about a submitted form's redirect hop with the
    /// submission's own action (`.formSubmitted`, same frame): within the hop
    /// window it continues the chain with no grant, spends none, and the
    /// final address's attachment is saved.
    func testAFrameFormSubmitsRedirectHopContinuesTheChain() {
        var clock: TimeInterval = 1_000
        let input = BrowserRecentUserInput(now: { clock })
        let requests = BrowserUserFrameRequests(now: { clock })
        let inFrame = frame("https://example.com/reports.html")
        let export = URL(string: "https://example.com/export")!
        let hop = URL(string: "https://cdn.example.net/report-1.csv")!
        input.record(.mouse, "mouseUp", delivered: true, synthesized: false)
        XCTAssertTrue(frameAction(type: .formSubmitted, input: input,
                                  chain: requests.hasChain(in: inFrame)).isUserFrameRequest)
        requests.note(export, frame: inFrame)
        clock += 20
        let hopAction = frameAction(type: .formSubmitted, input: input, chain: requests.hasChain(in: inFrame))
        XCTAssertTrue(hopAction.isUserFrameRequest, "the hop continues the submission's chain")
        requests.note(hop, frame: inFrame)
        XCTAssertEqual(decide(main: false, canShow: true, disposition: "attachment",
                              user: requests.take(hop)), .download)
        XCTAssertFalse(requests.take(export), "the response took the whole chain")
    }

    /// The main frame is unchanged: a form submitted there needs no grant,
    /// spends none, is never a frame request, and its attachment is saved by
    /// the main-frame rule as before.
    func testAMainFrameFormSubmitIsUnchanged() {
        let input = BrowserRecentUserInput()
        input.record(.mouse, "mouseUp", delivered: true, synthesized: false)
        for type: WKNavigationType in [.formSubmitted, .formResubmitted] {
            XCTAssertFalse(BrowserActionPolicy.needsUserInput(
                isMainFrame: true, isUserActivation: BrowserActionPolicy.isUserActivation(type),
                shouldPerformDownload: false, continuesUserChain: false))
            XCTAssertEqual(frameAction(type: type, main: true, input: input),
                           BrowserActionPolicy(load: .allow, isUserFrameRequest: false))
        }
        XCTAssertTrue(input.consume(), "the main frame spent no grant")
        XCTAssertEqual(decide(main: true, canShow: true, disposition: "attachment"), .download)
        XCTAssertEqual(decide(main: true, canShow: true), .show)
    }
}
