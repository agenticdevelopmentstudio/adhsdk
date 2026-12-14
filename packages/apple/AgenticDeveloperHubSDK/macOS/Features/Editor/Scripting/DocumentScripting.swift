import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKLanguage
import AppKit
import LanguageServerProtocol

/// A file open in a Document pane, as Cocoa Scripting sees it: a tab of a
/// Document window or of a project window's Document pane.
///
/// One element per file, however many editors show it: the editors share one
/// `TextDocument` in `TextDocumentCoordinator.store`, so its text and its
/// modified state are one thing. Its id is the file's canonical path, so a
/// script keeps its reference across a close and reopen.
///
/// Reading `text` answers the buffer the editors share; setting it goes
/// through an editor (`DocumentEditorViewController.replaceText`), exactly as
/// a paste over everything would: undoable, the document marked modified,
/// and saved by the editor's own autosave a second later. Nothing here writes
/// the file itself; `save` writes it now and waits for the write.
@MainActor
@objc(ScriptableDocument)
public final class ScriptableDocument: NSObject {

    /// The file, canonical (`StandaloneWindowRows.canonical`).
    public let url: URL

    /// A document `make` is opening: answered once an editor shows it, with
    /// the text the script gave applied.
    private var opening: Task<ScriptingError?, Never>?

    public init(url: URL) {
        self.url = url.canonicalFileURL
        super.init()
    }

    init(url: URL, opening: Task<ScriptingError?, Never>) {
        self.url = url.canonicalFileURL
        self.opening = opening
        super.init()
    }

    @objc var uniqueID: String { url.path }

    @objc var name: String { url.lastPathComponent }

    @objc var path: String { url.path }

    /// The shared buffer, which is what the editors show; the file's
    /// contents only while no editor has loaded it yet.
    @objc var text: String {
        if let document = TextDocumentCoordinator.current?.store.document(for: url.documentUri) {
            return document.text
        }
        return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }

    /// Whether the buffer holds changes the file does not: true from an
    /// edit (typed or scripted) until the save that writes it.
    @objc var modified: Bool {
        guard let coordinator = TextDocumentCoordinator.current else { return false }
        let uri = url.documentUri
        return coordinator.store.document(for: uri)?.isDirty == true
            || coordinator.saveScheduler.pendingURIs.contains(uri)
    }

    /// Replaces the whole text through the first editor showing the file
    /// that can take it, as typing would.
    func setText(_ newText: String) throws {
        let editors = DocumentScripting.editors(showing: url)
        guard !editors.isEmpty else {
            throw ScriptingError.noSuchElement(class: "document", id: url.path)
        }
        for editor in editors where editor.replaceText(newText) { return }
        throw ScriptingError.failed(
            class: "document", operation: "changed",
            reason: "no editor showing it has loaded it yet; try again once it is shown.")
    }

    /// The Standard Suite's `close document …`: closes the file's tabs, as
    /// `delete` does.
    @objc func handleCloseScriptCommand(_ command: NSScriptCommand) -> Any? {
        do {
            try DocumentScripting.close(self)
        } catch let error as ScriptingError {
            error.report(to: command)
        } catch {
            ScriptingError.failed(class: DocumentScripting.className, operation: "closed",
                                  reason: error.localizedDescription).report(to: command)
        }
        return nil
    }

    public override nonisolated var objectSpecifier: NSScriptObjectSpecifier? {
        applicationElementSpecifier(key: DocumentScripting.scriptingKey) { self.uniqueID }
    }
}

extension ScriptableDocument: ScriptPendingElement {
    /// Waits for a document `make` is opening; nil at once for one already open.
    public func whenStored() async -> ScriptingError? {
        guard let opening else { return nil }
        let error = await opening.value
        self.opening = nil
        return error
    }
}

/// The `document` element: where documents are found, made and closed. The
/// collection is `TextDocumentCoordinator`'s, because it owns the store every
/// editor opens its documents through; windows only hold them.
@MainActor
public enum DocumentScripting {

    public nonisolated static let scriptingKey = "documents"
    static let className = "document"

    // MARK: - Enumeration

