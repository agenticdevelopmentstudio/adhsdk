import AppKit

/// One element collection a feature serves on `application`, registered with
/// the app's `ScriptingRouter` from `AppFeature.registerScripting(with:)`.
///
/// The router serves everything Cocoa Scripting asks of the collection from
/// this description alone: the elements, lookup by unique ID and by name,
/// `make`, `delete`, `duplicate`, `move` and `set`. A feature therefore never
/// writes a `valueIn<Key>WithUniqueID:` method or an accessor on
/// `NSApplication`; it describes the collection once and the router does the
/// rest.
///
/// ```swift
/// router.register(ScriptableElementCollection(
///     key: "notations", className: "notation",
///     elements: { [weak self] in self?.scriptableNotations() ?? [] },
///     make: { properties in try self.makeNotation(properties) },
///     delete: { element in try self.delete(element) },
///     properties: [.readWrite("content", as: String.self)]))
/// ```
///
/// Elements are found by their KVC `uniqueID` (compared as a `String`; a
/// specifier of any other type matches nothing) and by their KVC `name` (the
/// first match in collection order when names repeat).
@MainActor
public struct ScriptableElementCollection {

    /// The KVC key on `application` (the sdef element's cocoa key), e.g.
    /// `"notations"`.
    public let key: String

    /// The sdef class name of one element, e.g. `"notation"`. What `make new
    /// <class>` names.
    public let className: String

    /// The elements, in the order a script sees them. Called on every read:
    /// the router keeps no copy.
    public let elements: () -> [AnyObject]

    /// Finds one element by its unique ID without building every element
    /// first, for a collection whose elements are costly to make (a wrapper
    /// per pane in every window). `nil` searches `elements()`.
    public let lookup: ((String) -> AnyObject?)?

    /// Finds an element by name when `elements()` is not every name the class
    /// answers to (a refused setting is named, but never listed). Nil: the
    /// elements are searched by their `name`.
    public let nameLookup: ((String) -> AnyObject?)?

    /// Makes a new element from properties the router has already validated
    /// against `properties` (every key declared, writable and of the right
    /// type). The closure owns setting them, because a model usually needs
    /// them at creation. `nil` when the model cannot make elements: `make` is
    /// then refused.
    public let make: (([String: Any]) throws -> AnyObject)?

    /// Deletes an element the router has checked is in the collection. `nil`
    /// when the model cannot delete: `delete` is then refused.
    public let delete: ((AnyObject) throws -> Void)?

    /// Returns a copy of an element. `nil` when the model cannot duplicate.
    public let duplicate: ((AnyObject) throws -> AnyObject)?

    /// Moves an element so it ends at an index in the collection (its index
    /// among the other elements, as `remove` then `insert(at:)` places it).
    /// `nil` when the model cannot reorder.
    public let move: ((AnyObject, Int) throws -> Void)?

    /// `move <element> to <container>`: puts the element in another object
    /// (a note into a note folder, a tab into a window). Given the element
    /// and the object the script named as the destination; throws
    /// `ScriptingError.wrongType` for a destination it cannot hold it.
    public let moveInto: ((AnyObject, AnyObject) throws -> Void)?

    /// Every property a script may name in `make … with properties` or `set`.
    /// A key not listed here is refused as unknown.
    public let properties: [ScriptableProperty]

    public init(
        key: String,
        className: String,
        elements: @escaping () -> [AnyObject],
        lookup: ((String) -> AnyObject?)? = nil,
        nameLookup: ((String) -> AnyObject?)? = nil,
        make: (([String: Any]) throws -> AnyObject)? = nil,
        delete: ((AnyObject) throws -> Void)? = nil,
        duplicate: ((AnyObject) throws -> AnyObject)? = nil,
        move: ((AnyObject, Int) throws -> Void)? = nil,
        moveInto: ((AnyObject, AnyObject) throws -> Void)? = nil,
        properties: [ScriptableProperty] = []
    ) {
        self.key = key
        self.className = className
        self.elements = elements
        self.lookup = lookup
        self.nameLookup = nameLookup
        self.make = make
        self.delete = delete
        self.duplicate = duplicate
        self.move = move
        self.moveInto = moveInto
        self.properties = properties
    }

