//
//  BrowserResponsePolicy.swift
//  AgenticDeveloperHubSDK
//

import Foundation
import WebKit

/// What the browser does with a response once its headers have arrived:
/// show it, save it as a download, or drop it.
///
/// A pure decision over the facts WebKit hands the engine, so every case is
/// a unit test rather than a page load (`separation-of-concerns`).
public enum BrowserResponsePolicy: Equatable, Sendable {
    case show
    case download
    case ignore

    /// Decides one response.
    ///
    /// - A main-frame response is a download when the server marks it
    ///   `Content-Disposition: attachment`, whatever its type, or when WebKit
    ///   cannot display it; otherwise it is shown.
    /// - A frame's response (an iframe's) is shown when WebKit can display it
    ///   and the server did not mark it an attachment. Otherwise it is a
    ///   download only when the user asked for it, by activating a link or
    ///   submitting a form in that frame; a page that points an iframe at a file starts nothing,
    ///   and nothing is saved.
    ///
    /// - Parameters:
    ///   - isMainFrame: Whether the response is for the tab's own document.
    ///   - canShowMIMEType: WebKit's answer for the response's type.
    ///   - contentDisposition: The response's `Content-Disposition` header.
    ///   - userRequested: Whether the user activated the link or submitted
    ///     the form that loaded it.
    public static func decide(
        isMainFrame: Bool,
        canShowMIMEType: Bool,
        contentDisposition: String?,
        userRequested: Bool
    ) -> BrowserResponsePolicy {
        let attachment = isAttachment(contentDisposition)
        if isMainFrame {
            return attachment || !canShowMIMEType ? .download : .show
        }
        if canShowMIMEType && !attachment { return .show }
        return userRequested ? .download : .ignore
    }

    /// Whether a `Content-Disposition` value says `attachment` (RFC 6266:
    /// the disposition type is the first token, matched without regard to
    /// case, before any `;` parameters).
    public static func isAttachment(_ contentDisposition: String?) -> Bool {
        guard let value = contentDisposition else { return false }
        let type = value.split(separator: ";", maxSplits: 1, omittingEmptySubsequences: false).first ?? ""
        return type.trimmingCharacters(in: .whitespaces).lowercased() == "attachment"
    }
}

/// What the browser does with a navigation action before any response:
/// download it at once, let it load, or drop it, and whether the user asked
/// for a frame's load (so the response policy may save what it brings).
///
/// Pure, like `BrowserResponsePolicy`: `WebKitBrowserEngine`'s action
/// decision reads its answer, so every case is a unit test.
public struct BrowserActionPolicy: Equatable, Sendable {
    public enum Load: Equatable, Sendable {
        case allow
        case download
        /// Nothing loads and nothing is saved: a frame's `<a download>`
        /// with no real input behind it.
        case cancel
    }

    /// Whether the action loads, downloads or is dropped.
    public let load: Load
    /// Whether the action is a link the user activated, or a form the user
    /// submitted, in a frame (not the main frame) that WebKit did not
    /// already mark a download: its address is remembered so the response
    /// it brings may be saved. A frame's user-activation type alone is not
    /// enough, since a script's `anchor.click()` or `form.submit()` is
    /// reported the same way (see `decide`).
    public let isUserFrameRequest: Bool

    public init(load: Load, isUserFrameRequest: Bool) {
        self.load = load
        self.isUserFrameRequest = isUserFrameRequest
    }

    /// Whether a navigation type is one a user's activation is reported
    /// as: a link (`.linkActivated`), a form submission (`.formSubmitted`)
    /// or a form submitted again (`.formResubmitted`). WebKit reports a
    /// script's `anchor.click()` and `form.submit()` the same way, so the
    /// type is only half the evidence (see `decide`); a reload, a
    /// back/forward or `.other` (a page setting `src`) is never a user's
    /// activation.
    public static func isUserActivation(_ type: WKNavigationType) -> Bool {
        switch type {
        case .linkActivated, .formSubmitted, .formResubmitted: return true
        default: return false
        }
    }

