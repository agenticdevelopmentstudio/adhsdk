import Foundation

/// The host's word to the suite's daemon that an update is being installed:
/// written to the suite's shared preferences when the host starts preparing
/// an install (it has quit the helpers and refuses to launch them), removed
/// when the install ends without replacing the bundle.
///
/// The daemon reads it when it is about to launch an app for an app tool
/// (``ApplicationSuiteDaemonBundleWatcher/launchRefusal()``), and refuses
/// while it holds, so the daemon does not start, from the bundle being
/// replaced, a helper the host has just quit. It names the daemon version
/// being replaced, so it never holds for the daemon the update brings,
/// and it lapses after ``lifetime``, so a host that died mid-install leaves
/// no lasting refusal.
///
/// It is state, not a setting: it is not in the suite's shared key set and
/// no settings panel shows it.
public struct ApplicationSuiteUpdateInstallMark: Sendable, Equatable {

    /// The key in the suite's shared preferences.
    public static let key = "application_suite.update_installing"

    /// How long a mark holds after it was written (15 minutes).
    public static let lifetime: TimeInterval = 15 * 60

    /// The daemon version being replaced (the bundled daemon's, as the host
    /// read it when the install began).
    public let replacing: ApplicationSuiteDaemonBundleWatcher.Version

    /// When the install began.
    public let since: Date

    public init(replacing: ApplicationSuiteDaemonBundleWatcher.Version, since: Date) {
        self.replacing = replacing
        self.since = since
    }

    /// Whether the mark holds for a daemon running `running` at `time`: it
    /// names that version and is less than ``lifetime`` old.
    public func holds(forRunning running: ApplicationSuiteDaemonBundleWatcher.Version, at time: Date) -> Bool {
        replacing == running && time.timeIntervalSince(since) < Self.lifetime
    }

    /// Writes the mark to `defaults`.
    public func write(to defaults: UserDefaults) {
        var entry: [String: Any] = ["since": since.timeIntervalSince1970]
        entry["shortVersion"] = replacing.shortVersion
        entry["build"] = replacing.build
        defaults.set(entry, forKey: Self.key)
    }

    /// The mark in `defaults`, or nil when there is none or it cannot be read.
    public static func read(from defaults: UserDefaults) -> ApplicationSuiteUpdateInstallMark? {
        guard let entry = defaults.dictionary(forKey: key),
              let since = entry["since"] as? TimeInterval
        else { return nil }
        let short = entry["shortVersion"] as? String, build = entry["build"] as? String
        guard short != nil || build != nil else { return nil }
        return ApplicationSuiteUpdateInstallMark(
            replacing: .init(shortVersion: short, build: build), since: Date(timeIntervalSince1970: since))
    }

    /// Removes the mark from `defaults`.
    public static func clear(in defaults: UserDefaults) {
        defaults.removeObject(forKey: key)
    }
}
