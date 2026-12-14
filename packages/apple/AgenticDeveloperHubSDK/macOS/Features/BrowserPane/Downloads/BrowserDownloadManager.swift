//
//  BrowserDownloadManager.swift
//  AgenticDeveloperHubSDK
//

import Foundation
import os
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKDatabase

extension BrowserDownloadEntry {
    /// The fraction done, `nil` while the size is unknown (indeterminate).
    public var fractionCompleted: Double? {
        guard let expectedBytes, expectedBytes > 0 else { return nil }
        return min(1, Double(receivedBytes) / Double(expectedBytes))
    }

    /// Whether the size is unknown, so progress can only be shown as
    /// indeterminate.
    public var isIndeterminate: Bool { fractionCompleted == nil }
}

/// Owns every download the browser panes start, apart from the tab, pane,
/// engine and window that started it.
///
/// An engine hands each `WKDownload` it produces to its pane, and the pane
/// hands it here (``adopt(_:history:destination:onEnd:)``), wrapped as a
/// ``BrowserDownloadTransfer``. From then on the manager holds it: closing
/// the tab or the window, rebuilding the engine, or a popup tab that became
/// the download going away, ends nothing. A download ends only when it
/// finishes, fails, or is canceled through ``cancel(id:)``.
///
/// While one runs, the manager reports its progress (bytes received, the
/// expected size when the server announced one) to observers, and writes its
/// entry to the history store the pane was given: when it starts, when its
/// destination is chosen, and when it ends. A pane given no store (the
/// Kitchen's) records nothing; its downloads are still owned here.
///
/// One per process (``shared``), because a download outlives every window;
/// tests make their own.
@MainActor
public final class BrowserDownloadManager {

    public static let shared = BrowserDownloadManager()

    /// Posted on the main thread, with the manager as its object, whenever a
    /// running download changes: adopted, progressed, ended. The changed
    /// entry is under ``entryUserInfoKey``.
    public static let didChangeNotification = Notification.Name("BrowserDownloadManager.didChange")
    public static let entryUserInfoKey = "entry"

    private let logger = Logger(subsystem: "AgenticDeveloperHubSDK", category: "BrowserDownloads")
    private let fileManager: FileManager
    private let now: () -> Date

    /// One running download.
    private final class Record {
        var entry: BrowserDownloadEntry
        let transfer: BrowserDownloadTransfer
        let history: (any BrowserDownloadsStoring)?
        let destination: @MainActor (String) async -> URL?
        let onEnd: (@MainActor (BrowserDownloadEntry) -> Void)?
        var observations: [NSKeyValueObservation] = []
        /// Where the engine writes while the user's chosen file
        /// (`entry.destinationPath`) already exists: a hidden sibling, moved
        /// over that file only once the download has finished. `nil` when
        /// the engine writes the chosen path itself.
        var temporaryPath: String?

        /// The file the engine is writing, the one to remove if it never
        /// finishes.
        var writingPath: String? { temporaryPath ?? entry.destinationPath }

        init(
            entry: BrowserDownloadEntry, transfer: BrowserDownloadTransfer,
            history: (any BrowserDownloadsStoring)?,
            destination: @escaping @MainActor (String) async -> URL?,
            onEnd: (@MainActor (BrowserDownloadEntry) -> Void)?
        ) {
            self.entry = entry
            self.transfer = transfer
            self.history = history
            self.destination = destination
            self.onEnd = onEnd
        }
    }

    /// Running downloads by id, and the same by transfer, for the transfer's
    /// callbacks.
    private var records: [UUID: Record] = [:]
    private var idsByTransfer: [ObjectIdentifier: UUID] = [:]
    /// Adoption order, so ``running`` lists oldest first.
    private var order: [UUID] = []

    private var observers: [UUID: @MainActor (BrowserDownloadEntry) -> Void] = [:]

    /// The last history write, so writes for one download land in the order
    /// they were made: an end written before its start would be overwritten.
    private var lastWrite: Task<Void, Never>?

    public init(fileManager: FileManager = .default, now: @escaping () -> Date = Date.init) {
        self.fileManager = fileManager
        self.now = now
    }

    // MARK: - Reading

    /// The downloads running now, oldest first.
    public var running: [BrowserDownloadEntry] { order.compactMap { records[$0]?.entry } }

    /// A running download's entry; `nil` once it has ended.
    public func entry(id: UUID) -> BrowserDownloadEntry? { records[id]?.entry }

    public var hasRunningDownloads: Bool { !records.isEmpty }

    /// The transfer behind a running download. For tests.
    func transferForTesting(id: UUID) -> BrowserDownloadTransfer? { records[id]?.transfer }

    // MARK: - Observing