    /// The declared property for a KVC key, if any.
    public func property(forKey key: String) -> ScriptableProperty? {
        properties.first { $0.key == key }
    }

    /// The element whose KVC `uniqueID` is the given string, through
    /// `lookup` when there is one, else the first in `elements()`. A
    /// specifier that is not a `String` (a script's `id 7`) matches nothing
    /// rather than being coerced.
    public func element(uniqueID: Any) -> AnyObject? {
        guard let wanted = uniqueID as? String else { return nil }
        if let lookup { return lookup(wanted) }
        return elements().first { Self.string(forKey: "uniqueID", of: $0) == wanted }
    }

    /// The first element, in collection order, whose KVC `name` is the given
    /// string.
    public func element(named name: Any) -> AnyObject? {
        guard let wanted = name as? String else { return nil }
        if let nameLookup { return nameLookup(wanted) }
        return elements().first { Self.string(forKey: "name", of: $0) == wanted }
    }

    /// Whether the element is one of the collection's (`isSame`).
    public func contains(_ element: AnyObject) -> Bool {
        elements().contains { Self.isSame($0, element) }
    }

    /// Whether two references name one element: the same object, or two
    /// objects of one class with the same non-empty KVC `uniqueID`. A
    /// collection may hand out a fresh wrapper on every read (a project
    /// tab, a pane), so the object a script's specifier resolved to is
    /// never the one `elements()` returns a moment later.
    public static func isSame(_ lhs: AnyObject, _ rhs: AnyObject) -> Bool {
        if lhs === rhs { return true }
        guard type(of: lhs) == type(of: rhs),
              let left = string(forKey: "uniqueID", of: lhs), !left.isEmpty else { return false }
        return left == string(forKey: "uniqueID", of: rhs)
    }

    /// A string KVC value, read only when the object answers the getter, so
    /// an element without the key is a miss rather than an
    /// `NSUndefinedKeyException`.
    static func string(forKey key: String, of element: AnyObject) -> String? {
        guard let object = element as? NSObject,
              object.responds(to: NSSelectorFromString(key)) else { return nil }
        return object.value(forKey: key) as? String
    }
}

/// One property of an element class, as `make` and `set` validate it.
@MainActor
public struct ScriptableProperty {

    /// The KVC key, e.g. `"content"`.
    public let key: String

    /// Whether a script may set it. A read-only property is refused in both
    /// `make … with properties` and `set`.
    public let isWritable: Bool

    /// Whether a value is of the property's type. A value it rejects is
    /// refused before anything changes.
    public let accepts: (Any) -> Bool

    /// Writes a validated value to an element. `nil` uses KVC
    /// `setValue(_:forKey:)` on an `NSObject` element.
    public let apply: ((AnyObject, Any) throws -> Void)?

    public init(
        key: String,
        isWritable: Bool,
        accepts: @escaping (Any) -> Bool = { _ in true },
        apply: ((AnyObject, Any) throws -> Void)? = nil
    ) {
        self.key = key
        self.isWritable = isWritable
        self.accepts = accepts
        self.apply = apply
    }

    /// A property a script can read but never set.
    public static func readOnly(_ key: String) -> ScriptableProperty {
        ScriptableProperty(key: key, isWritable: false)
    }

    /// A property a script can set to a value of type `T`.
    public static func readWrite<T>(
        _ key: String,
        as type: T.Type,
        apply: ((AnyObject, Any) throws -> Void)? = nil
    ) -> ScriptableProperty {
        ScriptableProperty(key: key, isWritable: true, accepts: { $0 is T }, apply: apply)
    }

