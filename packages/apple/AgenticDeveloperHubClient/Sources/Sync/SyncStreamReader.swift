#if canImport(FoundationEssentials)
import FoundationEssentials
#else
import Foundation
#endif

/// A wake-up the backend's `GET /sync/stream` can send.
///
/// - `stale`: something changed server-side; pull now.
/// - `ready`: the server has no change hub; it sends this once and ends the
///   stream, so the client should fall back to polling.
public enum SyncStreamSignal: Sendable, Equatable {
    case stale
    case ready
}

/// Line-based Server-Sent Events reader for the sync stream.
///
/// Feed it one line at a time (a stray trailing CR is tolerated), or feed it
/// chunks of text as they arrive with `feed(text:)`, which holds a partial
/// line until its terminator comes. A blank line ends an event block and yields the signal, if the block's `event:`
/// name is one we know. Comment lines (leading `:`), unknown events and
/// unknown fields are ignored; multi-line `data:` is accepted and discarded
/// (the wake-up payloads are `{}`).
public struct SyncStreamReader: Sendable {
    private var eventName: String?
    private var sawField = false
    /// The unterminated tail of the last chunk given to `feed(text:)`.
    private var pending = ""
    /// The last chunk ended in CR, so an LF opening the next one is the
    /// second half of a CRLF, not a line of its own.
    private var previousWasCR = false

    public init() {}

    /// Feeds one line; returns a signal when the line completes a block.
    public mutating func feed(line rawLine: String) -> SyncStreamSignal? {
        var line = Substring(rawLine)
        while line.last == "\r" || line.last == "\n" { line = line.dropLast() }
        if line.isEmpty { return flush() }
        if line.first == ":" { return nil }
        sawField = true
        let name: Substring
        var value: Substring = ""
        if let colon = line.firstIndex(of: ":") {
            name = line[line.startIndex..<colon]
            value = line[line.index(after: colon)...]
            if value.first == " " { value = value.dropFirst() }
        } else {
            name = line
        }
        if name == "event" { eventName = String(value) }
        return nil
    }

    /// Call at end of input: a partial last line, and a final block with no
    /// trailing blank line, still count.
    public mutating func finish() -> SyncStreamSignal? {
        if !pending.isEmpty {
            let line = pending
            pending = ""
            if let signal = feed(line: line) { return signal }
        }
        previousWasCR = false
        return flush()
    }

    /// Feeds a chunk of text, splitting on LF / CRLF / CR. Only complete
    /// lines are fed; an unterminated tail waits for the next chunk (or
    /// `finish()`), and a CRLF split across two chunks is one line break.
    public mutating func feed(text: String) -> [SyncStreamSignal] {
        var signals: [SyncStreamSignal] = []
        for scalar in text.unicodeScalars {
            if scalar == "\n" && previousWasCR { previousWasCR = false; continue }
            previousWasCR = scalar == "\r"
            if scalar == "\n" || scalar == "\r" {
                let line = pending
                pending = ""
                if let signal = feed(line: line) { signals.append(signal) }
            } else {
                pending.unicodeScalars.append(scalar)
            }
        }
        return signals
    }

    private mutating func flush() -> SyncStreamSignal? {
        defer { eventName = nil; sawField = false }
        guard sawField else { return nil }
        switch eventName {
        case "stale": return .stale
        case "ready": return .ready
        default: return nil
        }
    }
}
