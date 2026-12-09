import AppKit
import Foundation

/// Base class for `NSScriptCommand` subclasses that need to run on the main
/// actor — which is nearly all of them, since they typically touch AppKit
/// state (windows, view controllers, etc.).
///
/// AppleScript dispatches commands on an arbitrary thread, so subclasses
/// would otherwise need to paper over the Sendable gap manually with
/// `@unchecked Sendable` + `MainActor.assumeIsolated { ... }` on every
/// command. This base absorbs that boilerplate: subclasses override the
/// `@MainActor` `performMain()` method and return the same type they'd
/// return from `performDefaultImplementation()`.
///
/// Example:
/// ```swift
/// @objc(StenographerOpenSettingsCommand)
/// public final class StenographerOpenSettingsCommand: MainActorScriptCommand {
///     public override func performMain() -> Any? {
///         SettingsWindowController.present(...)
///         return SettingsWindowController.current != nil
///     }
/// }
/// ```
///
/// The assumption-of-isolation is safe because Cocoa Scripting always
/// invokes command handlers via `NSScriptCommand.performDefaultImplementation`
/// on the main thread when the script suite is registered in a `.app`'s
/// `Info.plist`. The `@unchecked Sendable` is required because
/// `NSScriptCommand` itself carries mutable state and isn't marked Sendable.
open class MainActorScriptCommand: NSScriptCommand, @unchecked Sendable {

    /// Override this to implement the command. Runs on the main actor.
    /// Default implementation returns `nil`.
    @MainActor
    open func performMain() -> Any? { nil }

    public override func performDefaultImplementation() -> Any? {
        performScriptCommandOnMainActor(self) { $0.performMain() }
    }
}

/// Runs `body` on the main actor for a command Cocoa Scripting invoked, and
/// returns its result: the bridge `MainActorScriptCommand` and
/// AgenticDeveloperHubSDKMacOS's `MainActorScriptCommandBase` share.
///
/// Cocoa Scripting invokes this on the main thread, so hopping onto the main
/// actor here is a no-op at runtime. The Box pattern is the codebase's
/// standard escape hatch for `MainActor.assumeIsolated` bridging — its
/// `sending` closure rejects captures of the command (non-Sendable, or a
/// non-final `@unchecked Sendable`) under Swift 6 region analysis, but
/// capturing a `final class @unchecked Sendable` Box that holds it is fine.
/// The Box also carries the result back, since `Any?` doesn't satisfy
/// `assumeIsolated`'s `T: Sendable` requirement.
///
/// A function, not a shared superclass, and generic over `AnyObject`, not
/// `NSScriptCommand`: a base that declared no `Sendable` in this module, or
/// even a generic constrained to `NSScriptCommand`, makes the whole-module
/// (Release) build resolve AppKit's unavailable `Sendable` conformance, and
/// every `@unchecked Sendable` restatement after it then fails (see
/// `MainActorScriptCommandBase`).
public func performScriptCommandOnMainActor<Command: AnyObject>(
    _ command: Command,
    _ body: @escaping @MainActor (Command) -> Any?
) -> Any? {
    let box = MainActorScriptCommandBox(command, body)
    MainActor.assumeIsolated {
        box.result = box.body(box.command)
    }
    return box.result
}

private final class MainActorScriptCommandBox<Command: AnyObject>: @unchecked Sendable {
    let command: Command
    let body: @MainActor (Command) -> Any?
    var result: Any?

    init(_ command: Command, _ body: @escaping @MainActor (Command) -> Any?) {
        self.command = command
        self.body = body
    }
}

