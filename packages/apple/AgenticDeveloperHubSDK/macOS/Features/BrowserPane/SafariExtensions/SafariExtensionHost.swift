//
//  SafariExtensionHost.swift
//  AgenticDeveloperHubSDK
//

import AppKit
import WebKit
import os
import AgenticDeveloperHubSDKDatabase

/// Whether Safari panes can run web extensions here, and where they keep
/// them. The app sets `homeDirectory` at launch; until it does, and on a
/// macOS older than 15.4 (where WebKit gained `WKWebExtensionController`),
/// Safari panes have no extensions and the settings topic is not shown.
@MainActor
public enum SafariExtensionSupport {
    /// The home the app's storage is under (`APP_TEST_HOME` in a scratch
    /// run), so a scratch home gets scratch extensions.
    public static var homeDirectory: URL?

    /// The catalog the hosts keep their extensions in, set by the
    /// composition (adhd's in a Debug app); nil is a
    /// `LocalSafariExtensionCatalog` in `homeDirectory`'s app storage.
    @MainActor public static var catalog: (any SafariExtensionCatalog)?

    /// Where a host stages downloads before the person answers; nil is
    /// beside the installed files, which is right only for a catalog in the
    /// app's own storage. Set it (`SafariExtensionLibrary.temporaryStagingRoot`)
    /// with a catalog the app does not own.
    @MainActor public static var stagingRoot: ((SafariExtensionScope) -> URL)?

    /// The library `profile`'s host uses under `home`: `catalog`, or a local
    /// one there.
    @MainActor static func library(inHome home: URL, profile: BrowserExtensionProfile) -> SafariExtensionLibrary {
        let catalog = catalog
            ?? LocalSafariExtensionCatalog(root: LocalSafariExtensionCatalog.defaultRoot(inHome: home))
        let scope = profile.catalogScope
        return SafariExtensionLibrary(catalog: catalog, scope: scope, stagingRoot: stagingRoot?(scope))
    }

    public static var isAvailable: Bool {
        guard homeDirectory != nil else { return false }
        if #available(macOS 15.4, *) { return true }
        return false
    }

    /// The environment variable a Debug build reads at launch for unpacked
    /// extension folders to load as temporary extensions, separated by `:`.
    public static let temporaryExtensionsEnvironmentKey = "ADH_BROWSER_TEMPORARY_EXTENSIONS"

    /// Debug builds only: loads each folder `temporaryExtensionsEnvironmentKey`
    /// names into the global profile's host as a temporary extension
    /// (`SafariExtensionHost.loadTemporaryExtension(at:)`), the route a check
    /// uses to put a test extension into a scratch-home copy without a
    /// sheet. First it installs the store extensions
    /// `webStoreExtensionsEnvironmentKey` names. A folder or an ID that will
    /// not load is logged and skipped. A Release build ignores both variables.
    public static func loadTemporaryExtensionsFromEnvironment(
        _ environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        #if DEBUG
        let value = environment[temporaryExtensionsEnvironmentKey] ?? ""
        let storeIDs = environment[webStoreExtensionsEnvironmentKey] ?? ""
        guard !value.isEmpty || !storeIDs.isEmpty else { return }
        let folders = value.split(separator: ":").map { URL(fileURLWithPath: String($0), isDirectory: true) }
        let logger = Logger(subsystem: "AgenticDeveloperHubSDK", category: "SafariExtensions")
        guard #available(macOS 15.4, *), let host = SafariExtensionHost.host(for: BrowserExtensionProfile.global) else {
            logger.error("temporary extensions not loaded: this app runs no web extensions")
            return
        }
        Task { @MainActor in
            await installWebStoreExtensions(from: environment, into: host, logger: logger)
            for folder in folders {
                do {
                    let id = try await host.loadTemporaryExtension(at: folder)
                    let path = folder.path
                    logger.notice("temporary extension \(id, privacy: .public) loaded from \(path, privacy: .public)")
                } catch {
                    let (path, reason) = (folder.path, error.localizedDescription)
                    logger.error(
                        "temporary extension at \(path, privacy: .public) not loaded: \(reason, privacy: .public)")
                }
            }
        }
        #endif
    }

    /// The environment variable a Debug build reads at launch for Chrome Web
    /// Store extension IDs to install, separated by `:`: the store install
    /// (`SafariExtensionHost.install(_:presentingOn:)`), its sheet answered
    /// yes, so a check can put a store extension into a scratch home.
    public static let webStoreExtensionsEnvironmentKey = "ADH_BROWSER_WEBSTORE_EXTENSIONS"

    #if DEBUG
    @available(macOS 15.4, *)
    private static func installWebStoreExtensions(
        from environment: [String: String], into host: SafariExtensionHost, logger: Logger
    ) async {
        let ids = (environment[webStoreExtensionsEnvironmentKey] ?? "").split(separator: ":").map(String.init)
        for id in ids {
            do {
                // Agreed for these installs alone: the host's confirmation
                // stays as it is for every other install or update meanwhile.
                let installed = try await host.install(id, presentingOn: nil, preapproved: true)
                logger.notice("web store extension \(id, privacy: .public) installed: \(installed, privacy: .public)")
            } catch {
                let reason = error.localizedDescription
                logger.error("web store extension \(id, privacy: .public) not installed: \(reason, privacy: .public)")
            }
        }
    }
    #endif
}

/// One profile's web extensions, run by WebKit: a `WKWebExtensionController`
/// that every Safari pane on the profile's jar is built with, the extensions
/// installed into it, and the answers WebKit asks the app for — which
/// windows and tabs there are, where a popup goes, whether a permission is
/// allowed.
///
/// One host per profile, kept for the life of the app, because WebKit's
/// controller is what a web view's configuration names and a web view
/// cannot change controllers once made. The extensions themselves are
/// Chrome Web Store packages (`WebStoreExtension`), unpacked into the
/// profile's `SafariExtensionLibrary`; what the person allowed each of them
/// is written back to its record whenever WebKit reports a change, because
/// WebKit forgets grants across launches.
@available(macOS 15.4, *)
@MainActor
public final class SafariExtensionHost: NSObject {

    /// Posted (object: the host) when an extension was installed, removed,
    /// turned on or off, or finished loading.
    public static let didChangeNotification = Notification.Name("SafariExtensionHostDidChange")
    /// Posted (object: the host) when an extension's toolbar action changed:
    /// its icon, label, badge or whether it is enabled.
    public static let actionsDidChangeNotification = Notification.Name("SafariExtensionHostActionsDidChange")

    /// The fixed identifier of the global profile's controller, whose
    /// extension storage WebKit keeps under it. A jar's controller uses the
    /// jar's own UUID, so its extension storage goes with the jar's.
    static let globalControllerID = UUID(uuidString: "5AFE5AFE-0000-4000-8000-0000000000C1")!

    private static var hosts: [BrowserExtensionProfile: SafariExtensionHost] = [:]

    /// The host for a pane's jar, made on first use; nil for a jar kept in
    /// memory (private browsing, a jar that failed closed) and before the
    /// app has said where extensions live.
    public static func host(for jar: BrowserResolvedJar) -> SafariExtensionHost? {
        guard let profile = BrowserExtensionProfile(jar) else { return nil }
        return host(for: profile)
    }

    /// Whether `jar` is private browsing: no jar at all, rather than one that
    /// failed closed.
    static func isPrivateBrowsing(_ jar: BrowserResolvedJar) -> Bool {
        jar.isPrivateBrowsing
    }

    /// The host whose extensions run in a pane on `jar`: the jar's own, and
    /// for private browsing the global profile's, where only the extensions
    /// allowed in private browsing reach the pane. Nil for a jar that failed
    /// closed.
    public static func runningHost(for jar: BrowserResolvedJar) -> SafariExtensionHost? {
        if isPrivateBrowsing(jar) { return host(for: BrowserExtensionProfile.global) }
        return host(for: jar)
    }

    /// The scheme of every extension page's address (WebKit's default).
    public static let extensionPageScheme = "webkit-extension"