    /// A registration from ``addObserver(_:)``; ``cancel()`` (or letting it
    /// go) ends it.
    @MainActor
    public final class Observation {
        private let onCancel: @MainActor () -> Void
        private var isCancelled = false
        fileprivate init(onCancel: @escaping @MainActor () -> Void) { self.onCancel = onCancel }
        public func cancel() {
            guard !isCancelled else { return }
            isCancelled = true
            onCancel()
        }
        isolated deinit { cancel() }
    }

    /// Calls `handler` with a download's entry each time it changes: adopted,
    /// progressed, destination chosen, ended. Held for as long as the
    /// returned observation is.
    public func addObserver(_ handler: @escaping @MainActor (BrowserDownloadEntry) -> Void) -> Observation {
        let key = UUID()
        observers[key] = handler
        return Observation { [weak self] in
            _ = self?.observers.removeValue(forKey: key)
        }
    }

    private func publish(_ entry: BrowserDownloadEntry) {
        for handler in observers.values { handler(entry) }
        NotificationCenter.default.post(
            name: Self.didChangeNotification, object: self, userInfo: [Self.entryUserInfoKey: entry])
    }

    // MARK: - Adopting

    /// Takes `transfer` over: the manager becomes its delegate and holds it
    /// until it ends.
    ///
    /// - Parameters:
    ///   - history: Where its entry is written; `nil` records nothing.
    ///   - destination: Where to write the file the server suggested a name
    ///     for; `nil` refuses it, which records it as canceled. The pane's
    ///     own choice (its folder, or the save panel) while it is there.
    ///   - onEnd: Told the final entry once it has ended.
    /// - Returns: The download's id.
    @discardableResult
    public func adopt(
        _ transfer: BrowserDownloadTransfer,
        history: (any BrowserDownloadsStoring)?,
        destination: @escaping @MainActor (String) async -> URL?,
        onEnd: (@MainActor (BrowserDownloadEntry) -> Void)? = nil
    ) -> UUID {
        let source = transfer.sourceURL
        let name = source?.lastPathComponent.isEmpty == false ? source!.lastPathComponent : "download"
        let entry = BrowserDownloadEntry(fileName: name, sourceURL: source, startedAt: now())
        let record = Record(
            entry: entry, transfer: transfer, history: history, destination: destination, onEnd: onEnd)
        records[entry.id] = record
        idsByTransfer[ObjectIdentifier(transfer)] = entry.id
        order.append(entry.id)
        transfer.delegate = self
        observeProgress(of: record)
        logger.info("browser download started from \(source?.host ?? "", privacy: .public)")
        write(entry, to: history)
        publish(entry)
        return entry.id
    }

    /// Follows the transfer's byte counts. `Progress` reports on whatever
    /// thread moved it, so each change comes back to the main actor.
    private func observeProgress(of record: Record) {
        let id = record.entry.id
        let progress = record.transfer.progress
        let handler: @Sendable (Progress, NSKeyValueObservedChange<Int64>) -> Void = { [weak self] progress, _ in
            let received = progress.completedUnitCount
            let total = progress.totalUnitCount
            Task { @MainActor [weak self] in self?.progressed(id: id, received: received, total: total) }
        }
        record.observations = [
            progress.observe(\.completedUnitCount, options: [.initial, .new], changeHandler: handler),
            progress.observe(\.totalUnitCount, options: [.new], changeHandler: handler)
        ]
    }

    private func progressed(id: UUID, received: Int64, total: Int64) {
        guard let record = records[id] else { return }
        let expected: Int64? = total > 0 ? total : nil
        guard record.entry.receivedBytes != received || record.entry.expectedBytes != expected else { return }
        record.entry.receivedBytes = received
        record.entry.expectedBytes = expected
        publish(record.entry)
    }

    // MARK: - Canceling

    /// Cancels the running download `id`, and only it: its entry becomes
    /// canceled and its partial file is removed once the engine lets go of
    /// it. An id that is not running (unknown, or already ended) changes
    /// nothing.
    public func cancel(id: UUID) {
        guard let record = records[id] else { return }
        let transfer = record.transfer
        let partial = record.writingPath
        end(record, as: .canceled)
        transfer.cancel { [weak self] in
            self?.removePartialFile(at: partial)
        }
    }

    /// Cancels every running download (quitting).
    public func cancelAll() {
        for id in order { cancel(id: id) }
    }

    // MARK: - Ending

    private func end(_ record: Record, as state: BrowserDownloadState) {
        let id = record.entry.id
        records[id] = nil
        idsByTransfer[ObjectIdentifier(record.transfer)] = nil
        order.removeAll { $0 == id }
        record.observations.removeAll()
        record.transfer.delegate = nil
        let progress = record.transfer.progress
        record.entry.receivedBytes = max(record.entry.receivedBytes, progress.completedUnitCount)
        if progress.totalUnitCount > 0 { record.entry.expectedBytes = progress.totalUnitCount }
        if state == .finished, let path = record.entry.destinationPath,
           let size = (try? fileManager.attributesOfItem(atPath: path))?[.size] as? NSNumber {
            record.entry.receivedBytes = size.int64Value
        }
        record.entry.state = state
        record.entry.endedAt = now()
        let host = record.entry.sourceURL?.host ?? ""
        logger.info("browser download \(state.rawValue, privacy: .public) from \(host, privacy: .public)")
        write(record.entry, to: record.history)
        publish(record.entry)
        record.onEnd?(record.entry)
    }