/// The specifier for an element hanging directly off `application`, built off
/// the main actor.
///
/// AppKit asks for `objectSpecifier` from non-isolated dispatch while
/// everything it needs is main-thread state, and `NSScriptObjectSpecifier` is
/// not `Sendable` — so the answer comes back in a Box. Every scriptable wrapper
/// in this framework needs exactly that, which is why it is written once here
/// rather than a fifth time in the next wrapper.
///
/// - Parameters:
///   - key: the `application` element key the `.sdef` declares — `"panes"`,
///     `"projectTabs"`, `"projectWindows"`, `"terminalSessions"`.
///   - uniqueID: read on the main actor, because every wrapper's id is.
public func applicationElementSpecifier(
    key: String,
    uniqueID: @escaping @MainActor () -> String
) -> NSScriptObjectSpecifier? {
    // The Box carries the closure across as well as the result: this file's
    // own `performDefaultImplementation` explains why `assumeIsolated`'s
    // `sending` closure wants everything it touches inside one.
    final class Box: @unchecked Sendable {
        let key: String
        let uniqueID: @MainActor () -> String
        var value: NSScriptObjectSpecifier?
        init(key: String, uniqueID: @escaping @MainActor () -> String) {
            self.key = key
            self.uniqueID = uniqueID
        }
    }
    let box = Box(key: key, uniqueID: uniqueID)
    MainActor.assumeIsolated {
        // Not `NSApp.classDescription`: `-[NSObject classDescription]` is
        // imported as non-optional, but it returns nil in a process with no
        // scripting definition (an xctest host, say), and Swift traps on that
        // nil before any `as?` can reject it. The class-side lookup is the
        // same registry query with a nullable return.
        guard let app = NSApp,
              let appDescription = NSScriptClassDescription(for: type(of: app)) else { return }
        box.value = NSUniqueIDSpecifier(
            containerClassDescription: appDescription,
            containerSpecifier: nil,
            key: box.key,
            uniqueID: box.uniqueID())
    }
    return box.value
}

/// The specifier for an element held by another scriptable object (a chat
/// window's messages, an AI provider's fields), built off the main actor as
/// `applicationElementSpecifier` is.
///
/// - Parameters:
///   - key: the container's element key the `.sdef` declares, e.g.
///     `"chatMessages"`.
///   - container: the object holding the element, whose own `objectSpecifier`
///     and class description place it; nil (it has gone) answers nil.
///   - uniqueID: the element's id among the container's, read on the main
///     actor.
public func containedElementSpecifier(
    key: String,
    container: @escaping @MainActor () -> NSObject?,
    uniqueID: @escaping @MainActor () -> String
) -> NSScriptObjectSpecifier? {
    final class Box: @unchecked Sendable {
        let key: String
        let container: @MainActor () -> NSObject?
        let uniqueID: @MainActor () -> String
        var value: NSScriptObjectSpecifier?
        init(key: String, container: @escaping @MainActor () -> NSObject?,
             uniqueID: @escaping @MainActor () -> String) {
            self.key = key
            self.container = container
            self.uniqueID = uniqueID
        }
    }
    let box = Box(key: key, container: container, uniqueID: uniqueID)
    MainActor.assumeIsolated {
        guard let container = box.container(),
              let containerSpecifier = container.objectSpecifier,
              let description = NSScriptClassDescription(for: type(of: container)) else { return }
        box.value = NSUniqueIDSpecifier(
            containerClassDescription: description,
            containerSpecifier: containerSpecifier,
            key: box.key,
            uniqueID: box.uniqueID())
    }
    return box.value
}

/// The specifier for a scriptable object the application holds as a
/// property, not an element (`coding partner`), built off the main actor as
/// `applicationElementSpecifier` is.
///
/// - Parameter key: the `application` property key the `.sdef` declares,
///   e.g. `"codingPartner"`.
public func applicationPropertySpecifier(key: String) -> NSScriptObjectSpecifier? {
    final class Box: @unchecked Sendable {
        let key: String
        var value: NSScriptObjectSpecifier?
        init(key: String) { self.key = key }
    }
    let box = Box(key: key)
    MainActor.assumeIsolated {
        // The class-side lookup, for the reason `applicationElementSpecifier` gives.
        guard let app = NSApp,
              let appDescription = NSScriptClassDescription(for: type(of: app)) else { return }
        box.value = NSPropertySpecifier(
            containerClassDescription: appDescription, containerSpecifier: nil, key: box.key)
    }
    return box.value
}