    /// The extension, run for `jar`, whose page `url` is; `nil` for any other
    /// address. WebKit loads that page only in a web view made from the
    /// context's `webViewConfiguration`.
    public static func extensionContext(forPage url: URL, jar: BrowserResolvedJar) -> WKWebExtensionContext? {
        guard url.scheme?.lowercased() == extensionPageScheme else { return nil }
        return runningHost(for: jar)?.controller.extensionContext(for: url)
    }

    /// The host for `profile`, made on first use.
    public static func host(for profile: BrowserExtensionProfile) -> SafariExtensionHost? {
        guard let home = SafariExtensionSupport.homeDirectory else { return nil }
        if let host = hosts[profile] { return host }
        let host = SafariExtensionHost(
            profile: profile, library: SafariExtensionSupport.library(inHome: home, profile: profile))
        hosts[profile] = host
        host.loadInstalled()
        return host
    }

    public let profile: BrowserExtensionProfile
    public let controller: WKWebExtensionController
    let library: SafariExtensionLibrary

    /// Why the profile's records could not be read. Nothing is saved while
    /// it is set, so a file that did not decode is never overwritten.
    public private(set) var libraryError: String?
    /// Whether the installed extensions are still being read.
    public private(set) var isLoading = false

    private var entries: [Entry] = []
    private let windows = NSHashTable<SafariExtensionWindow>.weakObjects()
    private weak var lastFocusedWindow: SafariExtensionWindow?
    private let logger = Logger(subsystem: "AgenticDeveloperHubSDK", category: "SafariExtensions")

    /// One installed extension: its record, what WebKit made of its files,
    /// and its context while it is on.
    private final class Entry {
        var record: SafariExtensionRecord
        var webExtension: WKWebExtension?
        var context: WKWebExtensionContext?
        var failure: String?
        var observers: [NSObjectProtocol] = []
        /// The errors of its context already logged, so each is logged once.
        var loggedErrors: Set<String> = []
        /// Whether its context was already reloaded after its background
        /// content failed to load (`reloadAfterBackgroundFailure`): once per
        /// entry, which lasts the launch. A temporary extension loaded again,
        /// or an extension removed and installed again, is a new entry; an
        /// update or a reinstall over an installed one keeps its entry.
        var reloadedAfterBackgroundFailure = false
        /// The folder a temporary extension was loaded from, for this
        /// session only: never saved, never copied into the library, gone at
        /// the next launch. Nil for one in the library.
        var temporaryFolder: URL?
        var isTemporary: Bool { temporaryFolder != nil }
        /// A copied Safari extension whose app is no longer installed: kept
        /// off, whatever `record.isEnabled` says, until the app is back.
        var sourceMissing = false

        init(record: SafariExtensionRecord) {
            self.record = record
        }
    }

    init(profile: BrowserExtensionProfile, library: SafariExtensionLibrary) {
        self.profile = profile
        self.library = library
        let identifier: UUID
        let dataStore: WKWebsiteDataStore
        switch profile {
        case .global:
            identifier = Self.globalControllerID
            dataStore = .default()
        case .jar(let id):
            identifier = id
            dataStore = WKWebsiteDataStore(forIdentifier: id)
        }
        let configuration = WKWebExtensionController.Configuration(identifier: identifier)
        configuration.defaultWebsiteDataStore = dataStore
        controller = WKWebExtensionController(configuration: configuration)
        super.init()
        controller.delegate = self
    }

    // MARK: - Installed extensions

    /// The extensions as the settings topic lists them, in install order.
    public func extensions() -> [BrowserExtension] {
        entries.map { entry in
            let id = entry.record.id
            guard let webExtension = entry.webExtension else {
                return BrowserExtension(
                    id: id, name: id, version: "", summary: entry.failure ?? "Loading…",
                    isEnabled: false, isFromWebStore: entry.record.isFromWebStore, iconPNG: nil, optionsURL: nil,
                    sourceName: sourceName(of: entry))
            }
            let answered = Set(entry.record.grantedPermissions).union(entry.record.deniedPermissions)
            let unanswered = webExtension.requestedPermissions.contains { !answered.contains($0.rawValue) }
            return BrowserExtension(
                id: id,
                name: webExtension.displayName ?? id,
                version: webExtension.displayVersion ?? webExtension.version ?? "",
                summary: entry.failure ?? webExtension.displayDescription ?? "",
                isEnabled: entry.record.isEnabled && !entry.sourceMissing,
                needsPermissionReview: unanswered,
                isFromWebStore: entry.record.isFromWebStore,
                iconPNG: Self.png(webExtension.icon(for: CGSize(width: 32, height: 32))),
                optionsURL: entry.context?.optionsPageURL,
                sourceName: sourceName(of: entry))
        }
    }

    /// A copied Safari extension's app, and whether it is gone.
    private func sourceName(of entry: Entry) -> String? {
        guard let source = entry.record.appSource else { return nil }
        return entry.sourceMissing ? "\(source.appName) (app removed)" : "Safari (\(source.appName))"
    }

    /// The contexts of the extensions that are on, in install order: what a
    /// toolbar shows a button for.
    public var loadedContexts: [WKWebExtensionContext] {
        entries.compactMap(\.context)
    }

    public func isInstalled(_ id: String) -> Bool {
        entries.contains { $0.record.id == id }
    }

    /// The address of `id`'s options page, while it is on and has one.
    public func optionsURL(of id: String) -> URL? {
        entry(id)?.context?.optionsPageURL
    }

    /// Reads every installed extension and turns on the ones that were on.
    /// The records come from the catalog off the main actor; an install that
    /// lands before they do is kept, after them.
    private func loadInstalled() {
        isLoading = true
        Task { @MainActor in
            await removeOrphanedTemporaryStorage()
        }
        Task { @MainActor in
            let records: [SafariExtensionRecord]
            do {
                records = try await library.records()
            } catch {
                libraryError = "The installed extensions could not be read: \(error.localizedDescription)"
                logger.error("\(self.libraryError ?? "", privacy: .public)")
                isLoading = false
                changed()
                return
            }
            let installedMeanwhile = Set(entries.map(\.record.id))
            let loaded = records.filter { !installedMeanwhile.contains($0.id) }.map(Entry.init(record:))
            entries = loaded + entries
            guard !loaded.isEmpty else {
                isLoading = false
                return
            }
            for entry in loaded { await open(entry) }
            isLoading = false
            changed()
            await checkForUpdates(presentingOn: nil)
        }
    }

    /// Reads `entry`'s files, and starts it when it is on.
    private func open(_ entry: Entry) async {
        do {
            entry.webExtension = try await WKWebExtension(resourceBaseURL: library.directory(of: entry.record.id))
            entry.failure = nil
            // Until the update check asks the registry, a copy whose app is
            // not where it was is taken as gone; the check finds a moved one.
            if let source = entry.record.appSource {
                entry.sourceMissing = !FileManager.default.fileExists(atPath: source.appexPath)
            }
            if entry.record.isEnabled { try start(entry) }
        } catch {
            entry.failure = error.localizedDescription
            let reason = error.localizedDescription
            logger.error("extension \(entry.record.id, privacy: .public) did not load: \(reason, privacy: .public)")
        }
    }

    /// Gives `entry` a context with its saved answers and loads it into the
    /// controller, which injects it into every page on the profile.
    private func start(_ entry: Entry) throws {
        guard let webExtension = entry.webExtension, entry.context == nil, !entry.sourceMissing else { return }
        let context = WKWebExtensionContext(for: webExtension)
        // Its storage is kept under this, and it is `chrome.runtime.id`.
        context.uniqueIdentifier = entry.record.id
        #if DEBUG
        context.isInspectable = true
        #endif
        apply(entry.record, to: context)
        try controller.load(context)
        entry.context = context
        // A failure from an earlier start (a failed reload, say) is over, and
        // the new context's errors are logged afresh, even one the old
        // context logged already (a background that fails again).
        entry.failure = nil
        entry.loggedErrors = []
        entry.observers = observePermissions(of: context, id: entry.record.id)
            + [observeErrors(of: context, id: entry.record.id)]
        logErrors(of: entry)
    }

