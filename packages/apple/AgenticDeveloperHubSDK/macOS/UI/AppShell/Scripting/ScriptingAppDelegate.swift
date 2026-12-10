import AppKit

/// The base class of every suite app's delegate, and the one place
/// application-level Cocoa Scripting is routed.
///
/// Cocoa Scripting hands any key the delegate claims
/// (`application(_:delegateHandlesKey:)`) to the delegate. This class answers
/// those keys from its `ScriptingRouter`:
///
/// - `value(forUndefinedKey:)`, `setValue(_:forUndefinedKey:)` and
///   `forwardingTarget(for:)` route to the router. A key nobody registers is
///   reported to the running script command as an unknown-key error and never
///   raises, so a script's typo cannot take the app down.
/// - The NSScriptKeyValueCoding entry points
///   (`value(withUniqueID:inPropertyWithKey:)`,
///   `value(withName:inPropertyWithKey:)`, `value(at:inPropertyWithKey:)`,
///   `insertValue(_:inPropertyWithKey:)`, `insertValue(_:at:inPropertyWithKey:)`,
///   `removeValue(at:fromPropertyWithKey:)`) answer from the router's element
///   registry when the key is a registered collection, and defer to `NSObject`
///   otherwise. A registry refusal is reported to the running script command.
///
/// It is a base class rather than a helper because Cocoa Scripting asks the
/// delegate object itself: the overrides must be on it. It does not declare
/// `NSApplicationDelegate`; each app's subclass does. An app registers its
/// features once, after composing them (`scriptingRouter.register(feature)`),
/// and that is all of its scripting code.
@MainActor
open class ScriptingAppDelegate: NSObject, ScriptingHost {

    /// The app's router, and the `ScriptingHost.scriptingRouter` requirement
    /// the Standard Suite commands find it through.
    public let scriptingRouter = ScriptingRouter()

    /// Under `APP_TEST_HOME`, moves settings to the scratch home before any
    /// feature reads one (`TestHomeSettings`), so a scripted or checked copy
    /// never writes the owner's defaults, and in a Debug build starts the
    /// `BeepWitness` there, so a check can fail on a beep.
    public override init() {
        super.init()
        TestHomeSettings.installIfNeeded()
        BeepWitness.installIfNeeded()
    }

    /// Where a registry refusal goes. The running script command by default;
    /// tests replace it to see the error.
    var reportScriptingError: (ScriptingError) -> Void = { error in
        error.report(to: NSScriptCommand.current())
    }

    /// Finds a feature for a toolkit-side script command.
    open func feature<F: AnyObject>(_ type: F.Type) -> F? {
        AppFeatureRegistry.shared.feature(type)
    }

    // MARK: - Key routing

    @objc public func application(_ sender: NSApplication, delegateHandlesKey key: String) -> Bool {
        key == Self.windowsKey || scriptingRouter.handles(key: key)
    }

    // MARK: - The application's windows

    /// The key the Standard Suite's `window` element of `application` names.
    static let windowsKey = "orderedWindows"

    /// The application's `window` elements: `NSApp.orderedWindows` less the
    /// windows not on screen. Cocoa's own list keeps a window a script or the
    /// user closed (closing orders it out; it is not released) and a hidden
    /// panel, so `count windows` answered 3 in an app showing none. A sunk
    /// window (quiet presentation) is visible and stays in. A window's
    /// specifier is by id (`window id 9493`), so it resolves the same here;
    /// its `index` property is still Cocoa's position in the unfiltered list,
    /// where the windows on screen come first. A miniaturized window is
    /// still the app's and stays in, and while the app is hidden (where
    /// AppKit reports every window not visible) nothing is left out, since
    /// AppKit gives no public way to tell a closed window from a hidden one.
    @objc public var orderedWindows: [NSWindow] {
        Self.scriptableWindows(NSApp.orderedWindows, appIsHidden: NSApp.isHidden)
    }

    static func scriptableWindows(_ windows: [NSWindow], appIsHidden: Bool = false) -> [NSWindow] {
        if appIsHidden { return windows }
        return windows.filter { $0.isVisible || $0.isMiniaturized }
    }

    // Cocoa Scripting calls every override below on the main thread; Swift
    // cannot prove it, so each assumes isolation and carries its non-Sendable
    // values across in a `ScriptingValueBox`, the codebase's pattern for
    // `MainActor.assumeIsolated` (see `MainActorScriptCommand`).

    open override nonisolated func value(forUndefinedKey key: String) -> Any? {
        let result = ScriptingValueBox<Any?>(nil)
        MainActor.assumeIsolated {
            guard scriptingRouter.handles(key: key) else {
                reportScriptingError(.unknownProperty(class: "application", key: key))
                return
            }
            result.value = scriptingRouter.value(forScriptingKey: key)
        }
        return result.value
    }

    open override nonisolated func setValue(_ value: Any?, forUndefinedKey key: String) {
        let input = ScriptingValueBox<Any?>(value)
        MainActor.assumeIsolated {
            if scriptingRouter.setValue(input.value, forScriptingKey: key) { return }
            if let collection = scriptingRouter.collection(forKey: key) {
                reportScriptingError(.readOnlyProperty(class: "application", key: collection.key))
            } else {
                reportScriptingError(.unknownProperty(class: "application", key: key))
            }
        }
    }