    /// Decides one action.
    ///
    /// WebKit reports a script's `anchor.click()` as `.linkActivated`, a
    /// script's `form.submit()` as `.formSubmitted`, and a scripted click
    /// on an `<a download>` as `shouldPerformDownload`, just as it reports
    /// the user's; the user-gesture flag that tells them apart
    /// is SPI. So in a frame the evidence of the user is a real input in the
    /// page that no other frame activation has spent yet: one grant of
    /// `BrowserRecentUserInput`, spent by the action (`decide(...,
    /// consumeUserInput:)`).
    ///
    /// - An action WebKit marks `shouldPerformDownload` is a download in the
    ///   main frame or a new window, as before. In a frame it is a download
    ///   only when it spent a real input's grant; otherwise it is canceled,
    ///   so a frame's script cannot save a file by clicking an
    ///   `<a download>`.
    /// - A user activation (`isUserActivation`: a link activated or a form
    ///   submitted) in a frame that spent a real input's grant is allowed and
    ///   remembered as asked for (`BrowserUserFrameRequests`), so its
    ///   response is a download if it cannot be shown or is an attachment.
    ///   A server redirect of that load is asked about with the activation's
    ///   own action, the same navigation type in the same frame, possibly
    ///   seconds after the input when the server is slow, so a frame's user
    ///   activation that continues a click chain touched within the hop
    ///   window in that frame key (`continuesUserChain`, a minute:
    ///   `BrowserUserFrameRequests.hopWindow`) is remembered the same way.
    /// - Anything else is allowed, and a frame load that is neither (a page
    ///   setting `src`, a script's `anchor.click()` or `form.submit()` with
    ///   no input behind it)
    ///   is never remembered as asked for: its undisplayable response starts
    ///   nothing.
    ///
    /// - Parameters:
    ///   - isMainFrame: The target frame's `isMainFrame`, or nil when the
    ///     action has no target frame (a new window).
    ///   - isUserActivation: Whether the navigation type is a user's
    ///     activation (`isUserActivation(_:)`: a link or a form submission).
    ///   - shouldPerformDownload: WebKit's `shouldPerformDownload`.
    ///   - hadRecentUserInput: Whether the action spent a grant of a real,
    ///     delivered, unsynthesized mouse-up or key-down
    ///     (`BrowserRecentUserInput.consume()`).
    ///   - continuesUserChain: Whether the target frame's key holds a click
    ///     chain touched within the hop window, a minute
    ///     (`BrowserUserFrameRequests.hasChain(in:)`, `hopWindow`); an older
    ///     chain still waits for its response but continues nothing.
    public static func decide(
        isMainFrame: Bool?,
        isUserActivation: Bool,
        shouldPerformDownload: Bool,
        hadRecentUserInput: Bool,
        continuesUserChain: Bool
    ) -> BrowserActionPolicy {
        let inFrame = isMainFrame == false
        if shouldPerformDownload {
            let load: Load = inFrame && !hadRecentUserInput ? .cancel : .download
            return BrowserActionPolicy(load: load, isUserFrameRequest: false)
        }
        let isUsers = isUserActivation && (hadRecentUserInput || continuesUserChain)
        return BrowserActionPolicy(load: .allow, isUserFrameRequest: inFrame && isUsers)
    }

    /// Whether the action needs a real input's grant to be the user's: a
    /// frame's `<a download>`, or a frame's user activation (a link or a
    /// form submission) that does not continue a click chain (a hop needs none, and spends none, so the
    /// grant stays for the activation it belongs to). The main frame and a
    /// new window need none.
    public static func needsUserInput(
        isMainFrame: Bool?,
        isUserActivation: Bool,
        shouldPerformDownload: Bool,
        continuesUserChain: Bool
    ) -> Bool {
        guard isMainFrame == false else { return false }
        if shouldPerformDownload { return true }
        return isUserActivation && !continuesUserChain
    }