    /// Reads `context.errors` again whenever WebKit says they changed. They
    /// are the only report of an extension whose background content did not
    /// load: WebKit logs those under its own name with no description.
    private func observeErrors(of context: WKWebExtensionContext, id: String) -> NSObjectProtocol {
        NotificationCenter.default.addObserver(
            forName: WKWebExtensionContext.errorsDidUpdateNotification, object: context, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let entry = self.entry(id) else { return }
                self.logErrors(of: entry)
            }
        }
    }

    /// Logs each of `entry`'s context errors not logged before: the
    /// extension's name and id, the error's domain, code and description,
    /// and its underlying error's.
    private func logErrors(of entry: Entry) {
        guard let context = entry.context else { return }
        let name = context.webExtension.displayName ?? entry.record.id
        for error in context.errors {
            let line = Self.describe(error as NSError)
            guard entry.loggedErrors.insert(line).inserted else { continue }
            let id = entry.record.id
            logger.error(
                "extension \(name, privacy: .public) (\(id, privacy: .public)) error: \(line, privacy: .public)")
        }
        let failed = context.errors.contains {
            let error = $0 as NSError
            return error.domain == WKWebExtensionContext.errorDomain
                && error.code == WKWebExtensionContext.Error.backgroundContentFailedToLoad.rawValue
        }
        if failed, !entry.reloadedAfterBackgroundFailure {
            entry.reloadedAfterBackgroundFailure = true
            reloadAfterBackgroundFailure(entry)
        }
    }

    /// Unloads `entry`'s context from the controller and loads a new one, the
    /// first time its background content fails to load in this load of the
    /// extension (the entry), and never again for that entry. WebKit can restart a service worker
    /// background in a worker with no extension API (context error 7, then
    /// 6), after which nothing the extension's pages send it is answered
    /// until a later wake, about two minutes on; a fresh context starts a
    /// fresh background (docs/designs/adweb-extension-plumbing.md).
    private func reloadAfterBackgroundFailure(_ entry: Entry) {
        let id = entry.record.id
        Task { @MainActor [weak self] in
            // Only the entry that failed: a load of the same id meanwhile
            // (a temporary extension loaded again) is a new entry, left alone.
            guard let self, self.entry(id) === entry, entry.context != nil else { return }
            self.stop(entry)
            do {
                try self.start(entry)
                self.logger.notice(
                    "extension \(id, privacy: .public): reloaded after its background content failed to load")
            } catch {
                entry.failure = error.localizedDescription
                let reason = error.localizedDescription
                self.logger.error("""
                    extension \(id, privacy: .public): reload after a background failure failed: \
                    \(reason, privacy: .public)
                    """)
            }
            // The toolbar's buttons and the settings list hold the old
            // context; tell them about the new one, or the failure.
            self.changed()
        }
    }

    /// `domain code: description`, with what the code means for a context
    /// error (whose description WebKit often leaves empty) and the
    /// underlying error after `underlying:`.
    nonisolated static func describe(_ error: NSError) -> String {
        var text = "\(error.domain) \(error.code)"
        if error.domain == WKWebExtensionContext.errorDomain, let meaning = contextErrorMeaning(error.code) {
            text += " (\(meaning))"
        }
        text += ": \(error.localizedDescription)"
        if let debug = error.userInfo[NSDebugDescriptionErrorKey] as? String, !debug.isEmpty {
            text += " [\(debug)]"
        }
        if let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError {
            text += "; underlying: " + describe(underlying)
        }
        return text
    }

    /// The name of a `WKWebExtensionContext.Error` code, from WebKit's header.
    nonisolated static func contextErrorMeaning(_ code: Int) -> String? {
        switch code {
        case 1: "unknown"
        case 2: "already loaded"
        case 3: "not loaded"
        case 4: "base URL already in use"
        case 5: "no background content"
        case 6: "background content failed to load"
        default: nil
        }
    }

    private func stop(_ entry: Entry) {
        entry.observers.forEach(NotificationCenter.default.removeObserver)
        entry.observers = []
        guard let context = entry.context else { return }
        do { try controller.unload(context) } catch {
            let reason = error.localizedDescription
            logger.error("extension \(entry.record.id, privacy: .public) did not unload: \(reason, privacy: .public)")
        }
        entry.context = nil
    }

    private func apply(_ record: SafariExtensionRecord, to context: WKWebExtensionContext) {
        context.hasAccessToPrivateData = record.allowsPrivateBrowsing == true
        for permission in record.grantedPermissions {
            context.setPermissionStatus(.grantedExplicitly, for: WKWebExtension.Permission(rawValue: permission))
        }
        for permission in record.deniedPermissions {
            context.setPermissionStatus(.deniedExplicitly, for: WKWebExtension.Permission(rawValue: permission))
        }
        for origin in record.grantedOrigins {
            guard let pattern = try? WKWebExtension.MatchPattern(string: origin) else { continue }
            context.setPermissionStatus(.grantedExplicitly, for: pattern)
        }
        for origin in record.deniedOrigins where origin != SafariExtensionSettings.fileURLPattern {
            guard let pattern = try? WKWebExtension.MatchPattern(string: origin) else { continue }
            context.setPermissionStatus(.deniedExplicitly, for: pattern)
        }
        applyFileAccess(record.allowsFileAccess == true, to: context)
    }

    /// File pages are refused unless the person allowed them: a denied
    /// pattern outranks a granted one, `<all_urls>` included.
    private func applyFileAccess(_ allowed: Bool, to context: WKWebExtensionContext) {
        let pattern = SafariExtensionSettings.fileURLPattern
        guard let files = try? WKWebExtension.MatchPattern(string: pattern) else { return }
        context.setPermissionStatus(allowed ? .unknown : .deniedExplicitly, for: files)
    }

    /// Keeps `id`'s record in step with every grant and refusal WebKit
    /// reports, whoever made it: a prompt, the extension's own
    /// `permissions.remove`, an install.
    private func observePermissions(of context: WKWebExtensionContext, id: String) -> [NSObjectProtocol] {
        let names: [Notification.Name] = [
            WKWebExtensionContext.permissionsWereGrantedNotification,
            WKWebExtensionContext.permissionsWereDeniedNotification,
            WKWebExtensionContext.grantedPermissionsWereRemovedNotification,
            WKWebExtensionContext.deniedPermissionsWereRemovedNotification,
            WKWebExtensionContext.permissionMatchPatternsWereGrantedNotification,
            WKWebExtensionContext.permissionMatchPatternsWereDeniedNotification,
            WKWebExtensionContext.grantedPermissionMatchPatternsWereRemovedNotification,
            WKWebExtensionContext.deniedPermissionMatchPatternsWereRemovedNotification
        ]
        return names.map { name in
            NotificationCenter.default.addObserver(forName: name, object: context, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.recordPermissions(of: id) }
            }
        }
    }

    private func recordPermissions(of id: String) {
        guard let entry = entry(id), let context = entry.context else { return }
        entry.record.grantedPermissions = context.grantedPermissions.keys.map(\.rawValue).sorted()
        entry.record.deniedPermissions = context.deniedPermissions.keys.map(\.rawValue).sorted()
        entry.record.grantedOrigins = context.grantedPermissionMatchPatterns.keys.map(\.string).sorted()
        entry.record.deniedOrigins = context.deniedPermissionMatchPatterns.keys.map(\.string).sorted()
        save()
    }

    private func entry(_ id: String) -> Entry? {
        entries.first { $0.record.id == id }
    }

    /// Writes the records. Saves reach the catalog one at a time, in the
    /// order they were made, so a later one is never overtaken by an earlier.
    private func save() {
        guard libraryError == nil else { return }
        let records = entries.filter { !$0.isTemporary }.map(\.record)
        let library = library
        let logger = logger
        let previous = lastSave
        lastSave = Task {
            await previous?.value
            do {
                try await library.save(records)
            } catch {
                logger.error("extension records not saved: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// The last save handed to the catalog; each waits on the one before.
    private var lastSave: Task<Void, Never>?

    /// Returns once every save made so far has reached the catalog.
    func savesFinished() async {
        await lastSave?.value
    }

    private func changed() {
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
        actionsChanged()
    }

    private func actionsChanged() {
        NotificationCenter.default.post(name: Self.actionsDidChangeNotification, object: self)
    }

    // MARK: - Install, update, remove

    /// Installs the extension `text` names (an ID or a Chrome Web Store
    /// link): downloads it, shows the person what it asks for, and turns it
    /// on once they agree. Installing one that is already installed updates
    /// it. Returns false when the person declined.
    public func install(_ text: String, presentingOn window: NSWindow?) async throws -> Bool {
        try await install(text, presentingOn: window, preapproved: false)
    }

    /// `install(_:presentingOn:)`; `preapproved` agrees to this one install
    /// without asking (a Debug build's `ADH_BROWSER_WEBSTORE_EXTENSIONS`).
    func install(_ text: String, presentingOn window: NSWindow?, preapproved: Bool) async throws -> Bool {
        guard libraryError == nil else { throw Failure.library(libraryError ?? "") }
        guard let id = WebStoreExtension.id(from: text) else { throw WebStoreExtension.Failure.notAnExtension(text) }
        let crx = try await SafariExtensionLibrary.download(id: id)
        return try await install(crx: crx, id: id, presentingOn: window, preapproved: preapproved)
    }

    /// Copies the Safari extension `source` (one a Mac App Store app
    /// installed) into the library: shows the person what it asks for, and
    /// turns it on once they agree. Copying one that is already in the
    /// library refreshes it. Returns false when the person declined.
    public func installAppExtension(_ source: SafariAppExtension, presentingOn window: NSWindow?) async throws -> Bool {
        guard libraryError == nil else { throw Failure.library(libraryError ?? "") }
        let id = source.bundleID
        let library = library
        let resources = source.resourcesURL
        let appex = source.appexURL
        let staged = try await Task.detached(priority: .userInitiated) {
            let staged = try library.stage(copyOf: resources, as: id)
            try Self.refuseLinks(in: staged, id: id, from: appex, library: library)
            return staged
        }.value
        let appSource = SafariExtensionRecord.AppSource(source)
        let installed = try await installStaged(
            staged, id: id, presentingOn: window,
            newRecord: SafariExtensionRecord(id: id, isFromWebStore: false, appSource: appSource))
        if installed, let entry = entry(id) {
            entry.record.appSource = appSource
            entry.sourceMissing = false
            save()
            if entry.record.isEnabled, entry.context == nil {
                do { try start(entry) } catch { entry.failure = error.localizedDescription }
            }
            changed()
        }
        return installed
    }

    /// Installs an extension the person already has on disk: a `.crx`
    /// package, a `.zip` of an unpacked extension, or a folder holding
    /// `manifest.json`. It goes through the same stage → confirm → commit
    /// path as a store install, so declining leaves the library as it was.
    /// Anything else throws `Failure.unsupportedDownload` before the library
    /// is touched. Returns false when the person declined. The reading,
    /// copying and unzipping run off the main actor. With no window, the
    /// confirmation is shown app-modally when `appModalWithoutWindow` is set,
    /// and declined otherwise.
    public func installDownloaded(
        at url: URL, presentingOn window: NSWindow? = nil, appModalWithoutWindow: Bool = false
    ) async throws -> Bool {
        guard libraryError == nil else { throw Failure.library(libraryError ?? "") }
        let provisional = WebStoreExtension.localID(forPath: url.standardizedFileURL.path)
        let library = library
        let staged = try await Task.detached(priority: .userInitiated) {
            try Self.stageDownloaded(url, as: provisional, in: library)
        }.value
        return try await installLocal(
            staged: staged, provisionalID: provisional, presentingOn: window,
            appModalWithoutWindow: appModalWithoutWindow)
    }

    /// Stages the item at `url` as `id`, or throws without leaving anything
    /// staged. A folder is copied as it is, so it is refused when it holds a
    /// symbolic link: a link out of the library (to the home folder, say)
    /// would hand the extension files its permission sheet never named.
    nonisolated private static func stageDownloaded(
        _ url: URL, as id: String, in library: SafariExtensionLibrary
    ) throws -> URL {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else {
            throw Failure.unsupportedDownload(url)
        }
        let staged: URL
        if isDirectory.boolValue {
            guard FileManager.default.fileExists(atPath: url.appendingPathComponent("manifest.json").path) else {
                throw Failure.unsupportedDownload(url)
            }
            staged = try library.stage(copyOf: url, as: id)
        } else if ["crx", "zip"].contains(url.pathExtension.lowercased()) {
            staged = try library.stage(Data(contentsOf: url), as: id)
        } else {
            throw Failure.unsupportedDownload(url)
        }
        try refuseLinks(in: staged, id: id, from: url, library: library)
        return staged
    }

    /// Throws `Failure.symbolicLink` and discards `id`'s staging when the
    /// staged tree holds a symbolic link.
    nonisolated private static func refuseLinks(
        in staged: URL, id: String, from source: URL, library: SafariExtensionLibrary
    ) throws {
        guard let link = SafariExtensionLibrary.symbolicLink(in: staged) else { return }
        library.discardStaged(id)
        throw Failure.symbolicLink(source, link)
    }

    /// Installs the `.crx` at the http(s) address `url`: downloads it, no
    /// more than `SafariExtensionLibrary.maximumDownloadSize` of it, then
    /// installs it as `installDownloaded` would.
    public func install(fromAddress url: URL, presentingOn window: NSWindow?) async throws -> Bool {
        guard libraryError == nil else { throw Failure.library(libraryError ?? "") }
        guard ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { throw Failure.unsupportedDownload(url) }
        let data = try await SafariExtensionLibrary.download(from: url)
        let provisional = WebStoreExtension.localID(forPath: url.absoluteString)
        let library = library
        let staged = try await Task.detached(priority: .userInitiated) {
            let staged = try library.stage(data, as: provisional)
            try Self.refuseLinks(in: staged, id: provisional, from: url, library: library)
            return staged
        }.value
        return try await installLocal(staged: staged, provisionalID: provisional, presentingOn: window)
    }

    /// Finishes a local install: the id is the one Chrome derives from the
    /// manifest's `key` when it has one (so the same extension keeps one id
    /// wherever it came from), else the provisional one made from where it
    /// came from.
    ///
    /// A keyed id that is already installed is a takeover, whatever the
    /// installed one came from: a manifest `key` is public, so anyone can
    /// copy a trusted extension's. It is always confirmed as a replacement
    /// naming the installed one, and the result is a local extension, which
    /// the store's update check leaves alone.
    private func installLocal(
        staged: URL, provisionalID: String, presentingOn window: NSWindow?, appModalWithoutWindow: Bool = false
    ) async throws -> Bool {
        var id = provisionalID
        var stagedURL = staged
        var replacing: String?
        if let keyed = WebStoreExtension.id(ofManifestAt: staged.appendingPathComponent("manifest.json")),
           keyed != provisionalID {
            let destination = library.stagingDirectory(of: keyed)
            do {
                try? FileManager.default.removeItem(at: destination)
                try FileManager.default.moveItem(at: staged, to: destination)
            } catch {
                library.discardStaged(provisionalID)
                throw error
            }
            id = keyed
            stagedURL = destination
            if let installed = entry(keyed) {
                replacing = installed.webExtension?.displayName ?? keyed
            }
        }
        return try await installStaged(
            stagedURL, id: id, presentingOn: window, replacing: replacing,
            appModalWithoutWindow: appModalWithoutWindow,
            newRecord: SafariExtensionRecord(id: id, isFromWebStore: false))
    }

    /// Loads the unpacked extension in `folder` (one holding `manifest.json`)
    /// for this session only, as Safari's Add Temporary Extension… does: read
    /// where it is, never copied into the library, never saved, granted what
    /// its manifest asks for without a sheet, and not loaded at the next
    /// launch. Its id is this process's and its folder's
    /// (`temporary-<pid>-<folder hash>`), so the storage WebKit keeps under
    /// it, in the profile every copy of the app shares, is this copy's and
    /// lasts the session: a reload of the folder in the same session keeps
    /// it, and a later launch deletes it once this copy has quit
    /// (`removeOrphanedTemporaryStorage`). Returns its id.
    @discardableResult
    public func loadTemporaryExtension(at folder: URL) async throws -> String {
        let folder = folder.standardizedFileURL
        guard FileManager.default.fileExists(atPath: folder.appendingPathComponent("manifest.json").path) else {
            throw Failure.unsupportedDownload(folder)
        }
        let id = Self.temporaryIDPrefix + "\(ProcessInfo.processInfo.processIdentifier)-"
            + WebStoreExtension.localID(forPath: folder.path)
        let webExtension = try await WKWebExtension(resourceBaseURL: folder)
        // Storage under this id from an earlier process that had this pid
        // goes, so a session's first load starts clean; a reload in the
        // same session keeps it.
        if entry(id) == nil { await removeStoredData(ofID: id) }
        // Asked after the await, so a load that landed meanwhile is replaced.
        if let existing = entry(id) {
            guard existing.isTemporary else { throw Failure.library("\(id) is installed and is not temporary.") }
            stop(existing)
            entries.removeAll { $0 === existing }
        }
        var record = SafariExtensionRecord(id: id, isFromWebStore: false)
        record.grantedPermissions = webExtension.requestedPermissions.map(\.rawValue).sorted()
        record.grantedOrigins = webExtension.allRequestedMatchPatterns.map(\.string).sorted()
        let entry = Entry(record: record)
        entry.temporaryFolder = folder
        entry.webExtension = webExtension
        entries.append(entry)
        do { try start(entry) } catch {
            entry.failure = error.localizedDescription
            changed()
            throw error
        }
        changed()
        return id
    }

    /// Whether `id` was loaded for this session from a folder.
    public func isTemporary(_ id: String) -> Bool {
        entry(id)?.isTemporary == true
    }

    /// The Safari extensions installed on this Mac that are not in the
    /// library yet: what Add… offers.
    public func availableAppExtensions() async -> [SafariAppExtension] {
        (await SafariAppExtension.installed() ?? []).filter { !isInstalled($0.bundleID) }
    }

    /// Why the host refused.
    public enum Failure: Error, LocalizedError {
        case library(String)
        case notInstalled(String)
        /// A copied Safari extension's app is gone: the name is the app's.
        case appRemoved(String)
        /// Downloaded… was handed something that is not a `.crx`, a `.zip`
        /// or a folder with `manifest.json`.
        case unsupportedDownload(URL)
        /// A downloaded extension holds a symbolic link (the path inside it).
        case symbolicLink(URL, String)

        public var errorDescription: String? {
            switch self {
            case .unsupportedDownload(let url):
                "“\(url.lastPathComponent)” is not an extension. Choose a .crx or .zip file, "
                    + "or a folder with a manifest.json."

            case let .symbolicLink(url, link):
                "“\(url.lastPathComponent)” was not installed: it holds a symbolic link (\(link)), "
                    + "and an extension may only contain its own files."

            case .library(let detail): detail
            case .notInstalled(let id): "No extension \(id) is installed."
            case .appRemoved(let app):
                "\(app) is no longer installed. Install it again from the App Store to turn this extension on."
            }
        }
    }

    /// The unzip runs off the main actor, and the staged tree is refused when
    /// it holds a symbolic link, as every other install path does: `ditto`
    /// restores links, and a CRX is only a zip.
    func install(
        crx: Data, id: String, presentingOn window: NSWindow?, preapproved: Bool = false
    ) async throws -> Bool {
        let library = library
        let staged = try await Task.detached(priority: .userInitiated) {
            let staged = try library.stage(crx, as: id)
            try Self.refuseLinks(
                in: staged, id: id, from: WebStoreExtension.downloadURL(id: id), library: library)
            return staged
        }.value
        return try await installStaged(
            staged, id: id, presentingOn: window, preapproved: preapproved,
            newRecord: SafariExtensionRecord(id: id, isFromWebStore: true))
    }

    /// Installs the files staged at `staged` as `id`, asking the person first
    /// when it is new, asks for more than was granted, or `replacing` names
    /// the installed extension other files are taking the place of. A
    /// replacement is asked about with everything it requests, and keeps
    /// nothing the installed one was granted. `newRecord` is the record a
    /// first install starts from.
    private func installStaged(
        _ staged: URL, id: String, presentingOn window: NSWindow?, replacing: String? = nil,
        appModalWithoutWindow: Bool = false, preapproved: Bool = false,
        newRecord: @autoclosure () -> SafariExtensionRecord
    ) async throws -> Bool {
        let existing = entry(id)
        let replacing = existing == nil ? nil : replacing
        do {
            let preview = try await WKWebExtension(resourceBaseURL: staged)
            let granted = replacing == nil ? Set(existing?.record.grantedPermissions ?? []) : []
            // Sites the last version asked for were answered already, by
            // the install or by the site access setting since.
            let answeredOrigins = replacing == nil
                ? Set(existing?.record.grantedOrigins ?? [])
                    .union(existing?.webExtension?.allRequestedMatchPatterns.map(\.string) ?? [])
                : []
            let newPermissions = preview.requestedPermissions.map(\.rawValue).filter { !granted.contains($0) }.sorted()
            let newOrigins = preview.allRequestedMatchPatterns.map(\.string)
                .filter { !answeredOrigins.contains($0) }.sorted()
            if existing == nil || replacing != nil || !newPermissions.isEmpty || !newOrigins.isEmpty {
                let kind: InstallKind = replacing.map(InstallKind.replacement) ?? (existing == nil ? .new : .update)
                let agreed: Bool
                if preapproved {
                    agreed = true
                } else if let confirmInstall {
                    agreed = await confirmInstall(preview, kind, newPermissions, newOrigins, window)
                } else if window != nil || appModalWithoutWindow {
                    agreed = await confirm(
                        preview, kind: kind, permissions: newPermissions, origins: newOrigins, on: window)
                } else {
                    agreed = false
                }
                guard agreed else {
                    library.discardStaged(id)
                    return false
                }
            }
        } catch {
            library.discardStaged(id)
            throw error
        }

        let entry = existing ?? Entry(record: newRecord())
        let wasEnabled = entry.record.isEnabled
        stop(entry)
        try await library.commitStaged(id)
        if replacing != nil {
            // Other files now: not the store's, not an app's, and granted
            // only what the person just agreed to. The sheet asks nothing
            // about private panes or file pages, so neither carries over.
            entry.record.isFromWebStore = false
            entry.record.appSource = nil
            entry.sourceMissing = false
            entry.record.grantedPermissions = []
            entry.record.grantedOrigins = []
            entry.record.allowsPrivateBrowsing = nil
            entry.record.allowsFileAccess = nil
        }
        let webExtension = try await WKWebExtension(resourceBaseURL: library.directory(of: id))
        entry.webExtension = webExtension
        entry.failure = nil
        // What the person just agreed to (or agreed to before) is granted.
        entry.record.grantedPermissions = Array(Set(entry.record.grantedPermissions)
            .union(webExtension.requestedPermissions.map(\.rawValue))).sorted()
        // Sites follow the site access setting: all of them only when that
        // is what it says. A replacement, which kept no grants, is granted
        // what the setting grants, so the sites its details page lists are
        // the ones it runs on.
        let requestedOrigins = webExtension.allRequestedMatchPatterns.map(\.string)
        if replacing != nil {
            entry.record.grantedOrigins = SafariExtensionSettings.grantedOrigins(
                for: entry.record.effectiveSiteAccess, requested: requestedOrigins,
                sites: entry.record.sites ?? [])
        } else if entry.record.effectiveSiteAccess == .allSites {
            entry.record.grantedOrigins = Array(Set(entry.record.grantedOrigins)
                .union(requestedOrigins)).sorted()
        }
        entry.record.isEnabled = existing == nil ? true : wasEnabled
        if existing == nil { entries.append(entry) }
        save()
        if entry.record.isEnabled {
            do { try start(entry) } catch { entry.failure = error.localizedDescription }
        }
        changed()
        return true
    }

    /// What an install confirmation is asking about.
    enum InstallKind: Equatable {
        /// An extension that is not installed.
        case new
        /// New files for an installed extension, asking for more access.
        case update
        /// Other files taking an installed extension's id; the name is the
        /// installed one's.
        case replacement(String)
    }

    /// Asks whether to install (extension, what kind of install, new
    /// permissions, new sites, window). Nil asks with the install sheet, and
    /// says no when there is no window to show it on unless the caller asked
    /// for an app-modal one; tests set it to answer themselves.
    var confirmInstall: (@MainActor (WKWebExtension, InstallKind, [String], [String], NSWindow?) async -> Bool)?

    /// The install sheet: what the extension is and what it may do. With no
    /// window it runs app-modally.
    private func confirm(
        _ webExtension: WKWebExtension, kind: InstallKind, permissions: [String], origins: [String],
        on window: NSWindow?
    ) async -> Bool {
        let name = webExtension.displayName ?? "This extension"
        let alert = NSAlert()
        var lines: [String] = []
        switch kind {
        case .new:
            alert.messageText = "Add “\(name)”?"
        case .update:
            alert.messageText = "“\(name)” asks for more access"
        case .replacement(let installed):
            alert.messageText = "Replace “\(installed)” with “\(name)”?"
            lines.append("It has the same ID as the installed “\(installed)”, and installing it replaces "
                + "that extension's files.")
        }
        if let summary = webExtension.displayDescription, !summary.isEmpty { lines.append(summary) }
        if !permissions.isEmpty { lines.append("It can use: " + permissions.joined(separator: ", ") + ".") }
        if !origins.isEmpty {
            let shown = origins.prefix(8).joined(separator: ", ")
            let more = origins.count > 8 ? " and \(origins.count - 8) more" : ""
            lines.append("It can read and change pages on: \(shown)\(more).")
        }
        alert.informativeText = lines.joined(separator: "\n\n")
        alert.icon = webExtension.icon(for: CGSize(width: 64, height: 64))
        switch kind {
        case .new: alert.addButton(withTitle: "Add Extension")
        case .update: alert.addButton(withTitle: "Update")
        case .replacement: alert.addButton(withTitle: "Replace")
        }
        alert.addButton(withTitle: "Cancel")
        guard let window else { return alert.runModal() == .alertFirstButtonReturn }
        return await withCheckedContinuation { continuation in
            alert.beginSheetModal(for: window) { response in
                continuation.resume(returning: response == .alertFirstButtonReturn)
            }
        }
    }

    /// Turns `id` on or off. Off unloads it from every page; its storage
    /// and answers stay.
    public func setEnabled(_ id: String, _ isEnabled: Bool) throws {
        guard let entry = entry(id) else { throw Failure.notInstalled(id) }
        if isEnabled, entry.sourceMissing, let source = entry.record.appSource {
            throw Failure.appRemoved(source.appName)
        }
        entry.record.isEnabled = isEnabled
        if isEnabled {
            if entry.webExtension == nil {
                Task { @MainActor in
                    await open(entry)
                    changed()
                }
            } else {
                try start(entry)
            }
        } else {
            stop(entry)
        }
        save()
        changed()
    }

    /// Removes `id`: unloads it, deletes the storage WebKit kept for it,
    /// its files and its record. A temporary extension is unloaded and its
    /// storage deleted; its folder is the person's and stays.
    public func remove(_ id: String) async throws {
        guard let entry = entry(id) else { throw Failure.notInstalled(id) }
        await removeStoredData(ofID: id)
        if entry.isTemporary {
            stop(entry)
            entries.removeAll { $0 === entry }
            changed()
            return
        }
        stop(entry)
        entries.removeAll { $0 === entry }
        // A save still on its way would bring the record back.
        await lastSave?.value
        try await library.remove(id)
        save()
        changed()
    }

    /// What `checkForUpdates` did.
    public struct UpdateReport: Sendable {
        public var updated: [String] = []
        /// An update that asks for more than was granted, held back because
        /// there was nowhere to ask: install it again to review it.
        public var heldBack: [String] = []
        public var failures: [String] = []
    }

    /// Asks the Chrome Web Store for a newer version of each extension
    /// installed from it, and installs what it offers; copies each Safari
    /// extension again whose app now carries a different version, and turns
    /// off the ones whose app is gone. An update that asks for more access
    /// is shown on `window`, or held back without one.
    @discardableResult
    public func checkForUpdates(presentingOn window: NSWindow?) async -> UpdateReport {
        var report = UpdateReport()
        await refreshCopies(presentingOn: window, into: &report)
        for entry in entries where entry.record.isFromWebStore {
            guard let webExtension = entry.webExtension else { continue }
            let id = entry.record.id
            let name = webExtension.displayName ?? id
            let installed = webExtension.version ?? webExtension.displayVersion ?? "0"
            do {
                let offered = try await SafariExtensionLibrary.offeredUpdate(id: id, installed: installed)
                guard offered != nil else { continue }
                let crx = try await SafariExtensionLibrary.download(id: id)
                if try await install(crx: crx, id: id, presentingOn: window) {
                    report.updated.append(name)
                } else {
                    report.heldBack.append(name)
                }
            } catch {
                report.failures.append("\(name): \(error.localizedDescription)")
            }
        }
        if !report.updated.isEmpty || !report.heldBack.isEmpty || !report.failures.isEmpty {
            let (updated, held, failed) = (report.updated.count, report.heldBack.count, report.failures.count)
            logger.info("update check: \(updated) updated, \(held) held back, \(failed) failed")
        }
        return report
    }

    /// Brings each copied Safari extension in step with its app, as the
    /// system's plug-in registry lists it now. Leaves them all as they are
    /// when the registry cannot be asked.
    private func refreshCopies(presentingOn window: NSWindow?, into report: inout UpdateReport) async {
        let copies = entries.filter { $0.record.appSource != nil }
        guard !copies.isEmpty, let installed = await SafariAppExtension.installed() else { return }
        for entry in copies {
            guard let source = entry.record.appSource, entries.contains(where: { $0 === entry }) else { continue }
            let id = entry.record.id
            let name = entry.webExtension?.displayName ?? id
            guard let current = installed.first(where: { $0.bundleID == id }) else {
                entry.sourceMissing = true
                stop(entry)
                continue
            }
            entry.sourceMissing = false
            if current.version != source.version {
                do {
                    if try await installAppExtension(current, presentingOn: window) {
                        report.updated.append(name)
                    } else {
                        report.heldBack.append(name)
                    }
                } catch {
                    report.failures.append("\(name): \(error.localizedDescription)")
                }
            } else if current.appexURL.path != source.appexPath || current.appName != source.appName {
                // The app moved or was renamed; the files are the same.
                entry.record.appSource = .init(current)
                save()
            }
            // An app that came back brings its extension back on.
            if entry.record.isEnabled, entry.context == nil, entry.webExtension != nil {
                do { try start(entry) } catch { entry.failure = error.localizedDescription }
            }
        }
        changed()
    }

    // MARK: - Details

    /// One extension as its details page shows it.
    public struct Details: Sendable {
        public var id: String
        public var name: String
        public var version: String
        public var summary: String
        public var iconPNG: Data?
        public var isEnabled: Bool
        /// Its app is gone, so it cannot be turned on.
        public var isSourceMissing: Bool
        public var isFromWebStore: Bool
        public var appSource: SafariExtensionRecord.AppSource?
        /// The permissions its manifest asks for, by Chrome's names.
        public var permissions: [String]
        /// The sites its manifest asks for, as match patterns.
        public var requestedOrigins: [String]
        public var siteAccess: SafariExtensionSiteAccess
        public var sites: [String]
        public var offersFileAccess: Bool
        public var allowsFileAccess: Bool
        public var allowsPrivateBrowsing: Bool
        public var isPinned: Bool
        public var optionsURL: URL?
        /// Where its files are.
        public var directory: URL
    }

    /// `id`'s details, or nil when it is not installed.
    public func details(of id: String) -> Details? {
        guard let entry = entry(id) else { return nil }
        let record = entry.record
        let webExtension = entry.webExtension
        let requested = webExtension?.allRequestedMatchPatterns.map(\.string).sorted() ?? []
        return Details(
            id: id,
            name: webExtension?.displayName ?? id,
            version: webExtension?.displayVersion ?? webExtension?.version ?? "",
            summary: entry.failure ?? webExtension?.displayDescription ?? "",
            iconPNG: Self.png(webExtension?.icon(for: CGSize(width: 64, height: 64))),
            isEnabled: record.isEnabled && !entry.sourceMissing,
            isSourceMissing: entry.sourceMissing,
            isFromWebStore: record.isFromWebStore,
            appSource: record.appSource,
            permissions: webExtension?.requestedPermissions.map(\.rawValue).sorted() ?? [],
            requestedOrigins: requested,
            siteAccess: record.effectiveSiteAccess,
            sites: record.sites ?? [],
            offersFileAccess: SafariExtensionSettings.offersFileAccess(requested: requested),
            allowsFileAccess: record.allowsFileAccess == true,
            allowsPrivateBrowsing: record.allowsPrivateBrowsing == true,
            isPinned: record.isPinned ?? true,
            optionsURL: entry.context?.optionsPageURL,
            directory: filesDirectory(of: entry))
    }

    /// Where `entry`'s files are: the folder a temporary extension was
    /// loaded from, else its copy in the library.
    private func filesDirectory(of entry: Entry) -> URL {
        entry.temporaryFolder ?? library.directory(of: entry.record.id)
    }

    /// What a temporary extension's id starts with; the loading process's
    /// pid, a `-` and its folder's hash follow.
    private static let temporaryIDPrefix = "temporary-"

    /// Deletes the storage WebKit kept for temporary extensions no running
    /// copy of this app owns: a record of this process that no extension
    /// loaded now owns, one whose pid is not a running copy of this app, and
    /// one with no pid (from before ids carried one) while no other copy
    /// runs. Decided just before the removal, so a load meanwhile keeps its own.
    private func removeOrphanedTemporaryStorage() async {
        let types = WKWebExtensionController.allExtensionDataTypes
        let found = await controller.dataRecords(ofTypes: types)
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let bundleID = Bundle.main.bundleIdentifier
        let copies = bundleID.map { NSRunningApplication.runningApplications(withBundleIdentifier: $0) } ?? []
        let othersRun = copies.contains { $0.processIdentifier != ownPID }
        let orphans = found.filter { record in
            let id = record.uniqueIdentifier
            guard id.hasPrefix(Self.temporaryIDPrefix) else { return false }
            let rest = id.dropFirst(Self.temporaryIDPrefix.count)
            guard let dash = rest.firstIndex(of: "-"), let pid = pid_t(rest[..<dash]) else { return !othersRun }
            if pid == ownPID { return entry(id) == nil }
            return !copies.contains { $0.processIdentifier == pid }
        }
        guard !orphans.isEmpty else { return }
        await withCheckedContinuation { continuation in
            controller.removeData(ofTypes: types, from: orphans) { continuation.resume() }
        }
    }

    /// Deletes the storage WebKit keeps for the extension `id` (its
    /// context's `uniqueIdentifier`), loaded or not.
    private func removeStoredData(ofID id: String) async {
        let types = WKWebExtensionController.allExtensionDataTypes
        let records = await controller.dataRecords(ofTypes: types).filter { $0.uniqueIdentifier == id }
        guard !records.isEmpty else { return }
        await withCheckedContinuation { continuation in
            controller.removeData(ofTypes: types, from: records) { continuation.resume() }
        }
    }

    /// Which sites `id` may read and change. Specific sites are `sites`'
    /// match patterns; the other modes keep the list without using it.
    /// Takes effect on every open page at once.
    public func setSiteAccess(_ id: String, _ mode: SafariExtensionSiteAccess, sites: [String]? = nil) throws {
        guard let entry = entry(id) else { throw Failure.notInstalled(id) }
        if let sites { entry.record.sites = sites }
        entry.record.siteAccess = mode
        let requested = entry.webExtension?.allRequestedMatchPatterns.map(\.string) ?? []
        let origins = SafariExtensionSettings.grantedOrigins(
            for: mode, requested: requested, sites: entry.record.sites ?? [])
        if let context = entry.context {
            for pattern in context.grantedPermissionMatchPatterns.keys {
                context.setPermissionStatus(.unknown, for: pattern)
            }
            for origin in origins {
                guard let pattern = try? WKWebExtension.MatchPattern(string: origin) else { continue }
                context.setPermissionStatus(.grantedExplicitly, for: pattern)
            }
        }
        // Written here as well as by the observers, for an extension that is off.
        entry.record.grantedOrigins = origins
        save()
        changed()
    }

    /// Whether `id` may read the `file://` pages its sites cover.
    public func setFileAccess(_ id: String, _ allowed: Bool) throws {
        guard let entry = entry(id) else { throw Failure.notInstalled(id) }
        entry.record.allowsFileAccess = allowed
        if let context = entry.context { applyFileAccess(allowed, to: context) }
        entry.record.deniedOrigins.removeAll { $0 == SafariExtensionSettings.fileURLPattern }
        save()
        changed()
    }

    /// Whether `id` runs in private browsing panes.
    public func setPrivateAccess(_ id: String, _ allowed: Bool) throws {
        guard let entry = entry(id) else { throw Failure.notInstalled(id) }
        entry.record.allowsPrivateBrowsing = allowed
        entry.context?.hasAccessToPrivateData = allowed
        save()
        changed()
    }

    /// Whether `id`'s button is on the toolbar or in its extensions menu.
    public func setPinned(_ id: String, _ pinned: Bool) throws {
        guard let entry = entry(id) else { throw Failure.notInstalled(id) }
        entry.record.isPinned = pinned
        save()
        changed()
    }

    /// Whether `id`'s button is on the toolbar.
    public func isPinned(_ id: String) -> Bool {
        entry(id)?.record.isPinned ?? true
    }

    /// The bytes `id`'s files take on disk, counted off the main thread.
    public func diskSize(of id: String) async -> Int64 {
        let directory = entry(id).map(filesDirectory(of:)) ?? library.directory(of: id)
        return await Task.detached(priority: .utility) {
            var total: Int64 = 0
            let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .isRegularFileKey]
            guard let walker = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: keys) else {
                return 0
            }
            while let url = walker.nextObject() as? URL {
                guard let values = try? url.resourceValues(forKeys: Set(keys)), values.isRegularFile == true else {
                    continue
                }
                total += Int64(values.totalFileAllocatedSize ?? 0)
            }
            return total
        }.value
    }

    // MARK: - Pages

    /// Runs the extension keyboard shortcut `event` is, if it is one.
    func performCommand(for event: NSEvent) -> Bool {
        loadedContexts.contains { $0.performCommand(for: event) }
    }

    /// The extensions' context-menu items for a page in `tab`.
    func menuItems(for tab: SafariExtensionTab) -> [NSMenuItem] {
        loadedContexts.flatMap { $0.menuItems(for: tab) }
    }

    // MARK: - Windows

    /// A pane's window adapter started (`didOpenWindow`) and its tabs with it.
    func register(_ window: SafariExtensionWindow) {
        guard !windows.contains(window) else { return }
        windows.add(window)
        controller.didOpenWindow(window)
        for tab in window.allTabs { controller.didOpenTab(tab) }
        if lastFocusedWindow == nil { noteFocus(window) }
    }

    /// A pane's window adapter is going away, its tabs with it.
    func unregister(_ window: SafariExtensionWindow) {
        guard windows.contains(window) else { return }
        for tab in window.allTabs { controller.didCloseTab(tab, windowIsClosing: true) }
        windows.remove(window)
        controller.didCloseWindow(window)
        if lastFocusedWindow === window { lastFocusedWindow = nil }
    }

    func noteFocus(_ window: SafariExtensionWindow) {
        guard windows.contains(window), lastFocusedWindow !== window else { return }
        lastFocusedWindow = window
        controller.didFocusWindow(window)
    }

    /// The pane in the key window when it is one of ours, else the last one
    /// focused.
    func focusedWindow() -> SafariExtensionWindow? {
        let all = windows.allObjects
        return all.first { $0.isInKeyWindow } ?? lastFocusedWindow ?? all.first
    }

    private static func png(_ image: NSImage?) -> Data? {
        guard let tiff = image?.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff) else { return nil }
        return bitmap.representation(using: .png, properties: [:])
    }

    fileprivate static func error(_ text: String) -> NSError {
        NSError(domain: "SafariExtensionHost", code: 1, userInfo: [NSLocalizedDescriptionKey: text])
    }
}

