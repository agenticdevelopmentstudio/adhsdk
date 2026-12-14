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
        let transfer = RetainingTransfer(download: download)
        let key = ObjectIdentifier(transfer)
        Self.webViews[key] = webView
        transfer.onRelease = { Self.webViews[key] = nil }
        return transfer
    }

    /// A `WKDownload` transfer that lets its webview go once the download
    /// has ended or been canceled.
    private final class RetainingTransfer: WebKitDownloadTransfer {
        var onRelease: (() -> Void)?

        private func release() {
            let release = onRelease
            onRelease = nil
            // After the delegate call returns, so WebKit is done with it.
            Task { @MainActor in release?() }
        }

        override func cancel(completion: @escaping @MainActor () -> Void) {
            // Held until the engine lets go, so the webview goes after it.
            super.cancel {
                completion()
                self.release()
            }
        }

        override func downloadDidFinish(_ download: WKDownload) {
            super.downloadDidFinish(download)
            release()
        }

        override func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
            super.download(download, didFailWithError: error, resumeData: resumeData)
            release()
        }
    }
}
