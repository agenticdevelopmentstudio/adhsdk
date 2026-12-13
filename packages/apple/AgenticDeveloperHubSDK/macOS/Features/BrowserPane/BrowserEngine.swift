//
//  BrowserEngine.swift
//  AgenticDeveloperHubSDK
//

import AppKit
import Combine
import WebKit
import AgenticDeveloperHubSDKCore

/// Which JavaScript world a call runs in.
///
/// `automation` is the isolated world the snapshot runtime lives in, out of
/// the page's reach; `page` is the page's own world, for evaluating the
/// page's JavaScript as the page sees it. See `BrowserSnapshotRuntime`.
public enum BrowserScriptWorld: Sendable {
    case automation
    case page
}

/// What a model needs from a page to drive it, whatever engine renders it.
///
/// `BrowserAutomation` is written against this and nothing else, so a tool
/// call drives a Safari pane and a Chrome pane the same way: same snapshot
/// runtime, same refs, same deltas. Only the engine underneath differs
/// (`manage-complexity-through-boundaries`).
@MainActor
public protocol BrowserPageDriver: AnyObject {
    /// The page's address; `nil` before anything has loaded.
    var url: URL? { get }
    /// The page's title; `nil` or empty while it has none.
    var title: String? { get }
    var isLoading: Bool { get }
    /// `true` when a load starts, `false` when it stops, each time.
    var loadingChanges: AnyPublisher<Bool, Never> { get }
    /// The sentence for each main-frame navigation the engine refused, as
    /// the pane shows it. A refused navigation leaves the page where it was.
    var navigationRefusals: AnyPublisher<String, Never> { get }
    /// The view that shows the page; its window is the pane's window.
    var view: NSView { get }
    /// The visible viewport, in CSS pixels.
    var viewportSize: CGSize { get }

    func load(_ url: URL)
    func goBack()
    func goForward()

    /// Installs `BrowserSnapshotRuntime.source` into the automation world.
    /// Idempotent: the script itself returns early when present.
    func installAutomationRuntime() async throws

    /// Runs `body` as the body of an async function whose parameters are
    /// `arguments`' keys bound to its values, and returns what it resolves
    /// to, JSON-shaped (`nil` for `undefined`). A thrown exception comes back
    /// as an error whose message is the exception's.
    func callAsyncFunction(body: String, arguments: [String: Any], world: BrowserScriptWorld) async throws -> Any?

    /// The viewport, or `cssRect` of it, as rendered.
    func snapshot(cssRect: CGRect?) async throws -> CGImage

    /// A real mouse click at a viewport point, in CSS pixels.
    func nativeClick(atViewportX viewportX: Double, viewportY: Double) async throws

    /// This page's back/forward list as `browser_history` lists it under
    /// Current tab only: the current page, then the back list nearest
    /// first, then the forward list nearest first. Read on the main actor.
    var backForwardVisits: [BrowserVisitLine] { get }
}

extension BrowserPageDriver {
    /// An engine that refuses nothing never sends.
    public var navigationRefusals: AnyPublisher<String, Never> { Empty().eraseToAnyPublisher() }

    /// An engine that cannot read its own back/forward list offers the one
    /// entry it does know, the page it is showing, rather than a list it
    /// would have to invent.
    public var backForwardVisits: [BrowserVisitLine] {
        guard let url else { return [] }
        return [BrowserVisitLine(title: title ?? "", url: url.absoluteString, when: nil)]
    }
}