// MARK: - WKWebExtensionControllerDelegate

@available(macOS 15.4, *)
extension SafariExtensionHost: WKWebExtensionControllerDelegate {

    public func webExtensionController(
        _ controller: WKWebExtensionController, openWindowsFor extensionContext: WKWebExtensionContext
    ) -> [any WKWebExtensionWindow] {
        let visible = windows.allObjects.filter { $0.isVisible(to: extensionContext) }
        let focused = focusedWindow().flatMap { visible.contains($0) ? $0 : nil }
        let rest = visible.filter { $0 !== focused }
        return (focused.map { [$0] } ?? []) + rest
    }

    public func webExtensionController(
        _ controller: WKWebExtensionController, focusedWindowFor extensionContext: WKWebExtensionContext
    ) -> (any WKWebExtensionWindow)? {
        focusedWindow().flatMap { $0.isVisible(to: extensionContext) ? $0 : nil }
    }

    /// A pane has no windows of its own to open, so `windows.create` opens
    /// its pages as tabs in the window in front and answers with that.
    public func webExtensionController(
        _ controller: WKWebExtensionController,
        openNewWindowUsing configuration: WKWebExtension.WindowConfiguration,
        for extensionContext: WKWebExtensionContext,
        completionHandler: @escaping ((any WKWebExtensionWindow)?, (any Error)?) -> Void
    ) {
        guard let window = focusedWindow(), let pane = window.pane else {
            completionHandler(nil, Self.error("No Safari pane is open."))
            return
        }
        for (index, url) in configuration.tabURLs.enumerated() {
            pane.openTab(url, inBackground: index > 0 || !configuration.shouldBeFocused, closableByPage: true)
        }
        completionHandler(window, nil)
    }