    open override nonisolated func forwardingTarget(for selector: Selector!) -> Any? {
        let target = ScriptingValueBox<Any?>(nil)
        let wanted = ScriptingValueBox<Selector?>(selector)
        MainActor.assumeIsolated {
            guard let selector = wanted.value, scriptingRouter.responds(to: selector) else { return }
            target.value = scriptingRouter
        }
        return target.value ?? super.forwardingTarget(for: selector)
    }

    // MARK: - NSScriptKeyValueCoding

    open override nonisolated func value(withUniqueID uniqueID: Any, inPropertyWithKey key: String) -> Any? {
        let input = ScriptingValueBox<Any>(uniqueID)
        let result = ScriptingValueBox<RoutedValue>(.notRouted)
        MainActor.assumeIsolated {
            guard scriptingRouter.collection(forKey: key) != nil else { return }
            result.value = .routed(scriptingRouter.element(forKey: key, uniqueID: input.value))
        }
        guard case .routed(let element) = result.value else {
            return super.value(withUniqueID: uniqueID, inPropertyWithKey: key)
        }
        return element
    }

    open override nonisolated func value(withName name: String, inPropertyWithKey key: String) -> Any? {
        let result = ScriptingValueBox<RoutedValue>(.notRouted)
        MainActor.assumeIsolated {
            guard scriptingRouter.collection(forKey: key) != nil else { return }
            result.value = .routed(scriptingRouter.element(forKey: key, named: name))
        }
        guard case .routed(let element) = result.value else {
            return super.value(withName: name, inPropertyWithKey: key)
        }
        return element
    }

    open override nonisolated func value(at index: Int, inPropertyWithKey key: String) -> Any? {
        let result = ScriptingValueBox<RoutedValue>(.notRouted)
        MainActor.assumeIsolated {
            guard let collection = scriptingRouter.collection(forKey: key) else { return }
            let elements = collection.elements()
            result.value = .routed(elements.indices.contains(index) ? elements[index] : nil)
        }
        guard case .routed(let element) = result.value else {
            return super.value(at: index, inPropertyWithKey: key)
        }
        return element
    }

    open override nonisolated func insertValue(_ value: Any, inPropertyWithKey key: String) {
        let input = ScriptingValueBox<Any>(value)
        let routed = ScriptingValueBox<Bool>(false)
        MainActor.assumeIsolated {
            routed.value = insertIntoRegistry(input.value, key: key)
        }
        if !routed.value {
            super.insertValue(value, inPropertyWithKey: key)
        }
    }

    open override nonisolated func insertValue(_ value: Any, at index: Int, inPropertyWithKey key: String) {
        let input = ScriptingValueBox<Any>(value)
        let routed = ScriptingValueBox<Bool>(false)
        MainActor.assumeIsolated {
            routed.value = insertIntoRegistry(input.value, key: key)
        }
        if !routed.value {
            super.insertValue(value, at: index, inPropertyWithKey: key)
        }
    }

    open override nonisolated func removeValue(at index: Int, fromPropertyWithKey key: String) {
        let routed = ScriptingValueBox<Bool>(false)
        MainActor.assumeIsolated {
            guard let collection = scriptingRouter.collection(forKey: key) else { return }
            routed.value = true
            let elements = collection.elements()
            guard elements.indices.contains(index) else {
                reportScriptingError(.noSuchElement(class: collection.className, id: "index \(index + 1)"))
                return
            }
            do {
                try scriptingRouter.delete(elements[index], fromKey: key)
            } catch let error as ScriptingError {
                reportScriptingError(error)
            } catch {
                reportScriptingError(.unsupported(class: collection.className, operation: "delete: \(error)"))
            }
        }
        if !routed.value {
            super.removeValue(at: index, fromPropertyWithKey: key)
        }
    }

    /// Cocoa's own `make` path creates the object itself and then inserts it.
    /// A registered collection makes its elements through
    /// `ScriptingRouter.make` (`ScriptMakeCommand`), so an insert of an
    /// object it did not make is refused; one already in the collection is
    /// left where it is. `false` when no collection claims the key.
    private func insertIntoRegistry(_ value: Any, key: String) -> Bool {
        guard let collection = scriptingRouter.collection(forKey: key) else { return false }
        if collection.contains(value as AnyObject) { return true }
        reportScriptingError(.unsupported(class: collection.className, operation: "insert (use make)"))
        return true
    }
}

/// Whether a registry answered, distinguishing "the registry says no such
/// element" (`.routed(nil)`) from "not a registered collection" (fall through
/// to `NSObject`).
private enum RoutedValue {
    case notRouted
    case routed(Any?)
}

/// Carries a non-Sendable value into and out of `MainActor.assumeIsolated`.
final class ScriptingValueBox<T>: @unchecked Sendable {
    var value: T
    init(_ value: T) { self.value = value }
}