    /// The Document panes of `window`, in every tab whose panes are built.
    public static func tabsControllers(in window: ComposableTabsWindowController) -> [DocumentTabsViewController] {
        window.allPanes().compactMap { $0.contentViewController as? DocumentTabsViewController }
    }

    /// Every Document pane of every open window: Document windows and
    /// project windows alike, in the order the windows were opened.
    static func allTabsControllers(windows: ProjectWindowManager = .shared) -> [DocumentTabsViewController] {
        windows.openWindowControllers.flatMap(tabsControllers(in:))
    }

    /// The files `tabs` show, one element per file, in tab order.
    public static func documents(in tabs: [DocumentTabsViewController]) -> [ScriptableDocument] {
        var seen = Set<String>()
        var documents: [ScriptableDocument] = []
        for controller in tabs {
            for editor in controller.allEditors {
                guard let url = editor.fileURL?.canonicalFileURL, seen.insert(url.path).inserted else { continue }
                documents.append(ScriptableDocument(url: url))
            }
        }
        return documents
    }

    /// Every document open anywhere.
    static func allDocuments() -> [ScriptableDocument] {
        documents(in: allTabsControllers())
    }

    /// The editors showing `url`, in every window.
    static func editors(showing url: URL) -> [DocumentEditorViewController] {
        let wanted = url.canonicalFileURL
        return allTabsControllers().flatMap(\.allEditors).filter { $0.fileURL?.canonicalFileURL == wanted }
    }

    static func document(uniqueID: String) -> ScriptableDocument? {
        let url = URL(fileURLWithPath: (uniqueID as NSString).expandingTildeInPath).canonicalFileURL
        return editors(showing: url).isEmpty ? nil : ScriptableDocument(url: url)
    }

    /// Closes every tab showing the document (`delete` and `close`).
    /// Closing a tab flushes its pending save first, as the tab's close
    /// button does.
    static func close(_ document: ScriptableDocument) throws {
        let closed = allTabsControllers().map { $0.closeDocument(document.url) }
        guard closed.contains(true) else {
            throw ScriptingError.noSuchElement(class: className, id: document.uniqueID)
        }
    }

    // MARK: - Registration

    static func collection() -> ScriptableElementCollection {
        ScriptableElementCollection(
            key: scriptingKey, className: className,
            elements: { allDocuments() },
            lookup: { document(uniqueID: $0) },
            make: { properties in try make(properties) },
            delete: { element in
                guard let document = element as? ScriptableDocument else {
                    throw ScriptingError.unsupported(class: className, operation: "delete")
                }
                try close(document)
            },
            properties: ["uniqueID", "name", "modified"].map { ScriptableProperty.readOnly($0) } + [
                // The file is chosen when the document is made; a document never moves.
                .readWrite("path", as: String.self, apply: { _, _ in
                    throw ScriptingError.readOnlyProperty(class: className, key: "path")
                }),
                .readWrite("text", as: String.self, apply: { element, value in
                    guard let document = element as? ScriptableDocument else { return }
                    try document.setText(value as? String ?? "")
                })
            ])
    }