/// What an engine tells the pane that hosts it. The pane owns everything an
/// engine does not have to know about — the address bar, history, the state
/// store, which window to ask a question on.
@MainActor
public protocol BrowserEngineDelegate: AnyObject {
    func browserEngineTitleDidChange(_ engine: BrowserEngine)
    func browserEngineAddressDidChange(_ engine: BrowserEngine)
    /// `canGoBack` or `canGoForward` changed.
    func browserEngineHistoryDidChange(_ engine: BrowserEngine)
    func browserEngineDidStartNavigation(_ engine: BrowserEngine)
    func browserEngineDidCommitNavigation(_ engine: BrowserEngine)
    func browserEngineDidFinishNavigation(_ engine: BrowserEngine)
    /// The privacy words a document at `url` is to be drawn through, asked
    /// before the main frame's document there starts, so the engine can put
    /// them in without reloading it. `nil` draws it as it is. Required, with
    /// no default: a host that answered nothing would leave every new page
    /// drawn through the last page's words until its commit reloaded it.
    func browserEngine(_ engine: BrowserEngine, pageWordFilterFor url: URL?) -> TextSubstitutionFilter?
    /// A JavaScript dialog the engine has already dismissed.
    func browserEngine(_ engine: BrowserEngine, didRaise dialog: BrowserDialog)
    /// Where to save a download; `nil` refuses it.
    func browserEngine(_ engine: BrowserEngine, destinationForDownloadNamed name: String) async -> URL?
    /// Whether `host` may use `device` ("camera", "microphone", …). `nil`
    /// leaves the answer to the engine's own default.
    func browserEngine(_ engine: BrowserEngine, allowsMediaCaptureFor host: String, device: String) async -> Bool?
    /// A navigation failed for a reason other than being replaced by the next.
    func browserEngine(_ engine: BrowserEngine, didFailNavigationWith error: Error)
    /// A download started, finished or failed (`event` is "start", "finish"
    /// or "fail"), from `host`.
    func browserEngine(_ engine: BrowserEngine, download event: String, host: String)
    /// The page opened a window — a `target="_blank"` link, a `window.open()`
    /// — and `popup` is the engine already showing it, tied to the opener so
    /// `window.opener` works (a sign-in or 2FA window posts its answer back
    /// through it). The host puts it in a tab and becomes its delegate, and
    /// answers `true`; `false` refuses it, and the engine tears it down.
    func browserEngine(_ engine: BrowserEngine, didOpenPopup popup: BrowserEngine) -> Bool
    /// The person asked for `url` in a new tab or window (a link's context
    /// menu, a middle- or Command-click) and the engine made nothing for it.
    /// The host opens it as a tab of its own, behind the front one when
    /// `inBackground`, and answers `true`; `false` drops it.
    func browserEngine(_ engine: BrowserEngine, didRequestTabFor url: URL, inBackground: Bool) -> Bool
    /// The page closed its own window (`window.close()`); the engine has
    /// stopped. The host lets a popup's engine go; any other page's close is
    /// the host's to ignore (`BrowserEngine.isClosedByPage` says whether the
    /// engine is still usable then).
    func browserEngineDidRequestClose(_ engine: BrowserEngine)
    /// The page asked to go to `url`, which this engine cannot show (a web
    /// extension's page from a web page's engine, or the other way round:
    /// `extensionPageScope`); the engine cancelled it. The host loads `url`
    /// in the same tab on an engine that can, and answers `true`.
    func browserEngine(_ engine: BrowserEngine, needsEngineFor url: URL) -> Bool
    /// The engine produced a download (`transfer`). The host hands it to the
    /// download manager, which owns it from then on, apart from the tab and
    /// the engine, and answers `true`; `false` and the engine stops it.
    func browserEngine(_ engine: BrowserEngine, didStartDownload transfer: BrowserDownloadTransfer) -> Bool
}

extension BrowserEngineDelegate {
    public func browserEngine(_ engine: BrowserEngine, didFailNavigationWith error: Error) {}
    public func browserEngine(_ engine: BrowserEngine, download event: String, host: String) {}
    public func browserEngine(_ engine: BrowserEngine, didOpenPopup popup: BrowserEngine) -> Bool { false }
    public func browserEngine(_ engine: BrowserEngine, didRequestTabFor url: URL, inBackground: Bool) -> Bool {
        false
    }
    public func browserEngineDidRequestClose(_ engine: BrowserEngine) {}
    public func browserEngine(_ engine: BrowserEngine, needsEngineFor url: URL) -> Bool { false }
}

/// A browser engine under a pane: WebKit for Safari, Chromium for Chrome.
///
/// An engine reads the browser settings it is given and follows them live
/// on its own, since which settings it can honour, and when, is a fact about
/// the engine; the pane never has to know.
@MainActor
public protocol BrowserEngine: BrowserPageDriver {
    var delegate: BrowserEngineDelegate? { get set }
    var canGoBack: Bool { get }
    var canGoForward: Bool { get }
    /// What the page wrote to `console.*` since the last navigation.
    var consoleLog: BrowserConsoleLog { get }
    func reload()
    func stopLoading()
    /// Stops the page, cancels its transfers and lets go of every callback;
    /// the engine is not used again.
    func teardown()

    /// The privacy words the page is drawn through (Agent Privacy): each real
    /// word in the page's text shown as its stand-in. `nil` draws the page as
    /// it is.
    var pageWordFilter: TextSubstitutionFilter? { get }
    /// Draws every document from now on through `filter` and reloads the
    /// page showing, so a change — on, off or new words — applies to it at
    /// once. Setting the filter already in place does nothing. The pane calls
    /// it when the words change and when a navigation commits, never on an
    /// address change alone: a same-document change (`pushState`) keeps its
    /// document, and a reload under a provisional navigation would cancel it.
    func setPageWordFilter(_ filter: TextSubstitutionFilter?)