    public func webExtensionController(
        _ controller: WKWebExtensionController,
        openNewTabUsing configuration: WKWebExtension.TabConfiguration,
        for extensionContext: WKWebExtensionContext,
        completionHandler: @escaping ((any WKWebExtensionTab)?, (any Error)?) -> Void
    ) {
        let window = (configuration.window as? SafariExtensionWindow) ?? focusedWindow()
        guard let window, let pane = window.pane,
              let engine = pane.openTab(
                configuration.url, inBackground: !configuration.shouldBeActive, closableByPage: true) else {
            completionHandler(nil, Self.error("No Safari pane is open."))
            return
        }
        completionHandler(window.tab(for: engine), nil)
    }

    public func webExtensionController(
        _ controller: WKWebExtensionController,
        openOptionsPageFor extensionContext: WKWebExtensionContext,
        completionHandler: @escaping ((any Error)?) -> Void
    ) {
        guard let url = extensionContext.optionsPageURL else {
            completionHandler(Self.error("The extension has no options page."))
            return
        }
        guard let pane = focusedWindow()?.pane else {
            completionHandler(Self.error("No Safari pane is open."))
            return
        }
        pane.openTab(url, inBackground: false)
        completionHandler(nil)
    }

    /// `permissions.request`: the extension asks, the person answers.
    public func webExtensionController(
        _ controller: WKWebExtensionController,
        promptForPermissions permissions: Set<WKWebExtension.Permission>,
        in tab: (any WKWebExtensionTab)?,
        for extensionContext: WKWebExtensionContext,
        completionHandler: @escaping (Set<WKWebExtension.Permission>, Date?) -> Void
    ) {
        let names = permissions.map(\.rawValue).sorted()
        ask(extensionContext, toUse: "use " + names.joined(separator: ", "), in: tab) { allowed in
            completionHandler(allowed ? permissions : [], nil)
        }
    }

