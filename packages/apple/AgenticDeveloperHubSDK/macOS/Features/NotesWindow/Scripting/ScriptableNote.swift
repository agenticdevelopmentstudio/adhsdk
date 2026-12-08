import AppKit
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKMarkdown

/// The notes, note folders and note categories as AppleScript sees them.
///
/// Every write goes through `NotesManager`'s synchronous "Now" methods or the
/// taxonomy, so a script that makes a note and reads it back in the next line
/// sees it, and the notes window shows it at once. One wrapper per id is kept
/// so the router's membership check (`===`) holds across lookups.
@MainActor
public final class NotesScriptingModel {

    private weak var coordinator: NotesCoordinator?
    private var notes: [UUID: ScriptableNote] = [:]
    private var folders: [String: ScriptableNoteFolder] = [:]
    private var categories: [String: ScriptableNoteCategory] = [:]
    /// Categories set on notes whose insert has not reached storage yet
    /// (`nil` clears), applied once it has: the taxonomy refuses a document
    /// it does not hold. Reads answer from here meanwhile.
    private var heldCategories: [UUID: String?] = [:]
    /// The work that assigns a held category once its note is stored,
    /// answering the error that kept it out; `whenStored(noteID:)` waits on
    /// it and takes it out.
    private var heldCategoryWrites: [UUID: Task<ScriptingError?, Never>] = [:]

    init(coordinator: NotesCoordinator) {
        self.coordinator = coordinator
    }

    var manager: NotesManager? { coordinator?.notesManager }
    var taxonomy: (any NoteTaxonomy)? { manager?.taxonomy }

    // MARK: Notes

    var allNotes: [ScriptableNote] {
        (manager?.notes ?? []).map { scriptable($0.id) }
    }

    func note(_ id: UUID) -> Note? {
        manager?.notes.first { $0.id == id }
    }

    func scriptable(_ id: UUID) -> ScriptableNote {
        if let existing = notes[id] { return existing }
        let made = ScriptableNote(noteID: id, model: self)
        notes[id] = made
        return made
    }

