//
//  BrowserDownloadCardContent.swift
//  AgenticDeveloperHubSDK
//

import Foundation
import AgenticDeveloperHubSDKDatabase

/// What one card of the Downloads window shows for an entry, decided apart
/// from the view so every rule (which buttons, struck through or a link, the
/// `From` line, the status words) is a unit test.
public struct BrowserDownloadCardContent: Equatable, Sendable {

    /// The buttons on a card's right, left to right.
    public enum Button: String, Equatable, Sendable, CaseIterable {
        case copyLink = "copy-link"
        case showInFolder = "show-in-folder"
        case more
        case cancel
        case remove

        /// The control's accessibility identifier.
        public var accessibilityID: String { "browser-downloads.\(rawValue)" }

        /// The control's accessibility label and tooltip.
        public var label: String {
            switch self {
            case .copyLink: "Copy Link"
            case .showInFolder: "Show in Folder"
            case .more: "More Actions"
            case .cancel: "Cancel Download"
            case .remove: "Remove from List"
            }
        }
    }

    /// The card's icon.
    public enum Icon: Equatable, Sendable {
        /// The file's own icon, or its type's when it is not on disk.
        case file(path: String?, fileName: String)
        /// A canceled or failed download.
        case warning
    }

    public let id: UUID
    public let fileName: String
    public let icon: Icon
    /// The name is a link that opens the file: a finished download whose
    /// file is still there.
    public let nameIsLink: Bool
    /// The name is struck through: canceled, failed, or finished with the
    /// file gone.
    public let nameIsStruckThrough: Bool
    /// `From <origin>`, or `nil` when the source is not known.
    public let fromLine: String?
    /// `Canceled`, `Failed`, the bytes so far of a running one, or `nil`.
    public let status: String?
    /// The progress bar of a running download: `nil` when it is not running,
    /// `.some(nil)` when its size is unknown (indeterminate).
    public let progress: Double??
    public let buttons: [Button]
    /// The address Copy Link copies and Retry downloads again.
    public let sourceURL: URL?
    /// The file Open and Show in Folder act on.
    public let fileURL: URL?

    /// - Parameter fileExists: Whether a path is on disk; injected so a test
    ///   decides it.
    public init(
        entry: BrowserDownloadEntry,
        fileExists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }
    ) {
        id = entry.id
        fileName = entry.fileName
        sourceURL = entry.sourceURL
        fromLine = Self.origin(of: entry.sourceURL).map { "From \($0)" }
        let fileURL = entry.destinationPath.map { URL(fileURLWithPath: $0) }
        self.fileURL = fileURL
        switch entry.state {
        case .finished:
            let present = entry.destinationPath.map(fileExists) ?? false
            icon = .file(path: present ? entry.destinationPath : nil, fileName: entry.fileName)
            nameIsLink = present
            nameIsStruckThrough = !present
            status = present ? nil : "Deleted"
            progress = nil
            buttons = [.copyLink, .showInFolder, .remove]
        case .canceled, .failed:
            icon = .warning
            nameIsLink = false
            nameIsStruckThrough = true
            status = entry.state == .canceled ? "Canceled" : "Failed"
            progress = nil
            buttons = [.copyLink, .more, .remove]
        case .running:
            icon = .file(path: nil, fileName: entry.fileName)
            nameIsLink = false
            nameIsStruckThrough = false
            status = Self.progressText(received: entry.receivedBytes, expected: entry.expectedBytes)
            progress = .some(entry.fractionCompleted)
            buttons = [.copyLink, .cancel]
        }
    }

    /// The source's origin as a person reads it: its host, with the port when
    /// it is not the scheme's default; `nil` without a host.
    public static func origin(of url: URL?) -> String? {
        guard let url, let host = url.host(percentEncoded: false), !host.isEmpty else { return nil }
        if let port = url.port { return "\(host):\(port)" }
        return host
    }

    /// `1.2 MB of 5 MB`, or `1.2 MB` while the size is unknown.
    public static func progressText(received: Int64, expected: Int64?) -> String {
        let done = ByteCountFormatter.string(fromByteCount: received, countStyle: .file)
        guard let expected, expected > 0 else { return done }
        return "\(done) of \(ByteCountFormatter.string(fromByteCount: expected, countStyle: .file))"
    }
}