    public func webExtensionController(
        _ controller: WKWebExtensionController,
        promptForPermissionToAccess urls: Set<URL>,
        in tab: (any WKWebExtensionTab)?,
        for extensionContext: WKWebExtensionContext,
        completionHandler: @escaping (Set<URL>, Date?) -> Void
    ) {
        let hosts = Set(urls.compactMap(\.host)).sorted()
        let what = hosts.isEmpty ? "this page" : hosts.joined(separator: ", ")
        ask(extensionContext, toUse: "read and change \(what)", in: tab) { allowed in
            completionHandler(allowed ? urls : [], nil)
        }
    }

    public func webExtensionController(
        _ controller: WKWebExtensionController,
        promptForPermissionMatchPatterns matchPatterns: Set<WKWebExtension.MatchPattern>,
        in tab: (any WKWebExtensionTab)?,
        for extensionContext: WKWebExtensionContext,
        completionHandler: @escaping (Set<WKWebExtension.MatchPattern>, Date?) -> Void
    ) {
        let sites = matchPatterns.map(\.string).sorted().joined(separator: ", ")
        ask(extensionContext, toUse: "read and change pages on \(sites)", in: tab) { allowed in
            completionHandler(allowed ? matchPatterns : [], nil)
        }
    }

    public func webExtensionController(
        _ controller: WKWebExtensionController,
        didUpdate action: WKWebExtension.Action,
        forExtensionContext context: WKWebExtensionContext
    ) {
        actionsChanged()
    }

