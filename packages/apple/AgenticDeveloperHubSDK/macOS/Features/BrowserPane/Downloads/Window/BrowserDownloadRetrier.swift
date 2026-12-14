//
//  BrowserDownloadRetrier.swift
//  AgenticDeveloperHubSDK
//

import AppKit
import os
import WebKit
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKDatabase

/// The Downloads window's `Retry`: downloads an entry's address again, as a
/// new download the manager owns and the history records as a new entry,
/// saved where the Download Folder setting says (asked on the Downloads
/// window when the settings say to ask).
///
/// No tab is involved, so the transfer comes from a webview of its own on
/// the global website data store (the cookies a normal tab sends), held only
/// until its download ends. The transfer's source is injected
/// (`dependency-injection`), so a test drives a fake one.
@MainActor
public final class BrowserDownloadRetrier {

    /// Starts fetching `url`, handing back the transfer, or `nil` when it
    /// could not be started.
    public typealias StartTransfer = @MainActor (URL) async -> BrowserDownloadTransfer?

    private static let logger = Logger(subsystem: "AgenticDeveloperHubSDK", category: "BrowserDownloads")

    private let manager: BrowserDownloadManager
    private let history: (any BrowserDownloadsStoring)?
    private let settings: SettingsStore
    private let startTransfer: StartTransfer
    /// The window a save sheet is asked on.
    var sheetWindow: () -> NSWindow? = { nil }

    public init(
        history: (any BrowserDownloadsStoring)?,
        manager: BrowserDownloadManager = .shared,
        settings: SettingsStore = UserSettings.shared,
        startTransfer: StartTransfer? = nil
    ) {
        self.history = history
        self.manager = manager
        self.settings = settings
        self.startTransfer = startTransfer ?? Self.webKitTransfer
    }

    /// Downloads `url` again; returns the new download's id, or `nil` when no
    /// transfer could be started.
    @discardableResult
    public func retry(_ url: URL) async -> UUID? {
        guard let transfer = await startTransfer(url) else {
            Self.logger.error("browser download retry not started for \(url.host ?? "", privacy: .public)")
            return nil
        }
        let settings = settings
        return manager.adopt(transfer, history: history, destination: { [weak self] name in
            // With the window gone, the folder (or a refusal when asking).
            guard let self else {
                return WebBrowserPaneViewController.folderDestination(named: name, settings: settings)
            }
            return await self.destination(named: name)
        })
    }

    /// A fresh name in the Download Folder, or, when the settings say to ask,
    /// the save sheet on the Downloads window (refused with no window).
    private func destination(named name: String) async -> URL? {
        guard settings.get(UserSettings.browserAsksDownloadLocation) else {
            return WebBrowserPaneViewController.folderDestination(named: name, settings: settings)
        }
        guard let window = sheetWindow() else { return nil }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = name
        panel.directoryURL = BrowserSettings.downloadDirectory(in: settings)
        panel.canCreateDirectories = true
        guard await panel.beginSheetModal(for: window) == .OK, let chosen = panel.url else { return nil }
        if FileManager.default.fileExists(atPath: chosen.path) {
            do { try FileManager.default.removeItem(at: chosen) } catch { return nil }
        }
        return chosen
    }

    // MARK: - WebKit

    /// The webviews behind running retries, released when their download ends.
    private static var webViews: [ObjectIdentifier: WKWebView] = [:]

    private static func webKitTransfer(_ url: URL) async -> BrowserDownloadTransfer? {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        let webView = WKWebView(frame: .zero, configuration: configuration)
        let download = await webView.startDownload(using: URLRequest(url: url))
        let key = ObjectIdentifier(webView)
        Self.webViews[key] = webView
        return RetainingTransfer(wrapping: WebKitDownloadTransfer(download: download)) {
            Self.webViews[key] = nil
        }
    }
}

/// A transfer that lets something go (the retry's webview) once its download
/// is over, however it ends: finished, failed, canceled, or refused a
/// destination.
///
/// A refusal is the case that is easy to miss. When the save sheet is
/// dismissed, or asking is on with no window to ask on, the manager ends the
/// download as canceled and lets the transfer go without canceling it, so no
/// cancel and no failure ever reaches the transfer: the engine was simply
/// told `nil`. Answering `nil` is therefore itself the end, and this is the
/// one place every path goes through, a cancel while the destination was
/// being chosen included (the manager answers `nil` then too).
///
/// It wraps any ``BrowserDownloadTransfer`` and sits between it and the
/// manager, so a test drives it over a fake (`dependency-injection`).
@MainActor
final class RetainingTransfer: BrowserDownloadTransfer, BrowserDownloadTransferDelegate {
    private let wrapped: BrowserDownloadTransfer
    private var onRelease: (@MainActor () -> Void)?
    /// Set by ``cancel(completion:)``: the release then waits for the
    /// engine to let go, whatever the wrapped transfer reports meanwhile.
    private var isCanceling = false
    weak var delegate: BrowserDownloadTransferDelegate?

    init(wrapping wrapped: BrowserDownloadTransfer, onRelease: @escaping @MainActor () -> Void) {
        self.wrapped = wrapped
        self.onRelease = onRelease
        wrapped.delegate = self
    }

    var sourceURL: URL? { wrapped.sourceURL }
    var progress: Progress { wrapped.progress }

    private func release() {
        guard let release = onRelease else { return }
        onRelease = nil
        // After the delegate call returns, so the engine is done with it.
        Task { @MainActor in release() }
    }

    func cancel(completion: @escaping @MainActor () -> Void) {
        isCanceling = true
        // Held until the engine lets go, so the webview goes after it.
        wrapped.cancel {
            completion()
            self.release()
        }
    }

    func transfer(_ transfer: BrowserDownloadTransfer, destinationFor suggestedFilename: String) async -> URL? {
        let url = await delegate?.transfer(self, destinationFor: suggestedFilename)
        if url == nil, !isCanceling { release() }
        return url
    }

    func transferDidFinish(_ transfer: BrowserDownloadTransfer) {
        delegate?.transferDidFinish(self)
        if !isCanceling { release() }
    }

    func transfer(_ transfer: BrowserDownloadTransfer, didFailWith error: Error) {
        delegate?.transfer(self, didFailWith: error)
        if !isCanceling { release() }
    }
}
