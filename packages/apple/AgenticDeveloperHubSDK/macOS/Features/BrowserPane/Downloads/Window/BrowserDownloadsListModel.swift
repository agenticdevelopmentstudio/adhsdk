//
//  BrowserDownloadsListModel.swift
//  AgenticDeveloperHubSDK
//

import Foundation
import os
import AgenticDeveloperHubSDKDatabase

/// The downloads a Downloads window lists, and the edits it makes to them:
/// the history store's entries (all of them while the filter is empty, those
/// whose file name or address contains it otherwise), each running one shown
/// with the download manager's live progress, grouped under date headings.
///
/// It owns the rules (trimming, the page size, which reload's answer wins,
/// the live overlay) so they are testable without a view
/// (`separation-of-concerns`). It rereads the store after each committed
/// write (`browserDownloadsDidChange`) and follows the manager's changes, so a
/// download that starts, progresses or ends shows in an open window without
/// reopening it.
@MainActor
public final class BrowserDownloadsListModel {

    private static let logger = Logger(subsystem: "AgenticDeveloperHubSDK", category: "BrowserDownloads")

    /// The entries listed now, newest first.
    public private(set) var entries: [BrowserDownloadEntry] = []

    /// ``entries`` under their date headings.
    public var sections: [BrowserDownloadsSection] {
        BrowserDownloadsGrouping.sections(for: entries, now: now(), calendar: calendar, locale: locale)
    }

    /// What the list is narrowed to. Setting it starts a reload; it is
    /// trimmed before use, so whitespace alone lists everything.
    public var filter: String = "" {
        didSet {
            guard filter != oldValue else { return }
            scheduleReload()
        }
    }

    /// Called each time ``entries`` is replaced.
    public var onChange: (() -> Void)?
    /// Called when only a listed running entry's progress changed: the view
    /// can update that one card rather than reload the list.
    public var onEntryChange: ((BrowserDownloadEntry) -> Void)?

    private let store: any BrowserDownloadsStoring
    private let manager: BrowserDownloadManager
    private let pageSize: Int
    private let now: () -> Date
    private let calendar: Calendar
    private let locale: Locale
    private let ownPID: Int32
    private let isLiveAppCopy: (Int32) -> Bool
    /// The listed entries the store calls running and nothing is running:
    /// shown failed, and dropped by Clear all with the ended ones.
    private var staleIDs: Set<UUID> = []
    private var generation = 0
    private var reloadTask: Task<Void, Never>?
    nonisolated(unsafe) private var storeObserver: NSObjectProtocol?
    private var managerObservation: BrowserDownloadManager.Observation?

    public init(
        store: any BrowserDownloadsStoring,
        manager: BrowserDownloadManager = .shared,
        pageSize: Int = 500,
        now: @escaping () -> Date = Date.init,
        calendar: Calendar = .current,
        locale: Locale = .current,
        ownPID: Int32 = ProcessInfo.processInfo.processIdentifier,
        isLiveAppCopy: @escaping (Int32) -> Bool = BrowserDownloadsStore.isLiveAppCopy
    ) {
        self.store = store
        self.manager = manager
        self.pageSize = pageSize
        self.now = now
        self.calendar = calendar
        self.locale = locale
        self.ownPID = ownPID
        self.isLiveAppCopy = isLiveAppCopy
        // Observed on the posting thread and hopped to the main actor, never
        // `queue: .main`: a notification observed on a queue makes `post`
        // wait for the block, so each history write (posted from the
        // store's background thread) would block until the main thread ran
        // it, and wedge for good whenever the main thread was itself waiting
        // (the quit, contract adbrowser-downloads 3.3(d)). The store never
        // waits on the main thread.
        storeObserver = NotificationCenter.default.addObserver(
            forName: .browserDownloadsDidChange, object: store, queue: nil
        ) { [weak self] _ in
            Task { @MainActor in self?.scheduleReload() }
        }
        managerObservation = manager.addObserver { [weak self] entry in
            self?.managerChanged(entry)
        }
    }

    deinit {
        if let storeObserver { NotificationCenter.default.removeObserver(storeObserver) }
    }