    public func webExtensionController(
        _ controller: WKWebExtensionController,
        presentActionPopup action: WKWebExtension.Action,
        for context: WKWebExtensionContext,
        completionHandler: @escaping ((any Error)?) -> Void
    ) {
        guard let toolbar = focusedWindow()?.toolbar, toolbar.presentPopup(for: action) else {
            completionHandler(Self.error("There is no toolbar to show the popup from."))
            return
        }
        completionHandler(nil)
    }

    /// Native messaging talks to an app Chrome would have installed beside
    /// it; there is none here. A Debug build answers one name,
    /// `probeLogApplicationID`, by logging the message: how a test
    /// extension (`testing/extensions/probe`) reports what it saw where
    /// `dev.py logs` reads it, since an extension's own console reaches no
    /// log. Every other name, in every build, is refused.
    public func webExtensionController(
        _ controller: WKWebExtensionController,
        sendMessage message: Any,
        toApplicationWithIdentifier applicationIdentifier: String?,
        for extensionContext: WKWebExtensionContext,
        replyHandler: @escaping (Any?, (any Error)?) -> Void
    ) {
        #if DEBUG
        if applicationIdentifier == Self.probeLogApplicationID {
            let name = extensionContext.webExtension.displayName ?? extensionContext.uniqueIdentifier
            logger.notice("probe \(name, privacy: .public): \(Self.json(message), privacy: .public)")
            replyHandler(["logged": true], nil)
            return
        }
        #endif
        replyHandler(nil, Self.error("Native messaging is not supported."))
    }

