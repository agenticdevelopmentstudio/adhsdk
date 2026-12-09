import AppKit

/// Routes Cocoa Scripting / Apple Events from the host's app delegate (a
/// `ScriptingAppDelegate`) into the features that own each key.
///
/// Two routing surfaces:
///
/// 1. **KVC routing** — `value(forScriptingKey:)` /
///    `setValue(_:forScriptingKey:)` find the `AppFeature` that lists the key
///    in its `scriptingKeys`. The delegate's `value(forUndefinedKey:)` and
///    `setValue(_:forUndefinedKey:)` delegate here.
///
/// 2. **The element registry** — a feature describes each element collection
///    it serves on `application` as a `ScriptableElementCollection` and
///    registers it from `AppFeature.registerScripting(with:)`. The router then
///    serves the collection, lookup by unique ID and by name, `make`,
///    `delete`, `duplicate`, `move` and `set` with no code of its own for the
///    collection. The delegate's NSScriptKeyValueCoding overrides
///    (`value(withUniqueID:inPropertyWithKey:)` and the rest) and the
///    Standard Suite commands (`ScriptMakeCommand`, …) call it, so no
///    collection needs a `valueIn<Key>WithUniqueID:` method.
///
/// The router serves the app commands (`appCommands`, class `command`) itself,
/// from its initialiser: every app has them, so no feature owns them.
@MainActor
public final class ScriptingRouter: NSObject {

    private var keyToContributor: [String: AppFeature] = [:]

    /// The `<window> visible` application properties, by Cocoa key: each a
    /// feature's `ScriptWindow` that names a `visibleKey`. Served here from
    /// the window's own closures, so every feature's property reads and
    /// writes the same way and none writes an accessor.
    private var visibleWindows: [String: ScriptWindow] = [:]

    /// Registered collections, in registration order. A collection registered
    /// again under the same key replaces the earlier one in place.
    private var collections: [ScriptableElementCollection] = []

    public override init() {
        super.init()
        registerAppShellCollections()
    }

    // MARK: - Registration

    /// Maps the feature's `scriptingKeys`, lets it register its element
    /// collections (`AppFeature.registerScripting(with:)`), and adds the
    /// windows it owns (`AppFeature.scriptWindows`) to `ScriptWindows`, for
    /// `list windows`, `open window` and `close window`, and the
    /// `<window> visible` property of each that names a `visibleKey`.
    public func register(_ feature: AppFeature) {
        for key in feature.scriptingKeys {
            keyToContributor[key] = feature
        }
        feature.registerScripting(with: self)
        for window in feature.scriptWindows {
            ScriptWindows.register(window)
            if let key = window.visibleKey {
                visibleWindows[key] = window
            }
        }
    }

    /// Registers an element collection. A second collection under the same key
    /// replaces the first.
    public func register(_ collection: ScriptableElementCollection) {
        if let index = collections.firstIndex(where: { $0.key == collection.key }) {
            collections[index] = collection
        } else {
            collections.append(collection)
        }
    }

    /// The collections every app serves: the registered `AppCommand`s.
    private func registerAppShellCollections() {
        register(ScriptableElementCollection(
            key: "appCommands",
            className: "command",
            elements: { ScriptableAppCommand.all },
            properties: [.readOnly("uniqueID"), .readOnly("name"), .readOnly("category"), .readOnly("isEnabled")]))
    }

    // MARK: - Collections

    public func collection(forKey key: String) -> ScriptableElementCollection? {
        collections.first { $0.key == key }
    }

    public func collection(forClassName className: String) -> ScriptableElementCollection? {
        collections.first { $0.className == className }
    }

    /// Every registered collection key, in registration order.
    public var collectionKeys: [String] { collections.map(\.key) }

    public func elements(forKey key: String) throws -> [AnyObject] {
        try requireCollection(forKey: key).elements()
    }

    public func element(forKey key: String, uniqueID: Any) -> AnyObject? {
        collection(forKey: key)?.element(uniqueID: uniqueID)
    }

    public func element(forKey key: String, named name: Any) -> AnyObject? {
        collection(forKey: key)?.element(named: name)
    }

    // MARK: - Standard Suite operations

    /// The key under which `make` hands a collection the container its `at`
    /// location named, when that is not the application.
    public static let makeContainerKey = "__makeContainer"

    /// `make new <className> with properties {…}`. Refused, before anything is
    /// made, when the class is unregistered or cannot be made, or when any
    /// property is unknown, read-only or of the wrong type. `container` is the
    /// object an `at` location names (`at end of project tabs of project
    /// window 2` names that window); it reaches the collection's `make` under
    /// `Self.makeContainerKey`, after the script's properties are checked.
    public func make(
        className: String, properties: [String: Any] = [:], container: AnyObject? = nil
    ) throws -> AnyObject {
        guard let collection = collection(forClassName: className) else {
            throw ScriptingError.unknownCollection(className)
        }
        guard let make = collection.make else {
            throw ScriptingError.unsupported(class: className, operation: "make")
        }
        for (key, value) in properties.sorted(by: { $0.key < $1.key }) {
            _ = try validatedProperty(key, value: value, in: collection)
        }
        var handed = properties
        if let container { handed[Self.makeContainerKey] = container }
        return try make(handed)
    }

