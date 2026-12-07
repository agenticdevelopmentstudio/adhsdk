import AppKit

/// Surface that toolkit-side `NSScriptCommand` subclasses use to find the
/// host's feature coordinators without depending on the host app's
/// `AppDelegate` type.
///
/// The host implements this once (typically by forwarding to its
/// `ScriptingRouter`); each toolkit command resolves the feature it needs
/// via `feature(_:)`, e.g.
///
/// ```swift
/// let host = NSApp.delegate as? ScriptingHost
/// let watcher = host?.feature(SessionWatcherCoordinator.self)
/// ```
@MainActor
public protocol ScriptingHost: AnyObject {
    /// Returns the registered feature of the requested type, or `nil` if no
    /// feature of that type was registered.
    func feature<F: AnyObject>(_ type: F.Type) -> F?

    /// The host's scripting router, which the Standard Suite commands
    /// (`ScriptMakeCommand`, …) resolve their element collections through.
    /// `ScriptingAppDelegate` answers its own.
    ///
    /// Required, with no default: a protocol-extension default of `nil` once
    /// shadowed `ScriptingAppDelegate`'s implicitly unwrapped property (an
    /// `R!` does not witness an `R?` requirement when a default exists), so
    /// every `make`, `duplicate` and `move` fell through to Cocoa's own
    /// command, and `make new notation` crashed in `init()`.
    var scriptingRouter: ScriptingRouter { get }
}

extension NSApplication {
    /// Convenience: resolves the running app's delegate as a `ScriptingHost`.
    /// `nil` if the host hasn't adopted the protocol.
    @MainActor
    public var scriptingHost: ScriptingHost? {
        delegate as? ScriptingHost
    }
}
