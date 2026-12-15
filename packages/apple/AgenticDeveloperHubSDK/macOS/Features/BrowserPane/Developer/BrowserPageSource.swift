//
//  BrowserPageSource.swift
//  AgenticDeveloperHubSDK
//

import Foundation

/// The HTML a page was served, as text: what the Developer menu's Show Page
/// Source opens in a new tab.
///
/// The bytes come from the page's web archive (`WKWebView.createWebArchiveData`,
/// public API), whose main resource is the document exactly as it arrived, not
/// the DOM scripts have changed since. They are decoded with the encoding the
/// archive records and written to a `.txt` file, which a web view shows as
/// plain text rather than rendering it.
enum BrowserPageSource {

    enum Failure: Error, Equatable {
        /// The archive is not a property list with a main resource's data.
        case noMainResource
        /// The bytes are not text in the recorded encoding or in UTF-8.
        case undecodable
        /// The main resource is not text (an image, a PDF, a download): its
        /// MIME type, so the log says what was refused.
        case notText(String)
    }

    /// Whether a main resource of `mimeType` is text a source view can show:
    /// any `text/` type, XML and JSON (`+xml`, `+json` suffixes included) and
    /// JavaScript. A missing type is taken as text, since WebKit records one
    /// for every loaded page and the bytes decide below.
    static func isText(mimeType: String?) -> Bool {
        guard let raw = mimeType?.split(separator: ";").first else { return true }
        let type = raw.trimmingCharacters(in: .whitespaces).lowercased()
        if type.isEmpty || type.hasPrefix("text/") { return true }
        if type.hasSuffix("+xml") || type.hasSuffix("+json") { return true }
        return ["application/xml", "application/json", "application/javascript",
                "application/ecmascript", "application/x-javascript"].contains(type)
    }

    /// The main resource's bytes and the IANA name of their encoding, from a
    /// web archive's property list. Throws `notText` when the archive records
    /// a MIME type that is not text, so an image or a PDF is refused rather
    /// than decoded as Latin-1 garbage.
    static func mainResource(fromWebArchive archive: Data) throws -> (data: Data, encoding: String?) {
        guard let plist = try? PropertyListSerialization.propertyList(from: archive, format: nil),
              let root = plist as? [String: Any],
              let main = root["WebMainResource"] as? [String: Any],
              let data = main["WebResourceData"] as? Data
        else { throw Failure.noMainResource }
        let mimeType = main["WebResourceMIMEType"] as? String
        guard isText(mimeType: mimeType) else { throw Failure.notText(mimeType ?? "") }
        return (data, main["WebResourceTextEncodingName"] as? String)
    }

    /// `data` as text: in the IANA encoding named, else UTF-8, else Latin-1
    /// (which decodes any bytes, so a page in an unnamed legacy encoding still
    /// shows).
    static func text(from data: Data, encodingName: String?) throws -> String {
        if let name = encodingName {
            let cfEncoding = CFStringConvertIANACharSetNameToEncoding(name as CFString)
            if cfEncoding != kCFStringEncodingInvalidId {
                let encoding = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cfEncoding))
                if let text = String(data: data, encoding: encoding) { return text }
            }
        }
        if let text = String(data: data, encoding: .utf8) { return text }
        if let text = String(data: data, encoding: .isoLatin1) { return text }
        throw Failure.undecodable
    }

    /// The text of a web archive's main resource.
    static func text(fromWebArchive archive: Data) throws -> String {
        let resource = try mainResource(fromWebArchive: archive)
        return try text(from: resource.data, encodingName: resource.encoding)
    }

    /// The file name a page's source is written under: the page's host (or
    /// "page" when it has none) and "Source", as `.txt`, so the tab is
    /// titled by the page it shows.
    static func fileName(for url: URL?) -> String {
        let host = url?.host(percentEncoded: false).flatMap { $0.isEmpty ? nil : $0 } ?? "page"
        let safe = host.map { $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" ? $0 : "_" }
        return "\(String(safe)) Source.txt"
    }

    /// Writes `text` under `directory` (created when missing) in a folder of
    /// its own, so two sources of one host never overwrite each other, and
    /// returns the file.
    static func write(_ text: String, for url: URL?, in directory: URL) throws -> URL {
        let folder = directory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: fileName(for: url), directoryHint: .notDirectory)
        // A file URL carries no charset, so the UTF-8 byte order mark is what
        // tells WebKit how to read the text.
        try (utf8ByteOrderMark + Data(text.utf8)).write(to: file, options: .atomic)
        return file
    }

    static let utf8ByteOrderMark = Data([0xEF, 0xBB, 0xBF])

    /// Where page sources are written: a folder in the process's temporary
    /// directory, which the system clears.
    static var defaultDirectory: URL {
        FileManager.default.temporaryDirectory.appending(path: "Page Source", directoryHint: .isDirectory)
    }
}
