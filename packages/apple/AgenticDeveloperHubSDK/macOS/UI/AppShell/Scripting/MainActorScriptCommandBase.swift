import AppKit

/// This framework's base for script commands that run on the main actor:
/// `MainActorScriptCommand`'s bridge on a class that declares no `Sendable`.
///
/// Subclasses override the `@MainActor` `performMain()` and return what
/// they'd return from `performDefaultImplementation()`, as with
/// `MainActorScriptCommand`, and both run it through the same bridge,
/// `performScriptCommandOnMainActor`. A command never leaves the main thread,
/// so nothing needs it to be `Sendable`.
///
/// Why not `MainActorScriptCommand` here: it declares `@unchecked Sendable`,
/// which every subclass must restate, and this module's whole-module
/// (Release) build resolves that inherited conformance by file order. Any
/// subclass type-checked after the first `NSScriptCommand` subclass that
/// declares no `Sendable` fails with "inherits an unavailable 'Sendable'
/// conformance", while one before it fails without the restatement ("must
/// restate inherited '@unchecked Sendable' conformance"). So this base lives
/// in this module, not beside `MainActorScriptCommand` in
/// AgenticDeveloperHubSDKScripting, where it would break
/// `MainActorScriptCommand` and the apps that subclass it the same way.
open class MainActorScriptCommandBase: NSScriptCommand {

    /// Override this to implement the command. Runs on the main actor.
    /// Default implementation returns `nil`.
    @MainActor
    open func performMain() -> Any? { nil }

    public override func performDefaultImplementation() -> Any? {
        performScriptCommandOnMainActor(self) { $0.performMain() }
    }

    /// The host's registered feature of `type`, or nil after setting this
    /// command's error to `message`: a host that doesn't register the
    /// feature answers its commands with an error, never a quiet success
    /// that did nothing.
    @MainActor
    public func requireFeature<F: AnyObject>(_ type: F.Type, unavailable message: String) -> F? {
        guard let feature = NSApp.scriptingHost?.feature(type) else {
            scriptErrorNumber = errOSACantAssign
            scriptErrorString = message
            return nil
        }
        return feature
    }
}
