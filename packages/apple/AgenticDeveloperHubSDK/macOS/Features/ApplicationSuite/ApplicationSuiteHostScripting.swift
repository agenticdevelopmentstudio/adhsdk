import AppKit

/// The host's AppleScript dictionary's own terms: the update terms of the
/// suite, `installs updates automatically` (`WUpA`), `can check for updates`
/// (`WUpC`) and `check for updates` (`WptUpChk`), answered by the host's
/// `AppUpdatesFeature`, which carries the updates for the whole suite.
///
/// The host keeps them for the scripts written against the old ADKitchen,
/// whose bundle id and name the host has now: such a script reaches the host,
/// and its update terms still answer there. Every other term of the old
/// dictionary is ADCode's.
///
/// With no feature (a build with no update feed, or under a test home) the
/// keys still answer: `can check for updates` and `installs updates
/// automatically` read false, setting the second is refused, and `check for
/// updates` returns an error (`CheckForUpdatesCommand`'s `requireFeature`),
/// never a quiet success and never a wait.
@MainActor
public final class ApplicationSuiteHostScripting {

    /// The application keys the host's dictionary names.
    public static let keys: Set<String> = [
        AppUpdatesFeature.ScriptingKey.installsAutomatically, AppUpdatesFeature.ScriptingKey.canCheck
    ]

    /// The updates the terms read, or nil for none.
    public var updates: AppUpdatesFeature?

    /// Where a refusal goes: the running script command; tests replace it.
    var reportScriptingError: (ScriptingError) -> Void = { error in
        error.report(to: NSScriptCommand.current())
    }

    public init(updates: AppUpdatesFeature? = nil) {
        self.updates = updates
    }

    public func handles(key: String) -> Bool { Self.keys.contains(key) }

    /// The value of one of ``keys``: the feature's, or false with none.
    public func value(forKey key: String) -> Any? {
        guard handles(key: key) else { return nil }
        return updates?.value(forScriptingKey: key) ?? false
    }

    /// Sets `installs updates automatically` through the feature; with none,
    /// or for the read-only key, reports the refusal to the running command.
    public func setValue(_ value: Any?, forKey key: String) {
        guard key == AppUpdatesFeature.ScriptingKey.installsAutomatically else {
            reportScriptingError(.readOnlyProperty(class: "application", key: key))
            return
        }
        guard let updates else {
            reportScriptingError(.unsupported(
                class: "application", operation: "installing updates automatically in a build with no update feed"))
            return
        }
        updates.setValue(value, forScriptingKey: key)
    }

    /// The feature of `type`, for a script command's `requireFeature`.
    public func feature<F: AnyObject>(_ type: F.Type) -> F? {
        updates as? F
    }
}
