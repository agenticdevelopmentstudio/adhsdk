import AgenticDeveloperHubSDKDatabase
import AppKit

/// One visit in the browser history (`BrowserVisit`): `history item` in the
/// dictionary. A copy of the row as it was read; deleting it removes the
/// row. A private window's pages are never visits, so none is ever one of
/// these.
@MainActor
@objc(ScriptableHistoryItem)
public final class ScriptableHistoryItem: NSObject {

    public let visit: BrowserVisit

    public init(visit: BrowserVisit) {
        self.visit = visit
        super.init()
    }

    @objc var uniqueID: String { String(visit.id) }
    @objc var historyTitle: String { visit.title }
    @objc var historyURL: String { visit.url.absoluteString }
    @objc var visitDate: Date { visit.visitedAt }

    public override nonisolated var objectSpecifier: NSScriptObjectSpecifier? {
        applicationElementSpecifier(key: BrowserScripting.Key.history) { self.uniqueID }
    }
}

/// One entry in the hidden-items list (`BrowserHiddenItem`): `hidden item`
/// in the dictionary, an element the page hides from the person (`for agent`
/// false) or from the agent (true).
///
/// A `ScriptPendingElement`: `make` and `set enabled` answer once the store
/// has written the row, with its refusal when it would not, so a script never
/// holds an item the store does not have. Its id is the row's, known once
/// the row is stored.
@MainActor
@objc(ScriptableHiddenItem)
public final class ScriptableHiddenItem: NSObject, ScriptPendingElement {

    public private(set) var item: BrowserHiddenItem
    private var pending: Task<ScriptingError?, Never>?
    /// The store's add, while this item is one `store` is still adding: its
    /// stored row, which carries the id a later write needs.
    private var adding: Task<Result<BrowserHiddenItem, any Error>, Never>?

    public init(item: BrowserHiddenItem) {
        self.item = item
        super.init()
    }

    /// An item `store` is still adding.
    init(adding item: BrowserHiddenItem, to store: any BrowserHiddenItemsStoring) {
        self.item = item
        super.init()
        let adding = Task { @MainActor () -> Result<BrowserHiddenItem, any Error> in
            do { return .success(try await store.add(item)) } catch { return .failure(error) }
        }
        self.adding = adding
        pending = Task { @MainActor [weak self] in
            switch await adding.value {
            case .success(let stored):
                self?.item = stored
                return nil
            case .failure(let error):
                return .failed(
                    class: BrowserScripting.Class.hiddenItem, operation: "made", reason: error.localizedDescription)
            }
        }
    }

    /// Turns the item on or off at once, writing it after anything already
    /// on its way. The id is taken now, or from the add still on its way,
    /// never from this wrapper later: a script's reference is often freed as
    /// soon as the command returns, and the write must not go with it.
    func setEnabled(_ isOn: Bool, in store: any BrowserHiddenItemsStoring) {
        item.enabled = isOn
        let earlier = pending
        let knownID = item.id
        let adding = self.adding
        pending = Task { @MainActor in
            if let error = await earlier?.value { return error }
            let addedID = try? await adding?.value.get().id
            guard let id = knownID ?? addedID else { return nil }
            do {
                try await store.setEnabled(id, isOn)
                return nil
            } catch {
                return .failed(
                    class: BrowserScripting.Class.hiddenItem, operation: "changed",
                    reason: error.localizedDescription)
            }
        }
    }

    public func whenStored() async -> ScriptingError? {
        await pending?.value
    }

    @objc var uniqueID: String { item.id.map(String.init) ?? "" }
    @objc var hiddenSite: String { item.site }
    @objc var hiddenSelector: String { item.selector }
    @objc var hiddenLabel: String { item.label }
    @objc var hiddenForAgent: Bool { item.list == .agent }
    @objc var hiddenEnabled: Bool { item.enabled }

    public override nonisolated var objectSpecifier: NSScriptObjectSpecifier? {
        applicationElementSpecifier(key: BrowserScripting.Key.hidden) { self.uniqueID }
    }
}

/// One installed web extension of the global profile (`BrowserExtension`):
/// `extension` in the dictionary. A copy of what the library reported when
/// it was read.
@MainActor
@objc(ScriptableBrowserExtension)
public final class ScriptableBrowserExtension: NSObject, ScriptPendingElement {

    public let info: BrowserExtension
    /// The removal a script's `delete` started, which the command waits for.
    var removal: Task<ScriptingError?, Never>?

    public init(info: BrowserExtension) {
        self.info = info
        super.init()
    }

    @objc var uniqueID: String { info.id }
    @objc var name: String { info.name }
    @objc var extensionVersion: String { info.version }
    @objc var extensionSummary: String { info.summary }
    @objc var extensionFromWebStore: Bool { info.isFromWebStore }
    @objc var extensionEnabled: Bool { info.isEnabled }

    public func whenStored() async -> ScriptingError? {
        await removal?.value
    }

    public override nonisolated var objectSpecifier: NSScriptObjectSpecifier? {
        applicationElementSpecifier(key: BrowserScripting.Key.extensions) { self.uniqueID }
    }
}