    /// `make new document with properties {path:…, text:…}`: opens the file
    /// in the Document pane the `at` location names (a project window's or a
    /// document window's, as a new tab), or where `open document` would,
    /// without bringing anything forward. Answered once an editor shows it,
    /// with `text` (when given) applied through the editor.
    private static func make(_ properties: [String: Any]) throws -> AnyObject {
        guard let path = (properties["path"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !path.isEmpty else {
            throw ScriptingError.failed(class: className, operation: "made", reason: "give the file's path as “path”.")
        }
        let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath).canonicalFileURL
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), !isDirectory.boolValue else {
            throw ScriptingError.failed(class: className, operation: "made", reason: "“\(path)” is not a file.")
        }
        let container = properties[ScriptingRouter.makeContainerKey]
        let window: ComposableTabsWindowController?
        switch container {
        case let project as ScriptableProjectWindow: window = project.controller
        case let documentWindow as ScriptableDocumentWindow: window = documentWindow.controller
        case nil: window = nil
        default:
            throw ScriptingError.failed(
                class: className, operation: "made",
                reason: "a document is made in a project window, a document window or the application.")
        }
        if let window {
            guard let tabs = tabsControllers(in: window).first else {
                throw ScriptingError.failed(
                    class: className, operation: "made", reason: "that window has no Document pane.")
            }
            if !tabs.selectTab(showing: url) { tabs.openInNewTab(url) }
        } else {
            guard let feature = NSApp.scriptingHost?.feature(DocumentWindowsFeature.self) else {
                throw ScriptingError.failed(
                    class: className, operation: "made",
                    reason: "this app has no Document windows; make it in a project window.")
            }
            guard feature.open(file: url, activates: false) != nil else {
                throw ScriptingError.failed(
                    class: className, operation: "made", reason: "“\(path)” could not be opened.")
            }
        }
        let text = properties["text"] as? String
        let opening = Task { @MainActor () -> ScriptingError? in
            // The pane attaches a turn after its window, and a Markdown file
            // loads its text off the main thread: wait for an editor to show
            // it and the store to hold it, then apply the text.
            for _ in 0..<50 {
                if !editors(showing: url).isEmpty,
                   TextDocumentCoordinator.current?.store.document(for: url.documentUri) != nil {
                    guard let text else { return nil }
                    do {
                        try ScriptableDocument(url: url).setText(text)
                        return nil
                    } catch let error as ScriptingError {
                        // An editor that is there but not ready yet: wait on.
                        if case .noSuchElement = error { return error }
                    } catch {
                        return .failed(class: className, operation: "made", reason: "\(error)")
                    }
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
            return .failed(class: className, operation: "made", reason: "no editor showed “\(path)” within 5 seconds.")
        }
        return ScriptableDocument(url: url, opening: opening)
    }
}

// MARK: - Nested elements

extension ScriptableProjectWindow {

    /// The files the window's Document panes show, in every tab
    /// (`documents of project window 1`).
    @objc var documents: [ScriptableDocument] {
        guard let controller else { return [] }
        return DocumentScripting.documents(in: DocumentScripting.tabsControllers(in: controller))
    }
}

// MARK: - Commands

/// `save document "<path>"` (or a document reference): writes the document's
/// pending changes now and answers once they are on disk. Without a document,
/// every modified document. Never brings the app forward.
@objc(SaveDocumentCommand)
public final class SaveDocumentCommand: MainActorScriptCommandBase {

    public override func performMain() -> Any? {
        guard let coordinator = requireFeature(
            TextDocumentCoordinator.self, unavailable: "This app has no documents.") else { return false }
        var argument = ScriptDescriptorValue.decode(directParameter)
        if let specifier = argument as? NSScriptObjectSpecifier {
            argument = specifier.objectsByEvaluatingSpecifier
                ?? (specifier as? NSUniqueIDSpecifier)?.uniqueID
                ?? NSNull()
        }
        let uri: DocumentUri?
        switch argument {
        case let document as ScriptableDocument:
            uri = document.url.documentUri
        case let path as String:
            let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath).canonicalFileURL
            guard coordinator.store.document(for: url.documentUri) != nil else {
                ScriptingError.noSuchElement(class: "document", id: path).report(to: self)
                return false
            }
            uri = url.documentUri
        case nil:
            uri = nil
        default:
            ScriptingError.noSuchElement(class: "document", id: "").report(to: self)
            return false
        }
        let store = coordinator.store
        let scheduler = coordinator.saveScheduler
        suspendExecution()
        Task { @MainActor in
            let unsaved: [DocumentUri]
            if let uri {
                if let document = store.document(for: uri) { scheduler.schedule(document) }
                await scheduler.flushPendingSave(uri: uri)
                unsaved = store.document(for: uri)?.isDirty == true ? [uri] : []
            } else {
                store.openDocuments.forEach(scheduler.schedule)
                unsaved = await scheduler.flushPendingSaves()
            }
            if unsaved.isEmpty {
                self.resumeExecution(withResult: true)
            } else {
                ScriptingError.failed(
                    class: "document", operation: "saved",
                    reason: "the file could not be written: \(unsaved.joined(separator: ", ")).").report(to: self)
                self.resumeExecution(withResult: false)
            }
        }
        return nil
    }
}