    /// The native-messaging name a Debug build logs instead of refusing.
    public static let probeLogApplicationID = "com.agenticdevelopmentstudio.probe-log"

    /// `value` as compact JSON, or its description when it is not JSON.
    nonisolated static func json(_ value: Any) -> String {
        guard JSONSerialization.isValidJSONObject(value),
              let data = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]),
              let text = String(data: data, encoding: .utf8) else { return String(describing: value) }
        return text
    }

    public func webExtensionController(
        _ controller: WKWebExtensionController,
        connectUsing port: WKWebExtension.MessagePort,
        for extensionContext: WKWebExtensionContext,
        completionHandler: @escaping ((any Error)?) -> Void
    ) {
        completionHandler(Self.error("Native messaging is not supported."))
    }

    /// One permission question, as a sheet on the window the request came
    /// from (or the one in front); refused when there is no window to ask on.
    private func ask(
        _ context: WKWebExtensionContext, toUse what: String, in tab: (any WKWebExtensionTab)?,
        answer: @escaping (Bool) -> Void
    ) {
        let window = (tab as? SafariExtensionTab)?.window?.nsWindow ?? focusedWindow()?.nsWindow
        guard let window else {
            answer(false)
            return
        }
        let name = context.webExtension.displayName ?? "An extension"
        let alert = NSAlert()
        alert.messageText = "Allow “\(name)” to \(what)?"
        alert.icon = context.webExtension.icon(for: CGSize(width: 64, height: 64))
        alert.addButton(withTitle: "Allow")
        alert.addButton(withTitle: "Don’t Allow")
        alert.beginSheetModal(for: window) { response in
            answer(response == .alertFirstButtonReturn)
        }
    }
}