    // MARK: - Reading

    /// Rereads the list for the current filter and returns once the latest
    /// reload has answered.
    public func reload() async {
        scheduleReload()
        await settle()
    }

    public func entry(id: UUID) -> BrowserDownloadEntry? {
        entries.first { $0.id == id }
    }

    // MARK: - Editing

    /// Drops one entry from the history. The file stays on disk.
    public func remove(id: UUID) async {
        await write("remove a download") { try await $0.remove(id: id) }
    }

    /// `Clear all`: drops every entry that has ended, and every stale one
    /// listed as failed, leaving the running ones. The files stay on disk.
    public func clearAll() async {
        let stale = staleIDs
        await write("clear downloads") { store in
            try await store.removeEnded()
            for id in stale { try await store.remove(id: id) }
        }
    }

    // MARK: - Private

    private var trimmedFilter: String {
        filter.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func write(
        _ what: String, _ work: @escaping @Sendable (any BrowserDownloadsStoring) async throws -> Void
    ) async {
        do {
            try await work(store)
        } catch {
            Self.logger.error("could not \(what, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
        await reload()
    }

    /// A running download changed. Progress alone updates the listed entry in
    /// place; a new download or one that ended rereads the store, whose
    /// write has landed or is about to (each lands as a change notification).
    private func managerChanged(_ entry: BrowserDownloadEntry) {
        if let index = entries.firstIndex(where: { $0.id == entry.id }) {
            let listed = entries[index]
            if listed.state == entry.state, listed.destinationPath == entry.destinationPath,
               listed.fileName == entry.fileName {
                entries[index] = entry
                onEntryChange?(entry)
                return
            }
        }
        scheduleReload()
    }

    /// The store's answer with each running entry replaced by the manager's
    /// live one, so its bytes are current. A running row the manager does not
    /// know is another copy's (Debug builds run several), shown as stored,
    /// while that copy is alive. One whose owner is gone, or whose pid now
    /// names some other program, is running nowhere and never will be: it is
    /// shown `failed`, as the next launch's store will record it, so its card
    /// offers Remove rather than a Cancel nothing would answer. The row this
    /// process owns is the manager's to report (its end may not have landed
    /// yet), so it is never judged stale here; the store fails a reused pid's
    /// rows when it opens.
    private func overlaid(
        _ stored: [BrowserDownloadEntry], owners: [UUID: Int32]
    ) -> (entries: [BrowserDownloadEntry], stale: Set<UUID>) {
        var stale: Set<UUID> = []
        let entries = stored.map { entry -> BrowserDownloadEntry in
            guard entry.state == .running else { return entry }
            if let live = manager.entry(id: entry.id) { return live }
            guard let owner = owners[entry.id], owner != ownPID, !isLiveAppCopy(owner) else { return entry }
            stale.insert(entry.id)
            var failed = entry
            failed.state = .failed
            return failed
        }
        return (entries, stale)
    }

    private func scheduleReload() {
        generation += 1
        let generation = generation
        let query = trimmedFilter
        let limit = pageSize
        let store = store
        reloadTask = Task { [weak self] in
            let answer: Result<([BrowserDownloadEntry], [UUID: Int32]), Error>
            do {
                let stored = query.isEmpty
                    ? try await store.recent(limit: limit)
                    : try await store.search(query, limit: limit)
                // Read after the list, so every running row listed was in
                // the file before its owner was looked up.
                let owners = stored.contains { $0.state == .running } ? try await store.runningOwners() : [:]
                answer = .success((stored, owners))
            } catch {
                answer = .failure(error)
            }
            guard let self, self.generation == generation else { return }
            switch answer {
            case .success(let (stored, owners)):
                let shown = self.overlaid(stored, owners: owners)
                self.entries = shown.entries
                self.staleIDs = shown.stale
                self.onChange?()
            case .failure(let error):
                // The list keeps what it showed: a failed read is no reason
                // to show an empty history.
                Self.logger.error("could not read downloads: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func settle() async {
        while let task = reloadTask {
            await task.value
            if reloadTask == task { return }
        }
    }
}
