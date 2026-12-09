import AppKit

/// What a Standard Suite command came to, once its class or key is resolved.
public enum StandardScriptOutcome {
    /// No registered collection claims the class or key: the command falls
    /// back to Cocoa's own implementation.
    case notClaimed
    /// The registry did it; the value is what the script gets back.
    case handled(Any?)
    /// The registry refused; the script gets this error.
    case failed(ScriptingError)
}

/// The logic of `make`, `delete`, `duplicate`, `move` and `set` against a router,
/// apart from the Apple Event that carries them, so it is testable without
/// one. The `NSScriptCommand` subclasses below resolve the class, the key and
/// the receivers and call these.
@MainActor
public enum StandardScriptOperations {

    /// `make new <className> with properties {…}`.
    public static func make(
        router: ScriptingRouter?, className: String, properties: [String: Any], container: AnyObject? = nil
    ) -> StandardScriptOutcome {
        makePending(router: router, className: className, properties: properties, container: container).outcome
    }

    /// `make`, and the made element when it is a `ScriptPendingElement`
    /// still to be stored, which the command waits for before answering.
    public static func makePending(
        router: ScriptingRouter?, className: String, properties: [String: Any], container: AnyObject? = nil
    ) -> (outcome: StandardScriptOutcome, pending: ScriptPendingElement?) {
        guard let router, router.collection(forClassName: className) != nil else { return (.notClaimed, nil) }
        var pending: ScriptPendingElement?
        let outcome = run {
            let element = try router.make(className: className, properties: properties, container: container)
            pending = element as? ScriptPendingElement
            return specifierOrElement(element)
        }
        return (outcome, pending)
    }

    /// `delete <receivers>`: one element or a list.
    public static func delete(
        router: ScriptingRouter?, key: String?, receivers: Any?
    ) -> StandardScriptOutcome {
        guard let router, let key, router.collection(forKey: key) != nil else { return .notClaimed }
        return run {
            for element in elements(of: receivers) {
                try router.delete(element, fromKey: key)
            }
            return nil
        }
    }

    /// `duplicate <receivers>`: the copy, or a list of copies for a list.
    public static func duplicate(
        router: ScriptingRouter?, key: String?, receivers: Any?
    ) -> StandardScriptOutcome {
        guard let router, let key, let collection = router.collection(forKey: key) else { return .notClaimed }
        guard collection.duplicate != nil else {
            return .failed(.unsupported(class: collection.className, operation: "duplicate"))
        }
        return run {
            let copies = try elements(of: receivers).map { try router.duplicate($0, inKey: key) }
            let answers = copies.map(specifierOrElement)
            return receivers is [Any] ? answers : answers.first ?? nil
        }
    }

    /// `move <receivers> to <index>`, or `to <sibling>`, which goes in front
    /// of that sibling. `index` is the insertion point in the
    /// collection as it is before the move (`NSPositionalSpecifier`'s
    /// `insertionIndex`: `after item 3` is 3), and `nil` when the destination
    /// did not resolve to a position. `toKey`, the destination's insertion
    /// key, must be the collection's own when given. The collection's `move`
    /// is handed each element's final index, so a later destination is not
    /// off by the element's own removal, and a list keeps its order.
    ///
    /// `beside` is a `before`/`after` location's anchor, however the script
    /// named it (`before project tab 1 of project window id "…"` arrives with
    /// the window as its container, not the application). When the anchor is
    /// an element of this collection, the location is a position next to it,
    /// never a move into the anchor's container.
    public static func move(
        router: ScriptingRouter?, key: String?, receivers: Any?, toIndex index: Int?, toKey: String? = nil,
        into destination: AnyObject? = nil, beside: (anchor: AnyObject, after: Bool)? = nil
    ) -> StandardScriptOutcome {
        guard let router, let key, let collection = router.collection(forKey: key) else { return .notClaimed }
        var index = index
        var toKey = toKey
        var destination = destination
        if let beside, collection.contains(beside.anchor) {
            let same = { (item: AnyObject) in ScriptableElementCollection.isSame(item, beside.anchor) }
            guard let position = try? router.elements(forKey: key).firstIndex(where: same) else {
                return .failed(.wrongType(class: collection.className, key: "to"))
            }
            index = position + (beside.after ? 1 : 0)
            toKey = nil
            destination = nil
        }
        if let destination, collection.contains(destination) {
            // `move tab 3 to tab 1` names a sibling in the same collection:
            // a position (the sibling's), not a container to move into.
            let same = { (item: AnyObject) in ScriptableElementCollection.isSame(item, destination) }
            guard let position = try? router.elements(forKey: key).firstIndex(where: same) else {
                return .failed(.wrongType(class: collection.className, key: "to"))
            }
            index = position
        } else if let destination {
            guard collection.moveInto != nil else {
                return .failed(.unsupported(class: collection.className, operation: "move"))
            }
            return run {
                for element in elements(of: receivers) {
                    try router.move(element, inKey: key, into: destination)
                }
                return nil
            }
        }
        guard collection.move != nil else {
            return .failed(.unsupported(class: collection.className, operation: "move"))
        }
        guard let index, toKey == nil || toKey == key else {
            return .failed(.wrongType(class: collection.className, key: "to"))
        }
        return run {
            let moving = elements(of: receivers)
            let before = try router.elements(forKey: key)
            // The element the moved ones go in front of: the first one at or
            // after the insertion point that is not itself moving (none: the end).
            let anchor = before[min(max(index, 0), before.count)...].first { item in
                !moving.contains { ScriptableElementCollection.isSame($0, item) }
            }
            for element in moving {
                let rest = try router.elements(forKey: key)
                    .filter { !ScriptableElementCollection.isSame($0, element) }
                let position = anchor.flatMap { anchor in
                    rest.firstIndex { ScriptableElementCollection.isSame($0, anchor) }
                } ?? rest.count
                try router.move(element, inKey: key, to: position)
            }
            return nil
        }
    }