    /// Decides one action, spending one real input's grant
    /// (`consumeUserInput`, `BrowserRecentUserInput.consume()`) only when the
    /// action needs one (`needsUserInput`): one input makes one frame
    /// activation the user's.
    static func decide(
        isMainFrame: Bool?,
        isUserActivation: Bool,
        shouldPerformDownload: Bool,
        continuesUserChain: Bool,
        consumeUserInput: () -> Bool
    ) -> BrowserActionPolicy {
        let needs = needsUserInput(
            isMainFrame: isMainFrame, isUserActivation: isUserActivation,
            shouldPerformDownload: shouldPerformDownload, continuesUserChain: continuesUserChain)
        return decide(
            isMainFrame: isMainFrame, isUserActivation: isUserActivation,
            shouldPerformDownload: shouldPerformDownload,
            hadRecentUserInput: needs && consumeUserInput(),
            continuesUserChain: continuesUserChain)
    }
}

/// Which frame an action targets, from the public facts of its
/// `WKFrameInfo`: the frame's current document address (fragment dropped)
/// and its security origin. WebKit hands each decision a new `WKFrameInfo`
/// ("a transient, data-only object; it does not uniquely identify a frame
/// across multiple delegate method calls", WKFrameInfo.h), so the object
/// itself is no identity; two actions whose frames show the same document
/// from the same origin are taken to be in the same frame.
public struct BrowserFrameKey: Hashable, Sendable {
    public let documentURL: URL?
    public let originScheme: String
    public let originHost: String
    public let originPort: Int

    public init(documentURL: URL?, originScheme: String, originHost: String, originPort: Int) {
        self.documentURL = documentURL.map(BrowserUserFrameRequests.withoutFragment)
        self.originScheme = originScheme.lowercased()
        self.originHost = originHost.lowercased()
        self.originPort = originPort
    }

    /// Whether the key names one frame well enough to share a click's
    /// chain. A frame whose document is `about:blank` or `about:srcdoc`
    /// (or has no address) shows the same address as every sibling made the
    /// same way, so its key would join frames that are not one frame.
    var identifiesAFrame: Bool {
        guard let documentURL, let scheme = documentURL.scheme?.lowercased() else { return false }
        return scheme != "about"
    }
}

