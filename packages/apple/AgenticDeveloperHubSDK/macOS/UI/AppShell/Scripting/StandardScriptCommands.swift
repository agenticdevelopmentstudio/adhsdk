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
        router: ScriptingRouter?, className: String, properties: [String: Any]
    ) -> StandardScriptOutcome {
        guard let router, router.collection(forClassName: className) != nil else { return .notClaimed }
        return run {
            let element = try router.make(className: className, properties: properties)
            return specifierOrElement(element)
        }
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

    /// `move <receivers> to <index>`. `index` is the insertion point in the
    /// collection as it is before the move (`NSPositionalSpecifier`'s
    /// `insertionIndex`: `after item 3` is 3), and `nil` when the destination
    /// did not resolve to a position. `toKey`, the destination's insertion
    /// key, must be the collection's own when given. The collection's `move`
    /// is handed each element's final index, so a later destination is not
    /// off by the element's own removal, and a list keeps its order.
    public static func move(
        router: ScriptingRouter?, key: String?, receivers: Any?, toIndex index: Int?, toKey: String? = nil
    ) -> StandardScriptOutcome {
        guard let router, let key, let collection = router.collection(forKey: key) else { return .notClaimed }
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
                !moving.contains { $0 === item }
            }
            for element in moving {
                let rest = try router.elements(forKey: key).filter { $0 !== element }
                let position = anchor.flatMap { anchor in rest.firstIndex { $0 === anchor } } ?? rest.count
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
public final class ScriptMakeCommand: NSCreateCommand, @unchecked Sendable {
    public override func performDefaultImplementation() -> Any? {
        let box = StandardCommandBox(self)
        MainActor.assumeIsolated {
            let command = box.command
            guard let className = command.createClassDescription.className else { return }
            let outcome = StandardScriptOperations.make(
                router: NSApp.scriptingHost?.scriptingRouter,
                className: className,
                properties: command.resolvedKeyDictionary)
            box.finish(outcome)
        }
        return box.claimed ? box.result : super.performDefaultImplementation()
    }
}

/// `delete` (`core/delo`).
@objc(ScriptDeleteCommand)
public final class ScriptDeleteCommand: NSDeleteCommand, @unchecked Sendable {
    public override func performDefaultImplementation() -> Any? {
        let box = StandardCommandBox(self)
        MainActor.assumeIsolated {
            let command = box.command
            let outcome = StandardScriptOperations.delete(
                router: NSApp.scriptingHost?.scriptingRouter,
                key: command.keySpecifier.key,
                receivers: StandardScriptOperations.targets(of: command.keySpecifier))
            box.finish(outcome)
        }
        return box.claimed ? box.result : super.performDefaultImplementation()
    }
}

/// `duplicate` (`core/clon`).
@objc(ScriptDuplicateCommand)
public final class ScriptDuplicateCommand: NSCloneCommand, @unchecked Sendable {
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
public final class ScriptMoveCommand: NSMoveCommand, @unchecked Sendable {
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
                toKey: destination?.key)
            box.finish(outcome)
        }
        return box.claimed ? box.result : super.performDefaultImplementation()
    }

    /// The `to` location as an insertion index and the key it inserts into,
    /// when it resolves. A destination in another container is refused.
    private var destination: (index: Int, key: String?)? {
        guard let location = arguments?["ToLocation"] as? NSPositionalSpecifier else { return nil }
        location.evaluate()
        let index = location.insertionIndex
        guard index >= 0 else { return nil }
        if let container = location.insertionContainer, (container as AnyObject) !== NSApp { return nil }
        return (index, location.insertionKey)
    }
}

/// `set` (`core/setd`): a property of an element a registered collection
/// serves is written through the router (`StandardScriptOperations.set`), so
/// the collection's read-only and type rules apply; anything else is Cocoa's
/// `NSSetCommand`.
@objc(ScriptSetCommand)
public final class ScriptSetCommand: NSSetCommand, @unchecked Sendable {
    public override func performDefaultImplementation() -> Any? {
        let box = StandardCommandBox(self)
        MainActor.assumeIsolated {
            let command = box.command
            let property = command.keySpecifier
            guard let container = property.containerSpecifier,
                  let value = command.evaluatedArguments?["Value"] else { return }
            let outcome = StandardScriptOperations.set(
                router: NSApp.scriptingHost?.scriptingRouter,
                key: container.key,
                receivers: StandardScriptOperations.targets(of: container),
                property: property.key,
                value: Self.coerced(value, toTypeOf: property.key, in: container.keyClassDescription))
            box.finish(outcome)
        }
        return box.claimed ? box.result : super.performDefaultImplementation()
    }

    /// The value coerced to the property's declared type, as `NSSetCommand`
    /// would before writing (`1` to a boolean, a number to text); unchanged
    /// when the dictionary names no type or the coercion fails, and then the
    /// property's own type check decides.
    static func coerced(_ value: Any, toTypeOf key: String, in description: NSScriptClassDescription?) -> Any {
        guard let typeName = description?.type(forKey: key),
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