    func scriptableNote(uniqueID: Any) -> ScriptableNote? {
        guard let raw = uniqueID as? String,
              let id = UUID(uuidString: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              note(id) != nil else { return nil }
        return scriptable(id)
    }

    func makeNote(_ properties: [String: Any]) throws -> ScriptableNote {
        guard let manager else { throw ScriptingError.unsupported(class: "note", operation: "make") }
        // An empty name is no category, as `set category … to ""` reads it.
        let named = (properties["categoryName"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let category = try named.flatMap { $0.isEmpty ? nil : try requireCategoryID(named: $0) }
        let note = manager.insertNoteNow(
            content: properties["content"] as? String ?? "",
            isPinned: properties["isPinned"] as? Bool ?? false)
        if let category { try setCategory(category, ofNote: note.id) }
        return scriptable(note.id)
    }

    func duplicate(_ element: AnyObject) throws -> AnyObject {
        guard let source = element as? ScriptableNote, let manager, let note = note(source.noteID) else {
            throw ScriptingError.unsupported(class: "note", operation: "duplicate")
        }
        let copy = manager.insertNoteNow(content: note.content, isPinned: note.isPinned)
        // The copy's insert is still pending, so its category goes through
        // `setCategory`, which holds it until the insert lands. The source's
        // is read as `category name` reads it, so a category still held for
        // the source's own pending insert is copied too.
        if let category = categoryID(ofNote: note.id) {
            try setCategory(category, ofNote: copy.id)
        }
        return scriptable(copy.id)
    }

    func delete(_ element: AnyObject) throws {
        guard let note = element as? ScriptableNote, let manager else {
            throw ScriptingError.unsupported(class: "note", operation: "delete")
        }
        manager.deleteNoteNow(id: note.noteID)
        notes[note.noteID] = nil
        heldCategoryWrites[note.noteID] = nil
    }

    /// `move <note> to <note folder>` puts the note in that folder alone;
    /// moving it to a category does the same.
    func moveNote(_ element: AnyObject, into destination: AnyObject) throws {
        guard let note = element as? ScriptableNote else {
            throw ScriptingError.unsupported(class: "note", operation: "move")
        }
        switch destination {
        case let folder as ScriptableNoteFolder:
            try setCategory(folder.folderID, ofNote: note.noteID)
        case let category as ScriptableNoteCategory:
            try setCategory(category.categoryID, ofNote: note.noteID)
        default:
            throw ScriptingError.wrongType(class: "note", key: "folder")
        }
    }

    // MARK: A note's category

    static func documentID(_ id: UUID) -> String { id.uuidString.lowercased() }

    /// The note's category id, `nil` for none: the one held for a pending
    /// insert when there is one, else the taxonomy's.
    func categoryID(ofNote id: UUID) -> String? {
        if let held = heldCategories[id] { return held }
        guard let taxonomy else { return nil }
        return ((try? taxonomy.categories(forDocument: Self.documentID(id))) ?? []).first?.id
    }

    func categoryName(ofNote id: UUID) -> String {
        categoryID(ofNote: id).flatMap { category($0)?.name } ?? ""
    }

    /// Replaces the note's categories with `categoryID`, or clears them for
    /// `nil`.
    func setCategory(_ categoryID: String?, ofNote id: UUID) throws {
        guard let taxonomy else { throw ScriptingError.unsupported(class: "note", operation: "set category") }
        if let manager, manager.isInsertPending(id) {
            let waiting = heldCategories[id] != nil
            heldCategories[id] = .some(categoryID)
            if !waiting { applyHeldCategory(ofNote: id, after: manager) }
            return
        }
        let document = Self.documentID(id)
        for current in try taxonomy.categories(forDocument: document) where current.id != categoryID {
            try taxonomy.unassignCategory(current.id, fromDocument: document)
        }
        if let categoryID {
            let assigned = try taxonomy.categories(forDocument: document).contains { $0.id == categoryID }
            if !assigned { try taxonomy.assignCategory(categoryID, toDocument: document) }
        }
        taxonomyChanged()
    }

    /// Assigns the held category once the note's insert has landed. A
    /// failed insert took the note out, so its held category goes with it.
    private func applyHeldCategory(ofNote id: UUID, after manager: NotesManager) {
        heldCategoryWrites[id] = Task { @MainActor [weak self] in
            await manager.whenStored(id)
            guard let self, let held = self.heldCategories.removeValue(forKey: id) else { return nil }
            guard self.note(id) != nil else { return nil }
            do {
                try self.setCategory(held, ofNote: id)
                return nil
            } catch {
                let reason = String(describing: error)
                NotesManager.logger.error(
                    "scripted category for note \(id.uuidString, privacy: .public): \(reason, privacy: .public)")
                return error as? ScriptingError
                    ?? .failed(class: "note", operation: "set category", reason: reason)
            }
        }
    }

    /// `nil` once the note's insert and its held category are stored (at
    /// once when neither is pending), or why one was not: a refused insert
    /// takes the note out again, so a script that made it hears so instead
    /// of a reference to a note that is gone.
    func whenStored(noteID id: UUID) async -> ScriptingError? {
        guard let manager else { return nil }
        let wasPending = manager.isInsertPending(id)
        await manager.whenStored(id)
        if wasPending, note(id) == nil {
            heldCategoryWrites[id] = nil
            return .failed(class: "note", operation: "make", reason: "storage refused the new note")
        }
        guard let write = heldCategoryWrites.removeValue(forKey: id) else { return nil }
        return await write.value
    }

    /// Sets a note's category by name: an empty name clears it, an unknown one
    /// is an error.
    func setCategory(named name: String, ofNote id: UUID) throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        try setCategory(trimmed.isEmpty ? nil : requireCategoryID(named: trimmed), ofNote: id)
    }

    private func requireCategoryID(named name: String) throws -> String {
        guard let match = allCategories.first(where: { $0.name == name }) else {
            throw ScriptingError.noSuchElement(class: "note category", id: name)
        }
        return match.id
    }

    // MARK: Folders and categories

    private var allCategories: [MarkdownCategory] { (try? taxonomy?.categories()) ?? [] }

    func category(_ id: String) -> MarkdownCategory? {
        allCategories.first { $0.id == id }
    }

    var allFolders: [ScriptableNoteFolder] { allCategories.map { folder($0.id) } }
    var allNoteCategories: [ScriptableNoteCategory] { allCategories.map { noteCategory($0.id) } }

    func folder(_ id: String) -> ScriptableNoteFolder {
        if let existing = folders[id] { return existing }
        let made = ScriptableNoteFolder(folderID: id, model: self)
        folders[id] = made
        return made
    }

    func noteCategory(_ id: String) -> ScriptableNoteCategory {
        if let existing = categories[id] { return existing }
        let made = ScriptableNoteCategory(categoryID: id, model: self)
        categories[id] = made
        return made
    }

    func folder(uniqueID: Any) -> ScriptableNoteFolder? {
        guard let id = uniqueID as? String, category(id) != nil else { return nil }
        return folder(id)
    }

    func noteCategory(uniqueID: Any) -> ScriptableNoteCategory? {
        guard let id = uniqueID as? String, category(id) != nil else { return nil }
        return noteCategory(id)
    }

    private var edges: [(parent: String, child: String)] { (try? taxonomy?.categoryEdges()) ?? [] }

    func parentID(of id: String) -> String? {
        edges.first { $0.child == id }?.parent
    }

    func childIDs(of id: String) -> [String] {
        edges.filter { $0.parent == id }.map(\.child)
    }

    func noteIDs(inCategory id: String) -> [UUID] {
        guard let ids = try? taxonomy?.documentIDs(forCategory: id) else { return [] }
        let members = Set(ids.compactMap { UUID(uuidString: $0) })
        return (manager?.notes ?? []).filter { members.contains($0.id) }.map(\.id)
    }

    func noteCount(inCategory id: String) -> Int {
        ((try? taxonomy?.categoryNoteCounts()) ?? [:])[id] ?? 0
    }

    /// Makes a category (a folder, in the sidebar). `parentFolderID`, when
    /// given, nests it.
    func makeCategory(_ properties: [String: Any], className: String) throws -> String {
        guard let taxonomy else { throw ScriptingError.unsupported(class: className, operation: "make") }
        let name = (properties["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let made = try taxonomy.createCategory(name: name.isEmpty ? "New Folder" : name)
        if let parent = properties["parentFolderID"] as? String, !parent.isEmpty {
            // A make that fails leaves nothing behind: the category made
            // above goes again whichever way the nesting fails.
            guard category(parent) != nil else {
                try? taxonomy.deleteCategory(made.id)
                throw ScriptingError.noSuchElement(class: "note folder", id: parent)
            }
            do {
                try taxonomy.addCategoryEdge(parent: parent, child: made.id)
            } catch {
                try? taxonomy.deleteCategory(made.id)
                throw error
            }
        }
        taxonomyChanged()
        return made.id
    }

    func renameCategory(_ id: String, to name: String) throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let taxonomy, !trimmed.isEmpty else {
            throw ScriptingError.wrongType(class: "note folder", key: "name")
        }
        try taxonomy.renameCategory(id, to: trimmed)
        taxonomyChanged()
    }

    func deleteCategory(_ id: String) throws {
        guard let taxonomy else { throw ScriptingError.unsupported(class: "note folder", operation: "delete") }
        try taxonomy.deleteCategory(id)
        folders[id] = nil
        categories[id] = nil
        taxonomyChanged()
    }

    private func taxonomyChanged() {
        guard let manager else { return }
        NotificationCenter.default.post(name: NotesManager.taxonomyDidChangeNotification, object: manager)
        coordinator?.scriptTargetNotesView?.folderTreeChanged()
    }

    // MARK: The list

    var searchQuery: String { coordinator?.scriptTargetNotesView?.searchText ?? "" }

    func setSearchQuery(_ query: String) {
        coordinator?.scriptTargetNotesView?.setSearchTextFromScript(query)
    }

    var selectedNote: ScriptableNote? {
        guard let note = coordinator?.scriptTargetNotesView?.selectedNote() else { return nil }
        return scriptable(note.id)
    }

    func select(_ value: Any?) throws {
        guard let view = coordinator?.scriptTargetNotesView else {
            throw ScriptingError.unsupported(class: "application", operation: "set selected note")
        }
        let id: UUID?
        switch value {
        case let note as ScriptableNote: id = note.noteID
        case let specifier as NSScriptObjectSpecifier:
            guard let note = specifier.objectsByEvaluatingSpecifier as? ScriptableNote else {
                throw ScriptingError.wrongType(class: "application", key: "selectedNote")
            }
            id = note.noteID
        case nil, is NSNull: id = nil
        default: throw ScriptingError.wrongType(class: "application", key: "selectedNote")
        }
        guard view.selectNote(id: id) else {
            throw ScriptingError.noSuchElement(class: "note", id: id?.uuidString ?? "")
        }
    }

    /// The notes whose title or text holds `query`, case ignored, newest
    /// first: the notes list's own match, over every note.
    func search(_ query: String) -> [ScriptableNote] {
        let needle = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !needle.isEmpty else { return allNotes }
        return (manager?.notes ?? [])
            .filter { $0.title.lowercased().contains(needle) || $0.content.lowercased().contains(needle) }
            .map { scriptable($0.id) }
    }

    // MARK: Registration

    nonisolated static let notesKey = "notes"
    nonisolated static let foldersKey = "noteFolders"
    nonisolated static let categoriesKey = "noteCategories"

    func register(with router: ScriptingRouter) {
        router.register(ScriptableElementCollection(
            key: Self.notesKey,
            className: "note",
            elements: { [weak self] in self?.allNotes ?? [] },
            lookup: { [weak self] in self?.scriptableNote(uniqueID: $0) },
            make: { [weak self] properties in
                guard let self else { throw ScriptingError.unsupported(class: "note", operation: "make") }
                return try self.makeNote(properties)
            },
            delete: { [weak self] in try self?.delete($0) },
            duplicate: { [weak self] element in
                guard let self else { throw ScriptingError.unsupported(class: "note", operation: "duplicate") }
                return try self.duplicate(element)
            },
            moveInto: { [weak self] element, destination in
                try self?.moveNote(element, into: destination)
            },
            properties: ["uniqueID", "title", "createdDate", "modifiedDate"].map { ScriptableProperty.readOnly($0) } + [
                .readWrite("content", as: String.self) { element, value in
                    guard let note = element as? ScriptableNote, let text = value as? String else { return }
                    note.content = text
                },
                .readWrite("isPinned", as: Bool.self) { element, value in
                    guard let note = element as? ScriptableNote, let pinned = value as? Bool else { return }
                    note.isPinned = pinned
                },
                .readWrite("categoryName", as: String.self) { [weak self] element, value in
                    guard let note = element as? ScriptableNote, let name = value as? String else { return }
                    try self?.setCategory(named: name, ofNote: note.noteID)
                }
            ]))

        router.register(ScriptableElementCollection(
            key: Self.foldersKey,
            className: "note folder",
            elements: { [weak self] in self?.allFolders ?? [] },
            lookup: { [weak self] in self?.folder(uniqueID: $0) },
            make: { [weak self] properties in
                guard let self else { throw ScriptingError.unsupported(class: "note folder", operation: "make") }
                return self.folder(try self.makeCategory(properties, className: "note folder"))
            },
            delete: { [weak self] element in
                guard let folder = element as? ScriptableNoteFolder else { return }
                try self?.deleteCategory(folder.folderID)
            },
            properties: ["uniqueID", "noteCount", "parentFolder"].map { ScriptableProperty.readOnly($0) } + [
                .readWrite("name", as: String.self) { [weak self] element, value in
                    guard let folder = element as? ScriptableNoteFolder, let name = value as? String else { return }
                    try self?.renameCategory(folder.folderID, to: name)
                },
                .readWrite("parentFolderID", as: String.self) { _, _ in
                    throw ScriptingError.readOnlyProperty(class: "note folder", key: "parentFolderID")
                }
            ]))

        router.register(ScriptableElementCollection(
            key: Self.categoriesKey,
            className: "note category",
            elements: { [weak self] in self?.allNoteCategories ?? [] },
            lookup: { [weak self] in self?.noteCategory(uniqueID: $0) },
            make: { [weak self] properties in
                guard let self else { throw ScriptingError.unsupported(class: "note category", operation: "make") }
                return self.noteCategory(try self.makeCategory(properties, className: "note category"))
            },
            delete: { [weak self] element in
                guard let category = element as? ScriptableNoteCategory else { return }
                try self?.deleteCategory(category.categoryID)
            },
            properties: ["uniqueID", "noteCount"].map { ScriptableProperty.readOnly($0) } + [
                .readWrite("name", as: String.self) { [weak self] element, value in
                    guard let category = element as? ScriptableNoteCategory, let name = value as? String else { return }
                    try self?.renameCategory(category.categoryID, to: name)
                }
            ]))
    }
}

// MARK: - note

@MainActor
@objc(ScriptableNote)
public final class ScriptableNote: NSObject {

    public let noteID: UUID
    private weak var model: NotesScriptingModel?

    init(noteID: UUID, model: NotesScriptingModel) {
        self.noteID = noteID
        self.model = model
        super.init()
    }

    private var note: Note? { model?.note(noteID) }

    @objc var uniqueID: String { noteID.uuidString }
    @objc var title: String { note?.title ?? "" }
    @objc var createdDate: Date? { note?.createdDate }
    @objc var modifiedDate: Date? { note?.modifiedDate }

    @objc var content: String {
        get { note?.content ?? "" }
        set { model?.manager?.setContentNow(id: noteID, content: newValue) }
    }

    @objc var isPinned: Bool {
        get { note?.isPinned ?? false }
        set { model?.manager?.setPinnedNow(id: noteID, pinned: newValue) }
    }

    /// The note's category (its folder in the sidebar), `""` for none.
    @objc var categoryName: String {
        get { model?.categoryName(ofNote: noteID) ?? "" }
        set {
            do { try model?.setCategory(named: newValue, ofNote: noteID) } catch {
                reportScriptSetterError(error, class: "note", key: "categoryName")
            }
        }
    }

    public override nonisolated var objectSpecifier: NSScriptObjectSpecifier? {
        applicationElementSpecifier(key: NotesScriptingModel.notesKey) { self.uniqueID }
    }
}

extension ScriptableNote: ScriptPendingElement {
    /// A made note answers its `make`, and a `set` to it, only once its
    /// insert and any category held for it are stored, or with why not.
    public func whenStored() async -> ScriptingError? {
        await model?.whenStored(noteID: noteID)
    }
}

/// A KVC setter cannot throw, so its error goes to the running command, as
/// the router's own refusals do: the dictionary promises an error for an
/// unknown name, never a silent no-op.
@MainActor
private func reportScriptSetterError(_ error: Error, class className: String, key: String) {
    let scripting = error as? ScriptingError
        ?? .failed(class: className, operation: "set \(key)", reason: String(describing: error))
    scripting.report(to: NSScriptCommand.current())
}

// MARK: - note folder

@MainActor
@objc(ScriptableNoteFolder)
public final class ScriptableNoteFolder: NSObject {

    public let folderID: String
    private weak var model: NotesScriptingModel?

    init(folderID: String, model: NotesScriptingModel) {
        self.folderID = folderID
        self.model = model
        super.init()
    }

    @objc var uniqueID: String { folderID }
    @objc var name: String {
        get { model?.category(folderID)?.name ?? "" }
        set {
            do { try model?.renameCategory(folderID, to: newValue) } catch {
                reportScriptSetterError(error, class: "note folder", key: "name")
            }
        }
    }
    @objc var noteCount: Int { model?.noteCount(inCategory: folderID) ?? 0 }

    /// The folder this one is nested in, or missing value at the top.
    @objc var parentFolder: ScriptableNoteFolder? {
        guard let model, let parent = model.parentID(of: folderID) else { return nil }
        return model.folder(parent)
    }

    /// The parent's id, for `make new note folder with properties {parent id:…}`.
    @objc var parentFolderID: String { model?.parentID(of: folderID) ?? "" }

    /// The folders nested directly in this one.
    @objc var folders: [ScriptableNoteFolder] {
        guard let model else { return [] }
        return model.childIDs(of: folderID).map { model.folder($0) }
    }

    /// The notes in this folder, in the list's order.
    @objc var notes: [ScriptableNote] {
        guard let model else { return [] }
        return model.noteIDs(inCategory: folderID).map { model.scriptable($0) }
    }

    public override nonisolated var objectSpecifier: NSScriptObjectSpecifier? {
        applicationElementSpecifier(key: NotesScriptingModel.foldersKey) { self.uniqueID }
    }
}

// MARK: - note category

@MainActor
@objc(ScriptableNoteCategory)
public final class ScriptableNoteCategory: NSObject {

    public let categoryID: String
    private weak var model: NotesScriptingModel?

    init(categoryID: String, model: NotesScriptingModel) {
        self.categoryID = categoryID
        self.model = model
        super.init()
    }

    @objc var uniqueID: String { categoryID }
    @objc var name: String {
        get { model?.category(categoryID)?.name ?? "" }
        set {
            do { try model?.renameCategory(categoryID, to: newValue) } catch {
                reportScriptSetterError(error, class: "note category", key: "name")
            }
        }
    }
    @objc var noteCount: Int { model?.noteCount(inCategory: categoryID) ?? 0 }

    /// The notes filed under this category.
    @objc var notes: [ScriptableNote] {
        guard let model else { return [] }
        return model.noteIDs(inCategory: categoryID).map { model.scriptable($0) }
    }

    public override nonisolated var objectSpecifier: NSScriptObjectSpecifier? {
        applicationElementSpecifier(key: NotesScriptingModel.categoriesKey) { self.uniqueID }
    }
}

// MARK: - search notes

@objc(SearchNotesCommand)
public final class SearchNotesCommand: MainActorScriptCommand, @unchecked Sendable {
    public override func performMain() -> Any? {
        guard let model = NSApp.scriptingHost?.feature(NotesCoordinator.self)?.scripting else {
            scriptErrorNumber = errAEEventFailed
            scriptErrorString = "Notes are not available."
            return nil
        }
        let query = (directParameter as? String) ?? ""
        // The objects, never their specifiers: the reply's type is `list of
        // note`, and Cocoa converts each note through its own
        // `objectSpecifier`; a specifier handed in raises
        // NSInternalInconsistencyException while the reply is built.
        return model.search(query)
    }
}