/// The frame navigations the user started, a link the user activated or a
/// form the user submitted (with its redirect hops), remembered from the
/// action decision until the response for that address arrives, so the
/// response policy can tell a clicked link or a submitted form in an iframe
/// from a page that pointed an iframe at a file. WebKit hands the response no trace of the
/// action that caused it (`WKNavigationResponse` has no frame, and
/// `mainFrameNavigation` is nil for a frame's load), so the address is the
/// join, and `WKFrameInfo` names no frame, so sibling iframes showing the
/// same document share one key (`BrowserFrameKey`).
///
/// Two lists of chains are kept, both by address without its fragment (a
/// `#fragment` never reaches the server): the **click chains**, and the
/// **unclicked chains** of loads in flight. Each is an ordered list of
/// addresses per frame key, a load and its redirect hops in the order they
/// came. Both forget a chain `window` seconds after it was last touched,
/// and both keep at most `limit` chains, the oldest going first (a chain
/// keeps at most `limit` addresses too).
///
/// The invariants, which every method keeps:
///
/// 1. **Only a click joins a chain, and a click is a real input's.** A
///    frame's user activation (`BrowserActionPolicy.isUserActivation`: a
///    `.linkActivated`, a `.formSubmitted` or a `.formResubmitted`; "click"
///    here covers a form submission too) is a click only when it spends the grant of
///    a real, delivered, unsynthesized mouse-up or key-down in the page that
///    no other frame activation has spent, at most ten seconds old
///    (`BrowserRecentUserInput`; `BrowserActionPolicy.decide`): a script's
///    `anchor.click()` is reported as `.linkActivated` too, and a script's
///    `form.submit()` as `.formSubmitted`, and with no input behind it
///    either is an unclicked load (3), never adopted. WebKit asks
///    the policy again for each server redirect, in any frame, with the
///    action that started the load (`DocumentLoader::willSendRequest` calls
///    `PolicyChecker::checkNavigationPolicy`, which reuses the loader's
///    `triggeringAction()`), so a clicked link's or submitted form's
///    redirect hop is itself the same user-activation type in the same
///    frame, long after the input when the server is slow; a user
///    activation in a frame key whose click chain
///    was touched within the hop window (`hasChain(in:)`, `hopWindow`, a
///    minute: a hop's policy check follows the previous hop's redirect
///    response, which a server sends as soon as it knows where to send the
///    browser, and `URLRequest`'s default timeout is 60 s) is taken as such
///    a hop and appended to that chain. A chain older than that still waits
///    for its response by address (2), but continues nothing, so a chain
///    whose load died (a network failure, a block, Stop) cannot make a later
///    script's `anchor.click()` or `form.submit()` in that frame pass for
///    the user's. A script's `anchor.click()` or `form.submit()` in that same frame while the click still
///    waits is appended too: it cannot be told from a hop, and like a
///    re-click it replaces the click's load. A click in a sibling with the
///    same key is appended to the same chain: the two cannot be told apart,
///    so a chain is an *ordered* list of addresses, each a click or a hop,
///    in the order they came. An `about:` frame keeps no chain to continue
///    (6), so its slow redirect hop counts as unclicked and saves nothing.
/// 2. **A response takes only what led to it.** `take(address)` removes the
///    chain's addresses up to and including `address` (the click and the
///    hops before it) and keeps every later one, in an unclicked chain as in
///    a click chain. So a redirect chain
///    `[X, X']` answered at `X'` is cleared; a click replaced by a re-click
///    in the same frame, `[X, Y]` answered at `Y`, is cleared; and sibling
///    clicks `[X, Y]` answered at `X` leave `Y` waiting for its own
///    response. Sibling clicks answered the other way round (`Y` first)
///    lose `X`: the order cannot tell them from a re-click, and the choice
///    errs toward saving nothing.
/// 3. **An unclicked load is never adopted, and never passes for a click.**
///    A frame action that is not a click (a page setting `src`, a reload, an
///    ad rotation, a redirect hop of such a load) is appended to its frame
///    key's unclicked chain, and `take` consumes a waiting unclicked
///    address of the response's, with the addresses before it in its chain
///    (the load's earlier hops), answering "not the user's", before it
///    looks at the click chains. So an unclicked `X` redirected to `X'`
///    and answered at `X'` leaves no `X` behind to swallow a later click's
///    response at `X`. So an unclicked load of `X` that
///    started before a click to `X` and answers first saves nothing, and
///    the click's own response is then still matched. When both are in
///    flight and the click's response happens to arrive first, it is the
///    one taken as the unclicked load's, and is not saved (the same frame's
///    click replaces the unclicked load, whose response then never comes,
///    so nothing is saved; a sibling's unclicked response that does come is
///    then taken as the click's, a response at the address the user
///    clicked).
/// 4. **An unclicked load of a chain address drops the whole chain**, in
///    whatever frame it runs: its response would arrive at an address a
///    click is waiting for. A load to any other address drops no chain, so
///    a sibling iframe with the same key reloading or rotating never wipes
///    the other frame's click.
/// 5. **A same-document `#fragment` is nothing.** A click to, or a script
///    setting `location.hash` to, a fragment of the frame's own document
///    brings no response: it is not remembered and drops nothing.
/// 6. **`about:` frames never share a chain.** A frame whose key does not
///    identify one frame (`about:blank`, `about:srcdoc`, no address) starts
///    a chain of its own with each click or unclicked load, joined by
///    nothing (so an unclicked hop there leaves its earlier address until
///    the window, erring toward saving nothing).
/// 7. **A chain never outlives its page.** When the main frame starts a
///    new navigation or reloads, and again when that navigation commits,
///    every chain, clicked or not, is dropped (`clear()`, called by
///    `WebKitBrowserEngine`), and so is every unspent input grant: no frame of the page
///    left behind can answer, and nothing it clicked speaks for the next
///    page.
/// 8. **The window bounds memory, not safety.** The safety comes from 1–4
///    and 7, and a chain continues a click (1) only within the hop window;
///    the window (ten minutes by default, long enough for a slow server
///    such as a generated export to send its headers, since WebKit gives no
///    public signal that a frame's load has ended and documents no bound on
///    a load's wait for headers) and `limit` only bound how long an abandoned
///    click or a canceled unclicked load is remembered. A canceled unclicked
///    load of `X` (and any hop of it) left waiting makes a later click's
///    response at `X` within the window answer "not the user's", again erring toward saving
///    nothing.
@MainActor
final class BrowserUserFrameRequests {
    private struct Chain {
        let frame: BrowserFrameKey?
        var urls: [URL]
        var lastActivity: TimeInterval
    }