    /// `set <property> of <receivers> to <value>`, where `key` is the
    /// collection the receivers were named in. Claimed only when the
    /// collection is registered and every receiver is one of its elements
    /// (a nested element under a key of the same name is Cocoa's); then the
    /// collection's declared `ScriptableProperty` rules apply, so a read-only
    /// property, an unknown one or a value of the wrong type is refused
    /// before anything is written.
    public static func set(
        router: ScriptingRouter?, key: String?, receivers: Any?, property: String?, value: Any?
    ) -> StandardScriptOutcome {
        guard let router, let key, let property, let value,
              let collection = router.collection(forKey: key) else { return .notClaimed }
        let targets = elements(of: receivers)
        guard !targets.isEmpty, targets.allSatisfy({ collection.contains($0) }) else { return .notClaimed }
        return run {
            for element in targets {
                try router.setValue(value, forProperty: property, of: element, inKey: key)
            }
            return nil
        }
    }

    /// The elements a `delete`, `duplicate` or `move` names: what its key
    /// specifier resolves to. Never the command's `evaluatedReceivers`: Cocoa
    /// sets those commands' receivers to the *container* of what the script
    /// named (for `delete notation id "…"`, the application), and keeps the
    /// specifier of the elements themselves as `keySpecifier`. Reading the
    /// receivers sent the application to the router, which refused it as
    /// "No notation with id “<NSApplication …>”".
    public static func targets(of keySpecifier: NSScriptObjectSpecifier?) -> Any? {
        keySpecifier?.objectsByEvaluatingSpecifier
    }

    /// Reports a refusal to the command and answers what the command returns.
    /// `nil` for `.notClaimed` too; the commands check for it first.
    public static func finish(_ outcome: StandardScriptOutcome, on command: NSScriptCommand) -> Any? {
        switch outcome {
        case .notClaimed:
            return nil
        case .handled(let value):
            return value
        case .failed(let error):
            error.report(to: command)
            return nil
        }
    }

    private static func run(_ body: () throws -> Any?) -> StandardScriptOutcome {
        do {
            return .handled(try body())
        } catch let error as ScriptingError {
            return .failed(error)
        } catch {
            return .failed(.unsupported(class: "element", operation: String(describing: error)))
        }
    }

    /// The receivers that may still have a write to store, which `set` waits
    /// for (`ScriptPendingElement.whenStored`) before it answers.
    public static func pendingElements(of receivers: Any?) -> [ScriptPendingElement] {
        elements(of: receivers).compactMap { $0 as? ScriptPendingElement }
    }

    private static func elements(of receivers: Any?) -> [AnyObject] {
        switch receivers {
        case let list as [Any]: return list.map { $0 as AnyObject }
        case .some(let one): return [one as AnyObject]
        case .none: return []
        }
    }

    /// A made element's object specifier when it has one, so the script gets a
    /// reference it can use; otherwise the element itself.
    private static func specifierOrElement(_ element: AnyObject) -> Any {
        (element as? NSObject)?.objectSpecifier ?? element
    }
}

// MARK: - The commands

