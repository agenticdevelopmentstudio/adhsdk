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
    ///   download if it cannot be shown or is an attachment.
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
/// and its security origin. WebKit hands each decision a new `WKFrameInfo`,
/// so the object itself is no identity; two actions whose frames show the
/// same document from the same origin are taken to be in the same frame.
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
}

/// The frame navigations the user started by activating a link, remembered
/// from the action decision until the response for that address arrives, so
/// the response policy can tell a clicked link in an iframe from a page that
/// pointed an iframe at a file. WebKit hands the response no trace of the
/// action that caused it, so the address is the join.
///
/// The address the user clicked is not always the address that answers: a
/// `#fragment` never reaches the server, and a link to a download page may
/// be redirected to a CDN. So addresses are compared without their
/// fragment, and each click is a chain: while it waits for its response, a
/// later frame action in the same frame (`BrowserFrameKey`) that is not
/// itself a click is taken as a redirect hop and its address joins the
/// chain. WebKit may report a server redirect's action as `.linkActivated`
/// or as `.other`; the first starts a chain of its own, the second extends
/// this one, and either way the final address is found. A frame load in
/// another frame is never adopted, so a page that points an iframe at a
/// file still saves nothing. Any address of a chain answers one response
/// and the whole chain goes with it: one click answers one response.
@MainActor
final class BrowserUserFrameRequests {
    private struct Chain {
        let frame: BrowserFrameKey?
        var urls: [URL]
    }

    private var pending: [Chain] = []
    /// Enough for any burst of clicks, and for any redirect chain (WebKit
    /// itself gives up after 20 hops); the oldest goes first.
    private let limit = 16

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
    /// `frame` (nil when the frame is unknown: such a click adopts no hops).
    func note(_ url: URL, frame: BrowserFrameKey? = nil) {
        pending.append(Chain(frame: frame, urls: [Self.withoutFragment(url)]))
        if pending.count > limit { pending.removeFirst(pending.count - limit) }
    }

    /// A frame action the user did not activate, to `url` in `frame`: when a
    /// click in that same frame still waits for its response, `url` is a
    /// redirect hop of it and joins its chain (the newest such click).
    /// Returns whether it was adopted.
    @discardableResult
    func noteFrameAction(_ url: URL, frame: BrowserFrameKey) -> Bool {
        guard let index = pending.lastIndex(where: { $0.frame == frame }) else { return false }
        let address = Self.withoutFragment(url)
        guard !pending[index].urls.contains(address) else { return true }
        pending[index].urls.append(address)
        if pending[index].urls.count > limit {
            pending[index].urls.removeFirst(pending[index].urls.count - limit)
        }
        return true
    }

    /// Whether a response for `url` is one the user asked for, forgetting
    /// its whole chain: one click answers one response.
    func take(_ url: URL?) -> Bool {
        guard let url else { return false }
        let address = Self.withoutFragment(url)
        guard let index = pending.firstIndex(where: { $0.urls.contains(address) }) else { return false }
        pending.remove(at: index)
        return true
    }
}
