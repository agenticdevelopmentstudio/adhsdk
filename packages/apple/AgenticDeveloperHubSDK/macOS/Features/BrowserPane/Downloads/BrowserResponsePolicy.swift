//
//  BrowserResponsePolicy.swift
//  AgenticDeveloperHubSDK
//

import Foundation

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
    ///   download only when the user asked for it, by activating a link in
    ///   that frame; a page that points an iframe at a file starts nothing,
    ///   and nothing is saved.
    ///
    /// - Parameters:
    ///   - isMainFrame: Whether the response is for the tab's own document.
    ///   - canShowMIMEType: WebKit's answer for the response's type.
    ///   - contentDisposition: The response's `Content-Disposition` header.
    ///   - userRequested: Whether the user activated the link that loaded it.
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
/// download it at once, or let it load, and whether the user asked for a
/// frame's load (so the response policy may save what it brings).
///
/// Pure, like `BrowserResponsePolicy`: `WebKitBrowserEngine`'s action
/// decision reads its answer, so every case is a unit test.
public struct BrowserActionPolicy: Equatable, Sendable {
    public enum Load: Equatable, Sendable {
        case allow
        case download
    }

    /// Whether the action loads or downloads.
    public let load: Load
    /// Whether the action is a link the user activated in a frame (not the
    /// main frame) that WebKit did not already mark a download: its address
    /// is remembered so the response it brings may be saved.
    public let isUserFrameRequest: Bool

    public init(load: Load, isUserFrameRequest: Bool) {
        self.load = load
        self.isUserFrameRequest = isUserFrameRequest
    }