    /// A file the download was writing and did not finish. It is either a
    /// fresh name chosen for it, or the temporary sibling written in place of
    /// a file the user agreed to replace, so nothing else is there to lose:
    /// the replaced file is still where it was.
    private func removePartialFile(at path: String?) {
        guard let path, fileManager.fileExists(atPath: path) else { return }
        do {
            try fileManager.removeItem(atPath: path)
        } catch {
            logger.error("browser download left a partial file: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// A hidden sibling of `final`, in the same folder (so the finished move
    /// is a rename on one volume), that no other download can be given.
    private func temporarySibling(of final: URL) -> URL {
        final.deletingLastPathComponent()
            .appendingPathComponent(".\(final.lastPathComponent).\(UUID().uuidString).download")
    }

    /// Puts the finished `temporary` file at `final`, replacing the file the
    /// user chose to replace in one step, so that file is lost only once the
    /// new one is whole. A failure leaves `final` as it was.
    private func installFinishedFile(_ temporary: String, at final: String) throws {
        let temporaryURL = URL(fileURLWithPath: temporary)
        let finalURL = URL(fileURLWithPath: final)
        if fileManager.fileExists(atPath: final) {
            _ = try fileManager.replaceItemAt(finalURL, withItemAt: temporaryURL)
        } else {
            try fileManager.moveItem(at: temporaryURL, to: finalURL)
        }
    }

    private func record(for transfer: BrowserDownloadTransfer) -> Record? {
        idsByTransfer[ObjectIdentifier(transfer)].flatMap { records[$0] }
    }

    // MARK: - History

    private func write(_ entry: BrowserDownloadEntry, to history: (any BrowserDownloadsStoring)?) {
        guard let history else { return }
        let previous = lastWrite
        let logger = self.logger
        lastWrite = Task {
            await previous?.value
            do {
                try await history.save(entry)
            } catch {
                logger.error("browser download not recorded: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// Waits for every history write made so far to land. For tests and the
    /// quit path.
    public func flushHistory() async {
        await lastWrite?.value
    }
}

extension BrowserDownloadManager: BrowserDownloadTransferDelegate {

    public func transfer(_ transfer: BrowserDownloadTransfer, destinationFor suggestedFilename: String) async -> URL? {
        guard let record = record(for: transfer) else { return nil }
        if !suggestedFilename.isEmpty { record.entry.fileName = suggestedFilename }
        guard let url = await record.destination(suggestedFilename) else {
            // Refused (the save panel dismissed, no folder to write to): the
            // engine stops the transfer, and the entry says it was canceled.
            if records[record.entry.id] != nil { end(record, as: .canceled) }
            return nil
        }
        // Canceled while the destination was being chosen.
        guard records[record.entry.id] != nil else { return nil }
        record.entry.destinationPath = url.path
        record.entry.fileName = url.lastPathComponent
        // A file already there is one the user agreed to replace (the save
        // sheet asked). It stays until the new one has fully arrived: the
        // engine writes a hidden sibling, moved over it on finish, so a
        // download that fails or is canceled leaves it untouched. A fresh
        // name is written in place, which keeps it taken while it runs.
        var writeTo = url
        if fileManager.fileExists(atPath: url.path) {
            writeTo = temporarySibling(of: url)
            record.temporaryPath = writeTo.path
        }
        write(record.entry, to: record.history)
        publish(record.entry)
        return writeTo
    }

    public func transferDidFinish(_ transfer: BrowserDownloadTransfer) {
        guard let record = record(for: transfer) else { return }
        if let temporary = record.temporaryPath, let final = record.entry.destinationPath {
            do {
                try installFinishedFile(temporary, at: final)
            } catch {
                // The replaced file is kept, and the download did not land.
                end(record, as: .failed)
                logger.error(
                    "browser download could not replace the file: \(error.localizedDescription, privacy: .public)")
                removePartialFile(at: temporary)
                return
            }
        }
        // Read after the move, so the size is the final file's.
        end(record, as: .finished)
    }

    public func transfer(_ transfer: BrowserDownloadTransfer, didFailWith error: Error) {
        guard let record = record(for: transfer) else { return }
        let partial = record.writingPath
        end(record, as: .failed)
        logger.error("browser download failed: \(error.localizedDescription, privacy: .public)")
        removePartialFile(at: partial)
    }
}