/// `make` (the Standard Suite's `core/crel`), through the element registry for
/// a registered class, Cocoa's `NSCreateCommand` otherwise.
@objc(ScriptMakeCommand)
public final class ScriptMakeCommand: NSCreateCommand {
    public override func performDefaultImplementation() -> Any? {
        let box = StandardCommandBox(self)
        MainActor.assumeIsolated {
            let command = box.command
            guard let className = command.createClassDescription.className else { return }
            let (outcome, pending) = StandardScriptOperations.makePending(
                router: NSApp.scriptingHost?.scriptingRouter,
                className: className,
                properties: command.resolvedKeyDictionary,
                container: Self.container(of: command))
            box.finish(outcome)
            guard let pending, case .handled = outcome else { return }
            // Answer only once the model has stored it, with its refusal if
            // it could not.
            command.suspendExecution()
            Task { @MainActor in
                let error = await pending.whenStored()
                error?.report(to: box.command)
                // Asked again: an element whose id is only known once it is
                // stored (a window opened on a background load) had none to
                // put in the specifier `make` built first.
                let stored = (pending as? NSObject)?.objectSpecifier ?? box.result
                box.command.resumeExecution(withResult: error == nil ? stored : nil)
            }
        }
        return box.claimed ? box.result : super.performDefaultImplementation()
    }

    /// The object the `at` location names, nil for none or the application:
    /// `at end of project tabs of project window id 3` is that window.
    private static func container(of command: NSCreateCommand) -> AnyObject? {
        guard let location = command.arguments?["Location"] as? NSPositionalSpecifier else { return nil }
        location.evaluate()
        guard let container = location.insertionContainer, !(container is NSApplication) else { return nil }
        return container as AnyObject
    }
}

/// `delete` (`core/delo`).
@objc(ScriptDeleteCommand)
public final class ScriptDeleteCommand: NSDeleteCommand {
    public override func performDefaultImplementation() -> Any? {
        let box = StandardCommandBox(self)
        MainActor.assumeIsolated {
            let command = box.command
            let receivers = StandardScriptOperations.targets(of: command.keySpecifier)
            let outcome = StandardScriptOperations.delete(
                router: NSApp.scriptingHost?.scriptingRouter,
                key: command.keySpecifier.key,
                receivers: receivers)
            box.finish(outcome)
            let pending = StandardScriptOperations.pendingElements(of: receivers)
            guard !pending.isEmpty, case .handled = outcome else { return }
            // A model that removes the element later (a branch git deletes)
            // answers once it is gone, with the refusal if it was kept.
            command.suspendExecution()
            Task { @MainActor in
                var failure: ScriptingError?
                for element in pending {
                    if let error = await element.whenStored(), failure == nil { failure = error }
                }
                failure?.report(to: box.command)
                box.command.resumeExecution(withResult: failure == nil ? box.result : nil)
            }
        }
        return box.claimed ? box.result : super.performDefaultImplementation()
    }
}

/// `duplicate` (`core/clon`).
@objc(ScriptDuplicateCommand)
public final class ScriptDuplicateCommand: NSCloneCommand {
    public override func performDefaultImplementation() -> Any? {
        let box = StandardCommandBox(self)
        MainActor.assumeIsolated {
            let command = box.command
            let outcome = StandardScriptOperations.duplicate(
                router: NSApp.scriptingHost?.scriptingRouter,
                key: command.keySpecifier.key,
                receivers: StandardScriptOperations.targets(of: command.keySpecifier))
            box.finish(outcome)
        }
        return box.claimed ? box.result : super.performDefaultImplementation()
    }
}

/// `move` (`core/move`).
@objc(ScriptMoveCommand)
public final class ScriptMoveCommand: NSMoveCommand {
    public override func performDefaultImplementation() -> Any? {
        let box = StandardCommandBox(self)
        MainActor.assumeIsolated {
            let command = box.command
            let destination = command.destination
            let outcome = StandardScriptOperations.move(
                router: NSApp.scriptingHost?.scriptingRouter,
                key: command.keySpecifier.key,
                receivers: StandardScriptOperations.targets(of: command.keySpecifier),
                toIndex: destination?.index,
                toKey: destination?.key,
                into: destination == nil ? command.destinationObject : nil,
                beside: command.besideAnchor)
            box.finish(outcome)
        }
        return box.claimed ? box.result : super.performDefaultImplementation()
    }

    /// The object a `move … to <object>` names when it is not the
    /// application: the object itself for `to folder "Work"`, its container
    /// for `to end of notes of folder "Work"` or `to before note 1 of …`.
    var destinationObject: AnyObject? {
        let raw = arguments?["ToLocation"]
        let specifier: NSScriptObjectSpecifier?
        var wholeObject = true
        if let location = raw as? NSPositionalSpecifier {
            specifier = location.objectSpecifier
            wholeObject = location.position == .replace
        } else {
            specifier = raw as? NSScriptObjectSpecifier
        }
        guard let specifier else { return nil }
        let target = wholeObject ? specifier : specifier.container
        guard let object = target?.objectsByEvaluatingSpecifier,
              !(object is NSApplication),
              !(object is [Any]) else { return nil }
        return object as AnyObject
    }