    /// Decides one action.
    ///
    /// - An action WebKit marks `shouldPerformDownload` (a clicked
    ///   `<a download>`, in the main frame or in any frame) is a download.
    /// - A link the user activated in a frame is allowed and remembered as
    ///   asked for (`BrowserUserFrameRequests`), so its response is a
    ///   download if it cannot be shown or is an attachment. A server
    ///   redirect of that load is asked about with the click's own action,
    ///   so it is `.linkActivated` too and is remembered the same way.
    /// - Anything else is allowed, and a frame load nobody clicked is not
    ///   remembered: its undisplayable response starts nothing.
    ///
    /// - Parameters:
    ///   - isMainFrame: The target frame's `isMainFrame`, or nil when the
    ///     action has no target frame (a new window).
    ///   - isLinkActivated: Whether the navigation type is `.linkActivated`.
    ///   - shouldPerformDownload: WebKit's `shouldPerformDownload`.
    public static func decide(
        isMainFrame: Bool?,
        isLinkActivated: Bool,
        shouldPerformDownload: Bool
    ) -> BrowserActionPolicy {
        if shouldPerformDownload {
            return BrowserActionPolicy(load: .download, isUserFrameRequest: false)
        }
        let inFrame = isMainFrame == false
        return BrowserActionPolicy(load: .allow, isUserFrameRequest: inFrame && isLinkActivated)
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

/// The frame navigations the user started by activating a link, remembered
/// from the action decision until the response for that address arrives, so
/// the response policy can tell a clicked link in an iframe from a page that
/// pointed an iframe at a file. WebKit hands the response no trace of the
/// action that caused it (`WKNavigationResponse` has no frame, and
/// `mainFrameNavigation` is nil for a frame's load), so the address is the
/// join.
///
/// The address the user clicked is not always the address that answers: a
/// `#fragment` never reaches the server, and a link to a download page may
/// be redirected to a CDN. So addresses are compared without their
/// fragment, and a click is a chain of addresses. **Only a click joins a
/// chain**: WebKit asks the policy again for each server redirect, in any
/// frame, with the action that started the load (`DocumentLoader::
/// willSendRequest` calls `PolicyChecker::checkNavigationPolicy`, which
/// reuses the loader's `triggeringAction()`), so a clicked link's redirect
/// hop is itself `.linkActivated` in the same frame, and joins the chain the
/// click in that frame started. A frame action that is not a click is never
/// adopted. It drops a chain only when its own address (without its
/// fragment) is one of that chain's addresses, in whatever frame it runs:
/// its response would arrive at an address the click is waiting for, and
/// would otherwise be taken as the click's. Any other non-click load leaves
/// every chain alone, so an unrelated reload or ad rotation in a sibling
/// iframe that shows the same document (`WKFrameInfo` names no frame, so
/// the two have one key) never drops the other frame's click.
///
/// So that nothing the user did not ask for is ever saved:
/// - a click to a `#fragment` of the frame's own document is a
///   same-document navigation, which brings no response, so it is not
///   remembered at all;
/// - a chain expires `window` seconds after its last click or hop. The
///   safety comes from "only a click joins", so the window only bounds how
///   long an abandoned click is remembered (with `limit`); it is long enough
///   for a slow server, such as a generated export, to send its headers,
///   because WebKit gives no public signal that a frame's load has ended
///   (`WKNavigationDelegate` reports the main frame's navigations only, and
///   `WKFrameInfo` names no frame) and puts no bound of its own on a load's
///   wait for headers;
/// - a frame whose key does not identify one frame (`about:blank`,
///   `about:srcdoc`) never shares a chain: each of its clicks is a chain of
///   its own, joined by nothing;
/// - a click in a sibling with the same key joins the same chain, so a
///   chain is ordered, and a response takes only the chain's addresses up
///   to and including its own (the click and the hops that led to it),
///   keeping later ones: a redirect chain answered at its last hop, or a
///   re-click in the same frame answered at the later address, is cleared,
///   while a sibling's later click waits for its own response.
///
/// A click the frame's later load replaced, whose response never comes, is
/// not dropped by that load (its address differs); it waits out the window
/// or the limit, and answers only a response at one of its own addresses,
/// which only another click or a hop of it could bring, since a non-click
/// load of such an address drops it first.
@MainActor
final class BrowserUserFrameRequests {
    private struct Chain {
        let frame: BrowserFrameKey?
        var urls: [URL]
        var lastActivity: Date
    }

    private var pending: [Chain] = []
    /// Enough for any burst of clicks, and for any redirect chain (WebKit
    /// itself gives up after 20 hops); the oldest goes first.
    private let limit = 16
    /// How long a click waits for its response after its last click or hop:
    /// ten minutes by default, for a server that takes minutes to answer.
    let window: TimeInterval
    private let now: () -> Date

    /// - Parameters:
    ///   - window: Seconds a chain lives after its last click or hop.
    ///   - now: The clock, a seam for the tests.
    init(window: TimeInterval = defaultWindow, now: @escaping () -> Date = Date.init) {
        self.window = window
        self.now = now
    }

    /// Ten minutes: a slow server's headers still match; `limit` bounds
    /// what abandoned clicks cost in that time.
    nonisolated static let defaultWindow: TimeInterval = 600

    /// `url` with its fragment dropped, the form every address is kept and
    /// compared in.
    nonisolated static func withoutFragment(_ url: URL) -> URL {
        guard url.fragment != nil, var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return url
        }
        parts.fragment = nil
        return parts.url ?? url
    }

    /// Remembers that the user activated a link to `url` in the frame
    /// `frame` (nil when the frame is unknown: such a click joins no chain).
    /// A redirect hop of a click arrives here too, as a click in the same
    /// frame, and joins that frame's chain. Returns whether it was
    /// remembered: a fragment of the frame's own document is not.
    @discardableResult
    func note(_ url: URL, frame: BrowserFrameKey? = nil) -> Bool {
        let moment = now()
        dropExpired(moment)
        let address = Self.withoutFragment(url)
        if Self.isSameDocument(url, in: frame) { return false }
        if let frame, frame.identifiesAFrame,
           let index = pending.lastIndex(where: { $0.frame == frame }) {
            if !pending[index].urls.contains(address) { pending[index].urls.append(address) }
            if pending[index].urls.count > limit {
                pending[index].urls.removeFirst(pending[index].urls.count - limit)
            }
            pending[index].lastActivity = moment
            return true
        }
        pending.append(Chain(frame: frame, urls: [address], lastActivity: moment))
        if pending.count > limit { pending.removeFirst(pending.count - limit) }
        return true
    }

    /// A frame action the user did not activate, to `url` in `frame`: never
    /// adopted. It drops every chain that holds its address (compared
    /// without the fragment), in any frame, `about:` frames and frameless
    /// clicks included, because its response would come back at that
    /// address and `take` would match it as the click's. A load to any
    /// other address drops nothing, so a sibling iframe with the same key
    /// reloading or rotating never wipes the other frame's click. A
    /// `#fragment` of the frame's own document (a script setting
    /// `location.hash`) is a same-document navigation that brings no
    /// response, so it drops nothing either. Returns whether a chain was
    /// dropped.
    @discardableResult
    func noteFrameAction(_ url: URL, frame: BrowserFrameKey) -> Bool {
        dropExpired(now())
        guard !Self.isSameDocument(url, in: frame) else { return false }
        let address = Self.withoutFragment(url)
        let before = pending.count
        pending.removeAll { $0.urls.contains(address) }
        return pending.count != before
    }

    /// Whether a response for `url` is one the user asked for: the first
    /// chain holding the address answers yes and loses that address and the
    /// ones before it, keeping later ones.
    func take(_ url: URL?) -> Bool {
        dropExpired(now())
        guard let url else { return false }
        let address = Self.withoutFragment(url)
        guard let index = pending.firstIndex(where: { $0.urls.contains(address) }),
              let position = pending[index].urls.firstIndex(of: address) else { return false }
        pending[index].urls.removeFirst(position + 1)
        if pending[index].urls.isEmpty { pending.remove(at: index) }
        return true
    }

    /// Whether `url` is a `#fragment` of `frame`'s own document: a
    /// same-document navigation, which brings no response and replaces no
    /// load.
    private static func isSameDocument(_ url: URL, in frame: BrowserFrameKey?) -> Bool {
        guard url.fragment != nil, let document = frame?.documentURL else { return false }
        return document == withoutFragment(url)
    }

    private func dropExpired(_ moment: Date) {
        pending.removeAll { moment.timeIntervalSince($0.lastActivity) > window }
    }
}
