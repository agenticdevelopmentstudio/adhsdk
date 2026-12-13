//
//  BrowserDownloadTransfer.swift
//  AgenticDeveloperHubSDK
//

import Foundation
import WebKit

/// What the download manager is told by one transfer: where to write it, and
/// how it ended.
@MainActor
public protocol BrowserDownloadTransferDelegate: AnyObject {
    /// Where to write the file the server suggested `suggestedFilename` for;
    /// `nil` refuses the download.
    func transfer(_ transfer: BrowserDownloadTransfer, destinationFor suggestedFilename: String) async -> URL?
    func transferDidFinish(_ transfer: BrowserDownloadTransfer)
    func transfer(_ transfer: BrowserDownloadTransfer, didFailWith error: Error)
}

/// One file being fetched, as the download manager sees it: a `WKDownload`
/// in the app (``WebKitDownloadTransfer``), a scripted stand-in in a test.
///
/// The manager holds the transfer, and the transfer holds the engine's
/// download, so nothing about the tab, pane, engine or window that started
/// it keeps it alive or ends it (`dependency-injection`).
@MainActor
public protocol BrowserDownloadTransfer: AnyObject {
    /// The address the download came from.
    var sourceURL: URL? { get }
    /// Bytes so far (`completedUnitCount`) and the announced size
    /// (`totalUnitCount`, `-1` or `0` when none was announced).
    var progress: Progress { get }
    var delegate: BrowserDownloadTransferDelegate? { get set }
    /// Stops the transfer; `completion` runs once the engine has let go of
    /// the file, so a partial file can be removed after it.
    func cancel(completion: @escaping @MainActor () -> Void)
}

/// A `WKDownload` as a ``BrowserDownloadTransfer``: it becomes the download's
/// delegate and forwards what the manager needs.
@MainActor
public final class WebKitDownloadTransfer: NSObject, BrowserDownloadTransfer, WKDownloadDelegate {
    public let download: WKDownload
    public weak var delegate: BrowserDownloadTransferDelegate?

    public init(download: WKDownload) {
        self.download = download
        super.init()
        download.delegate = self
    }

    public var sourceURL: URL? { download.originalRequest?.url }
    public var progress: Progress { download.progress }

    public func cancel(completion: @escaping @MainActor () -> Void) {
        download.cancel { _ in
            Task { @MainActor in completion() }
        }
    }

    public func download(
        _ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String
    ) async -> URL? {
        await delegate?.transfer(self, destinationFor: suggestedFilename)
    }

    public func downloadDidFinish(_ download: WKDownload) {
        delegate?.transferDidFinish(self)
    }

    public func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        delegate?.transfer(self, didFailWith: error)
    }
}