    // MARK: Session privacy

    /// What the page's user input passes through (Session Privacy, spec
    /// section 5). The pane computes it from its settings and pause state and
    /// sets it whole; the engine only enforces it.
    var inputGate: BrowserInputGate { get set }
    /// Told about every input the gate decided: channel, event name, whether
    /// it was delivered, whether the agent sent it, and a detail.
    var onInputDecision: ((BrowserInputChannel, String, Bool, Bool, String) -> Void)? { get set }
    /// Whether the page is being told it is focused and visible whatever the
    /// window really is (`BrowserActivationShield`).
    var isActivationShieldActive: Bool { get }
    /// Raises or lowers the activation shield, on the page showing now and
    /// every page after it.
    func setActivationShieldActive(_ active: Bool)
    /// Draws every image as a crossed-out eye (`BrowserHiddenImages`), on the
    /// page showing now and every page after it, in every frame of each, and
    /// turned off puts every frame's images back. Every engine implements
    /// it: there is no default, so an engine cannot ignore the setting while
    /// the pane's privacy strip says images are hidden.
    func setHidesImages(_ hides: Bool)
    /// Puts the cookie policy the pane decided on the engine's store. The pane
    /// decides because only it knows whether the store is shared.
    func applyCookiePolicy(acceptsCookies: Bool)
    /// A load waiting for the Third-Party Content rules to land, so a rebuild
    /// carries where the pane was going; `nil` when none is held.
    var heldLoadURL: URL? { get }

    // MARK: Hosting

    /// The window the page lives in when it is not the pane's own: a Chrome
    /// pane's page is in a child window kept over the pane, so focus and
    /// events are that window's. `nil` when the page is in the pane's window.
    var pageWindow: NSWindow? { get }
    /// Whether the engine draws a toolbar of its own (Chrome's, with the
    /// extension actions on it), so the pane's navigation bar steps aside.
    var providesOwnToolbar: Bool { get }
    /// Focuses the engine's own address bar, ready to type in; only an
    /// engine that `providesOwnToolbar` has one.
    func focusOwnAddressBar()
    /// Whether a page's `window.close()` has already destroyed the page, so
    /// a host that ignores the close must put a new engine in its place.
    /// WebKit only stops the page, which stays usable; Chromium closes it.
    var isClosedByPage: Bool { get }
    /// The base address of the web extension whose pages this engine was
    /// built to show (`BrowserEngineConfiguration.extensionPageURL`), `nil`
    /// for a web page's. WebKit loads an extension's pages only in a web view
    /// made from that extension's configuration and refuses every other
    /// address there, so a tab moving between the two needs a new engine.
    var extensionPageScope: URL? { get }
}

extension BrowserEngine {
    public var extensionPageScope: URL? { nil }
    public var pageWindow: NSWindow? { nil }
    public var providesOwnToolbar: Bool { false }
    public func focusOwnAddressBar() {}
    public var isClosedByPage: Bool { false }
}

/// The storage jar a pane's engine is built on, resolved once by the pane.
///
/// The jar is engine-neutral: a WebKit engine reads `webKitDataStore`, a
/// Chromium engine reads `jar` and `jarID` and keeps the session in its own
/// on-disk directory named by the id, so the same jar setting isolates a
/// Safari pane and a Chrome pane alike.
public struct BrowserResolvedJar {
    /// `nil` for private browsing, which is no jar at all; `.global` for a
    /// pane with no jar registry.
    public let jar: BrowserStorageJar?
    /// The `browser_jars` row, for a worktree or pane jar.
    public let jarID: UUID?
    /// Why the worktree or pane jar asked for could not be made; the store is
    /// then a non-persistent one of the pane's own.
    public let fallbackReason: String?
    /// The in-memory session every tab of an ephemeral pane shares, for an
    /// engine that keeps its session somewhere other than `webKitDataStore`
    /// (Chromium). `nil` when the jar is not ephemeral.
    public let ephemeralSession: BrowserEphemeralSession?
    private let makeWebKitDataStore: @MainActor () -> WKWebsiteDataStore