    /// The element a `before`/`after` location names, and which side of it,
    /// whatever container the script reached it through.
    var besideAnchor: (anchor: AnyObject, after: Bool)? {
        guard let location = arguments?["ToLocation"] as? NSPositionalSpecifier,
              location.position == .before || location.position == .after,
              let object = location.objectSpecifier.objectsByEvaluatingSpecifier,
              !(object is [Any]), !(object is NSApplication) else { return nil }
        return (object as AnyObject, location.position == .after)
    }

    /// The `to` location as an insertion index and the key it inserts into,
    /// when it resolves. A destination in another container is refused.
    /// `to <object>` arrives as a `.replace` location whose container is the
    /// application; it names the object (`destinationObject`), never an index
    /// in the object's own collection.
    private var destination: (index: Int, key: String?)? {
        guard let location = arguments?["ToLocation"] as? NSPositionalSpecifier,
              location.position != .replace else { return nil }
        location.evaluate()
        let index = location.insertionIndex
        guard index >= 0 else { return nil }
        if let container = location.insertionContainer, !(container is NSApplication) { return nil }
        return (index, location.insertionKey)
    }
}

/// `set` (`core/setd`): a property of an element a registered collection
/// serves is written through the router (`StandardScriptOperations.set`), so
/// the collection's read-only and type rules apply; anything else is Cocoa's
/// `NSSetCommand`.
@objc(ScriptSetCommand)
public final class ScriptSetCommand: NSSetCommand {
    public override func performDefaultImplementation() -> Any? {
        let box = StandardCommandBox(self)
        MainActor.assumeIsolated {
            let command = box.command
            let property = command.keySpecifier
            // NSSetCommand keeps the object being set as its receivers
            // specifier, leaving the key specifier without a container, and a
            // `to` of type `any` arrives as an undecoded descriptor.
            // `missing value` decodes to nil and goes on as NSNull, so the
            // property's type check refuses it; left unclaimed, Cocoa would
            // write nil by KVC into a property that cannot hold it.
            guard let container = property.container ?? command.receiversSpecifier,
                  let raw = command.evaluatedArguments?["Value"] else { return }
            let value = ScriptDescriptorValue.decode(raw) ?? NSNull()
            let receivers = StandardScriptOperations.targets(of: container)
            let outcome = StandardScriptOperations.set(
                router: NSApp.scriptingHost?.scriptingRouter,
                key: container.key,
                receivers: receivers,
                property: property.key,
                value: Self.coerced(value, toTypeOf: property.key, in: container.keyClassDescription))
            box.finish(outcome)
            let pending = StandardScriptOperations.pendingElements(of: receivers)
            guard !pending.isEmpty, case .handled = outcome else { return }
            // A model that writes its store later (a notation's state) answers
            // once the write is done, with the store's refusal if it refused.
            command.suspendExecution()
            Task { @MainActor in
                var failure: ScriptingError?
                for element in pending {
                    if let error = await element.whenStored(), failure == nil { failure = error }
                }
                failure?.report(to: box.command)
                box.command.resumeExecution(withResult: failure == nil ? box.result : nil)
            }
        }
        return box.claimed ? box.result : super.performDefaultImplementation()
    }

    /// The value coerced to the property's declared type, as `NSSetCommand`
    /// would before writing (`1` to a boolean, a number to text); unchanged
    /// when the dictionary names no type or the coercion fails, and then the
    /// property's own type check decides.
    static func coerced(_ value: Any, toTypeOf key: String, in description: NSScriptClassDescription?) -> Any {
        guard !(value is NSNull), let typeName = description?.type(forKey: key),
              let className = typeName.split(separator: "<").first,
              let type = NSClassFromString(String(className)) else { return value }
        return NSScriptCoercionHandler.shared().coerceValue(value, to: type) ?? value
    }
}

/// Carries a command into `MainActor.assumeIsolated` and its answer back out
/// (see `MainActorScriptCommand` for why a box).
private final class StandardCommandBox<Command: NSScriptCommand>: @unchecked Sendable {
    let command: Command
    var claimed = false
    var result: Any?

    init(_ command: Command) { self.command = command }

    @MainActor
    func finish(_ outcome: StandardScriptOutcome) {
        if case .notClaimed = outcome { return }
        claimed = true
        result = StandardScriptOperations.finish(outcome, on: command)
    }
}