    /// Click chains (invariant 1).
    private var pending: [Chain] = []
    /// Unclicked chains: each frame key's loads nobody clicked and their
    /// redirect hops (invariant 3).
    private var unclicked: [Chain] = []
    /// Enough for any burst of clicks, and for any redirect chain (WebKit
    /// itself gives up after 20 hops); the oldest goes first.
    private let limit = 16
    /// How long a chain, clicked or not, waits for its response after its
    /// last load or hop: ten minutes by default, for a server that takes
    /// minutes to answer. It bounds memory only.
    let window: TimeInterval
    /// How long after a click chain's last load or hop a user activation
    /// (`BrowserActionPolicy.isUserActivation`) in its frame key still continues it (invariant 1): a minute by
    /// default.
    let hopWindow: TimeInterval
    private let now: () -> TimeInterval

    /// - Parameters:
    ///   - window: Seconds a chain, clicked or not, lives after its last
    ///     load or hop.
    ///   - hopWindow: Seconds after its last load or hop a click chain is
    ///     still continued by a user activation in its frame key.
    ///   - now: The monotonic clock (`ProcessInfo.systemUptime`), a seam for
    ///     the tests: a step of the wall clock neither ages nor revives a
    ///     chain.
    init(
        window: TimeInterval = defaultWindow, hopWindow: TimeInterval = defaultHopWindow,
        now: @escaping () -> TimeInterval = BrowserRecentUserInput.uptime
    ) {
        self.window = window
        self.hopWindow = min(hopWindow, window)
        self.now = now
    }

    /// Ten minutes: a slow server's headers still match; `limit` bounds
    /// what abandoned clicks cost in that time.
    nonisolated static let defaultWindow: TimeInterval = 600

    /// One minute: a redirect hop's policy check follows the previous
    /// request's redirect response, and a request waits at most
    /// `URLRequest`'s default 60 s timeout for a response.
    nonisolated static let defaultHopWindow: TimeInterval = 60

    /// Drops every chain, clicked or not: the main frame started a new
    /// navigation or reloaded, so no frame of the page it leaves can answer
    /// (invariant 7).
    func clear() {
        pending.removeAll()
        unclicked.removeAll()
    }