    public init(
        webKitDataStore: @autoclosure @escaping @MainActor () -> WKWebsiteDataStore,
        jar: BrowserStorageJar?, jarID: UUID?, fallbackReason: String? = nil,
        ephemeralSession: BrowserEphemeralSession? = nil
    ) {
        self.makeWebKitDataStore = webKitDataStore
        self.jar = jar
        self.jarID = jarID
        self.fallbackReason = fallbackReason
        self.ephemeralSession = ephemeralSession
    }

    /// The WebKit store for this jar, made when asked for: a Chrome pane
    /// never asks, so never makes a WebKit store it does not use.
    @MainActor public var webKitDataStore: WKWebsiteDataStore { makeWebKitDataStore() }

    /// Whether the jar asked for was replaced by a non-persistent store.
    public var isFallback: Bool { fallbackReason != nil }

    /// Whether this pane alone uses the store, so a policy set on it changes
    /// no other pane.
    public var isOwnedByPane: Bool { jar == nil || jar == .pane || isFallback }

    /// Whether the store lives only as long as the pane: private browsing,
    /// or a jar that failed closed.
    public var isEphemeral: Bool { jar == nil || isFallback }

    /// Whether this is private browsing: no jar at all, rather than one that
    /// failed closed. Fixed when the pane resolves its jar, so a pane opened
    /// private stays private after the setting is turned off, and one opened
    /// before it was turned on does not become private.
    public var isPrivateBrowsing: Bool { jar == nil && !isFallback }

    /// The shared store, for a pane with no jar registry and for tests.
    @MainActor public static var global: BrowserResolvedJar {
        BrowserResolvedJar(webKitDataStore: .default(), jar: .global, jarID: nil)
    }
}

/// The session a pane keeps in memory while it is ephemeral — private
/// browsing, or a jar that failed closed — made once and handed to every
/// engine the pane makes, so its tabs, and the engines a rebuild puts in
/// them, are one session: signed in on one tab is signed in on all, as in
/// any browser's private window. It lives as long as the pane holds it.
///
/// Each store is made when an engine first asks for it, so a Chrome pane
/// never makes a WebKit store and a Safari pane never starts Chromium's.
@MainActor
public final class BrowserEphemeralSession {
    private var madeWebKitDataStore: WKWebsiteDataStore?
    private var engineStores: [String: AnyObject] = [:]

    public init() {}

    /// The WebKit store, the same one every time.
    public var webKitDataStore: WKWebsiteDataStore {
        if let madeWebKitDataStore { return madeWebKitDataStore }
        let made = WKWebsiteDataStore.nonPersistent()
        madeWebKitDataStore = made
        return made
    }

    /// Another engine's in-memory store under `key`, made by `make` the
    /// first time and the same object every time after.
    public func engineStore<Store: AnyObject>(_ key: String, make: () -> Store) -> Store {
        if let existing = engineStores[key] as? Store { return existing }
        let made = make()
        engineStores[key] = made
        return made
    }
}

/// Everything an engine is built from, decided by the pane before the engine
/// exists, so a rebuild hands the next engine exactly what the first got.
@MainActor
public struct BrowserEngineConfiguration {
    /// The settings the engine follows live.
    public let settings: SettingsStore
    /// Where the page's console goes: one per tab, handed on by the pane to
    /// the engine a rebuild puts in that tab, so it outlives the engine.
    public let consoleLog: BrowserConsoleLog
    /// The store the engine keeps its session in.
    public let jar: BrowserResolvedJar
    /// Whether the page console is captured at all. Read once, where the
    /// engine is built: a change waits for a rebuild.
    public let capturesConsole: Bool
    /// A web extension's page (`webkit-extension://…`) the engine is built
    /// to show, so it is made from that extension's web view configuration
    /// (`WKWebExtensionContext.webViewConfiguration`); `nil` for web pages.
    public let extensionPageURL: URL?

    public init(
        settings: SettingsStore, consoleLog: BrowserConsoleLog,
        jar: BrowserResolvedJar, capturesConsole: Bool, extensionPageURL: URL? = nil
    ) {
        self.settings = settings
        self.consoleLog = consoleLog
        self.jar = jar
        self.capturesConsole = capturesConsole
        self.extensionPageURL = extensionPageURL
    }
}

/// The words a media-capture question names the device with, shared by every
/// engine so the question reads the same whichever engine asks it (`dry`).
public enum BrowserMediaDevice {
    public static func describe(camera: Bool, microphone: Bool) -> String {
        switch (camera, microphone) {
        case (true, true): "camera and microphone"
        case (true, false): "camera"
        case (false, true): "microphone"
        case (false, false): "camera or microphone"
        }
    }
}