    /// `delete <element>`. Refused when the collection cannot delete, or when
    /// the element is not (or no longer) one of its elements.
    public func delete(_ element: AnyObject, fromKey key: String) throws {
        let collection = try requireCollection(forKey: key)
        guard let delete = collection.delete else {
            throw ScriptingError.unsupported(class: collection.className, operation: "delete")
        }
        try requireMember(element, of: collection)
        try delete(element)
    }

    /// `duplicate <element>`. Refused when the collection cannot duplicate.
    public func duplicate(_ element: AnyObject, inKey key: String) throws -> AnyObject {
        let collection = try requireCollection(forKey: key)
        guard let duplicate = collection.duplicate else {
            throw ScriptingError.unsupported(class: collection.className, operation: "duplicate")
        }
        try requireMember(element, of: collection)
        return try duplicate(element)
    }

    /// `move <element> to <index>`. Refused when the collection cannot move.
    public func move(_ element: AnyObject, inKey key: String, to index: Int) throws {
        let collection = try requireCollection(forKey: key)
        guard let move = collection.move else {
            throw ScriptingError.unsupported(class: collection.className, operation: "move")
        }
        try requireMember(element, of: collection)
        try move(element, index)
    }

    /// `move <element> to <container>`. Refused when the collection cannot
    /// move its elements into another object.
    public func move(_ element: AnyObject, inKey key: String, into destination: AnyObject) throws {
        let collection = try requireCollection(forKey: key)
        guard let moveInto = collection.moveInto else {
            throw ScriptingError.unsupported(class: collection.className, operation: "move")
        }
        try requireMember(element, of: collection)
        try moveInto(element, destination)
    }

    /// `set <property> of <element> to <value>`. Refused when the property is
    /// unknown, read-only or given a value of the wrong type. `ScriptSetCommand`
    /// (the Standard Suite's `set`) calls it for every registered collection.
    public func setValue(
        _ value: Any, forProperty key: String, of element: AnyObject, inKey collectionKey: String
    ) throws {
        let collection = try requireCollection(forKey: collectionKey)
        let property = try validatedProperty(key, value: value, in: collection)
        try property.assign(value, to: element, className: collection.className)
    }

    private func requireCollection(forKey key: String) throws -> ScriptableElementCollection {
        guard let collection = collection(forKey: key) else {
            throw ScriptingError.unknownCollection(key)
        }
        return collection
    }

    private func requireMember(_ element: AnyObject, of collection: ScriptableElementCollection) throws {
        guard collection.contains(element) else {
            let id = ScriptableElementCollection.string(forKey: "uniqueID", of: element)
                ?? String(describing: element)
            throw ScriptingError.noSuchElement(class: collection.className, id: id)
        }
    }

    private func validatedProperty(
        _ key: String, value: Any, in collection: ScriptableElementCollection
    ) throws -> ScriptableProperty {
        guard let property = collection.property(forKey: key) else {
            throw ScriptingError.unknownProperty(class: collection.className, key: key)
        }
        guard property.isWritable else {
            throw ScriptingError.readOnlyProperty(class: collection.className, key: key)
        }
        guard property.accepts(value) else {
            throw ScriptingError.wrongType(class: collection.className, key: key)
        }
        return property
    }

    // MARK: - KVC routing (called from the delegate)

    /// Whether a feature or a registered collection answers the key.
    @objc public func handles(key: String) -> Bool {
        keyToContributor[key] != nil || visibleWindows[key] != nil || collection(forKey: key) != nil
    }

    /// A registered collection's elements, else the owning feature's value.
    @objc public func value(forScriptingKey key: String) -> Any? {
        if let collection = collection(forKey: key) {
            return collection.elements()
        }
        if let window = visibleWindows[key] {
            return window.isVisible
        }
        return keyToContributor[key]?.value(forScriptingKey: key)
    }

    /// Writes through the owning feature. `false` when no feature owns the key
    /// (a collection is never set as a whole).
    @discardableResult
    public func setValue(_ value: Any?, forScriptingKey key: String) -> Bool {
        if let window = visibleWindows[key] {
            // The dictionary types the property boolean, so Cocoa Scripting
            // has already coerced the value; anything else changes nothing.
            if let visible = value as? Bool {
                window.setVisible(visible)
            }
            return true
        }
        guard let contributor = keyToContributor[key] else { return false }
        contributor.setValue(value, forScriptingKey: key)
        return true
    }
}