    /// `url` with its fragment dropped, the form every address is kept and
    /// compared in.
    nonisolated static func withoutFragment(_ url: URL) -> URL {
        guard url.fragment != nil, var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return url
        }
        parts.fragment = nil
        return parts.url ?? url
    }

    /// Remembers that the user activated a link to `url`, or submitted a
    /// form to it, in the frame `frame` (nil when the frame is unknown: such
    /// a click joins no chain). A redirect hop of a click or a submission
    /// arrives here too, as a click in the same frame, and is appended to
    /// that frame key's chain (invariant 1).
    /// Returns whether it was remembered: a fragment of the frame's own
    /// document is not (invariant 5).
    @discardableResult
    func note(_ url: URL, frame: BrowserFrameKey? = nil) -> Bool {
        let moment = now()
        dropExpired(moment)
        if Self.isSameDocument(url, in: frame) { return false }
        append(Self.withoutFragment(url), frame: frame, to: &pending, at: moment)
        return true
    }

    /// Appends `address` to `frame`'s chain in `chains` (a key that does not
    /// identify one frame, or none, starts a chain of its own: invariant 6),
    /// keeping `limit` addresses per chain and `limit` chains.
    private func append(_ address: URL, frame: BrowserFrameKey?, to chains: inout [Chain], at moment: TimeInterval) {
        if let frame, frame.identifiesAFrame,
           let index = chains.lastIndex(where: { $0.frame == frame }) {
            if !chains[index].urls.contains(address) { chains[index].urls.append(address) }
            if chains[index].urls.count > limit {
                chains[index].urls.removeFirst(chains[index].urls.count - limit)
            }
            chains[index].lastActivity = moment
            return
        }
        chains.append(Chain(frame: frame, urls: [address], lastActivity: moment))
        if chains.count > limit { chains.removeFirst(chains.count - limit) }
    }

    /// Takes `address` from the first chain in `chains` that holds it, with
    /// the addresses before it, keeping later ones (invariant 2). Returns
    /// whether a chain held it.
    private static func take(_ address: URL, from chains: inout [Chain]) -> Bool {
        guard let index = chains.firstIndex(where: { $0.urls.contains(address) }),
              let position = chains[index].urls.firstIndex(of: address) else { return false }
        chains[index].urls.removeFirst(position + 1)
        if chains[index].urls.isEmpty { chains.remove(at: index) }
        return true
    }

    /// A frame action the user did not activate, to `url` in `frame`: never
    /// adopted. It is appended to `frame`'s unclicked chain, from which its
    /// response will take it and its earlier hops (invariant 3), and it drops every chain
    /// that holds its address, in any frame, `about:` frames and frameless
    /// clicks included (invariant 4). A load to any other address drops no
    /// chain. A `#fragment` of the frame's own document is a same-document
    /// navigation that brings no response: it is neither remembered nor
    /// drops anything (invariant 5). Returns whether a chain was dropped.
    @discardableResult
    func noteFrameAction(_ url: URL, frame: BrowserFrameKey) -> Bool {
        let moment = now()
        dropExpired(moment)
        guard !Self.isSameDocument(url, in: frame) else { return false }
        let address = Self.withoutFragment(url)
        // Remembered even when it drops a chain: a click to this address
        // made after it must not take its response either.
        append(address, frame: frame, to: &unclicked, at: moment)
        let before = pending.count
        pending.removeAll { $0.urls.contains(address) }
        return pending.count != before
    }

    /// Whether the frame key `frame` holds a click chain touched within the
    /// hop window: a user activation there with no input grant is that
    /// click's redirect hop (invariant 1). A chain older than that still
    /// waits for its response by address, but continues nothing. A key that
    /// does not identify one frame (`about:`, invariant 6) never does.
    func hasChain(in frame: BrowserFrameKey) -> Bool {
        let moment = now()
        dropExpired(moment)
        guard frame.identifiesAFrame else { return false }
        return pending.contains { $0.frame == frame && moment - $0.lastActivity <= hopWindow }
    }

    /// Whether a response for `url` is one the user asked for. The first
    /// unclicked chain holding the address is consumed first, up to and
    /// including it, and answers no (invariant 3); otherwise the first click
    /// chain holding the address answers yes and loses that address and the
    /// ones before it, keeping later ones (invariant 2).
    func take(_ url: URL?) -> Bool {
        dropExpired(now())
        guard let url else { return false }
        let address = Self.withoutFragment(url)
        if Self.take(address, from: &unclicked) { return false }
        return Self.take(address, from: &pending)
    }

    /// Whether `url` is a `#fragment` of `frame`'s own document: a
    /// same-document navigation, which brings no response and replaces no
    /// load.
    private static func isSameDocument(_ url: URL, in frame: BrowserFrameKey?) -> Bool {
        guard url.fragment != nil, let document = frame?.documentURL else { return false }
        return document == withoutFragment(url)
    }

    private func dropExpired(_ moment: TimeInterval) {
        pending.removeAll { moment - $0.lastActivity > window }
        unclicked.removeAll { moment - $0.lastActivity > window }
    }
}