    /// Writes the value through `apply`, or KVC when there is none.
    func assign(_ value: Any, to element: AnyObject, className: String) throws {
        if let apply {
            try apply(element, value)
            return
        }
        guard let object = element as? NSObject else {
            throw ScriptingError.unsupported(class: className, operation: "set \(key)")
        }
        object.setValue(value, forKey: key)
    }
}

/// An element whose model stores it, or a write to it, after the command
/// that made or set it has run. `make`, `set` and `delete` wait for `whenStored()` and
/// report its error, so a script never gets a reference to an element, or a
/// success for a write, the store then refused.
@MainActor
public protocol ScriptPendingElement: AnyObject {
    /// `nil` once the element and every write to it so far are stored (at
    /// once when they already were), or the error that kept one out.
    func whenStored() async -> ScriptingError?
}

/// Why the router refused a scripting request. Each case carries the class or
/// key it is about, so the message a script sees names it.
public enum ScriptingError: Error, Equatable, CustomStringConvertible {
    /// No collection is registered for this key or class name.
    case unknownCollection(String)
    /// The class has no property with this key.
    case unknownProperty(class: String, key: String)
    /// The property cannot be set.
    case readOnlyProperty(class: String, key: String)
    /// The value is not of the property's type.
    case wrongType(class: String, key: String)
    /// The model does not support the operation (`make`, `delete`,
    /// `duplicate`, `move`, …).
    case unsupported(class: String, operation: String)
    /// No element of the class has this id (or it was already deleted).
    case noSuchElement(class: String, id: String)
    /// The model tried and could not: the store refused the write, or the
    /// element could not be placed. `reason` says why, for the script.
    case failed(class: String, operation: String, reason: String)

    /// The number a script's `on error number n` sees.
    ///
    /// Cocoa's own constants where the case is Cocoa's notion
    /// (`NSUnknownKeyScriptError`, `NSArgumentsWrongScriptError`,
    /// `NSOperationNotSupportedForKeyScriptError`, which the scripting design
    /// names for an unsupported operation); AppleScript's where a script
    /// author already knows the number: `errOSACantAssign` (-10006, "Can't
    /// set") for a read-only property and `errAENoSuchObject` (-1728, what a
    /// specifier that resolves to nothing raises) for a missing element.
    public var scriptErrorNumber: Int {
        switch self {
        case .unknownCollection, .unknownProperty:
            return NSUnknownKeyScriptError
        case .readOnlyProperty:
            return Int(errOSACantAssign)
        case .wrongType:
            return NSArgumentsWrongScriptError
        case .unsupported:
            return NSOperationNotSupportedForKeyScriptError
        case .noSuchElement:
            return Int(errAENoSuchObject)
        case .failed:
            return Int(errAEEventFailed)
        }
    }

    /// The message a script sees; it always names the class.
    public var message: String {
        switch self {
        case .unknownCollection(let name):
            return "No scriptable class or element “\(name)” is registered."
        case .unknownProperty(let className, let key):
            return "The \(className) class has no property “\(key)”."
        case .readOnlyProperty(let className, let key):
            return "The \(className) property “\(key)” is read-only."
        case .wrongType(let className, let key):
            return "The value given for the \(className) property “\(key)” is of the wrong type."
        case .unsupported(let className, let operation):
            return "The \(className) class does not support \(operation)."
        case .noSuchElement(let className, let id):
            return "No \(className) with id “\(id)”."
        case .failed(let className, let operation, let reason):
            return "The \(className) could not be \(operation): \(reason)"
        }
    }

    public var description: String { message }

    /// Reports the error to a script command, so the script gets an error
    /// rather than a silent nil.
    public func report(to command: NSScriptCommand?) {
        guard let command else { return }
        command.scriptErrorNumber = scriptErrorNumber
        command.scriptErrorString = message
    }
}
