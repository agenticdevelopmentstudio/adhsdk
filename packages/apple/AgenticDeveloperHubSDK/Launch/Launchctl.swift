import Foundation
import AgenticDeveloperHubSDKCore

/// The `launchctl` plumbing launch jobs share: per-user targets and reading a
/// job's pid from `launchctl print`. One copy, so a parsing rule is fixed once.
public enum Launchctl {
    public static let path = "/bin/launchctl"

    /// The per-user GUI domain, `gui/<uid>`.
    public static func guiDomain(uid: uid_t = getuid()) -> String { "gui/\(uid)" }

    /// A job in the per-user GUI domain, `gui/<uid>/<label>`.
    public static func guiTarget(_ label: String, uid: uid_t = getuid()) -> String {
        "\(guiDomain(uid: uid))/\(label)"
    }

    /// The job's own pid from `launchctl print` stdout, or nil.
    ///
    /// Top-level only: the job's properties are indented by one tab, and nested
    /// blocks (`arguments = { … }`, endpoints) by more, and a nested `pid = 9`
    /// is not the job's. The value must be the whole rest of the line, so a
    /// line with trailing text never yields a number that was not the pid.
    /// `scripts/install_health.py`'s `parse_launchctl` holds the same rule.
    public static func topLevelPID(inPrint stdout: String) -> Int32? {
        guard let match = stdout.firstMatch(of: /(?m)^\tpid = (\d+)$/) else { return nil }
        return Int32(match.1)
    }

    /// The running pid of `target`, read from stdout only, or nil when the job
    /// is not loaded, not running, or `print` fails.
    public static func pid(of target: String, commands: any CommandRunning) async -> Int32? {
        let printed = await commands.capture([path, "print", target], environment: nil)
        guard printed.status == 0 else { return nil }
        return topLevelPID(inPrint: printed.stdout)
    }

    // MARK: - Disabled labels

    /// Whether `label` is marked disabled in `launchctl print-disabled`'s
    /// output: a line `"<label>" => disabled` (`=> true` on older systems).
    /// The label must match whole, so `com.x.daemon` never reads
    /// `com.x.daemon.dev`'s line.
    public static func isDisabled(_ label: String, inPrintDisabled stdout: String) -> Bool {
        let quoted = "\"\(label)\""
        for line in stdout.split(whereSeparator: \.isNewline) {
            let parts = line.trimmingCharacters(in: .whitespaces).components(separatedBy: " => ")
            guard parts.count == 2, parts[0] == quoted else { continue }
            let value = parts[1].trimmingCharacters(in: .whitespaces)
            return value == "disabled" || value == "true"
        }
        return false
    }

    /// What ``enableIfDisabled(_:domain:commands:)`` did.
    public enum EnableOutcome: Equatable, Sendable {
        /// The label was not disabled, or `print-disabled` failed (best effort:
        /// the label is left as it was).
        case notDisabled
        /// The label was disabled and `launchctl enable` cleared it.
        case enabled
        /// The label is disabled and `launchctl enable` failed with this
        /// status and output; a bootstrap will be refused.
        case failed(Int32, String)
    }

    /// Clears a disabled override on `label` in `domain`, so the bootstrap that
    /// follows can load it. launchd refuses to bootstrap a disabled job
    /// ("Service is disabled"), and neither a bootout nor a fresh plist clears
    /// the override; only `launchctl enable` does.
    ///
    /// The app's own Stop never disables (it boots out and writes a marker), so
    /// callers run this only after their stop-marker check. Any other disable
    /// (`launchctl disable`, and possibly the Login Items toggle) is overridden:
    /// the app's job is to keep its daemon running, and callers report it.
    /// `domain` is the one the caller bootstraps into, so the two never drift.
    public static func enableIfDisabled(_ label: String, domain: String = guiDomain(),
                                        commands: any CommandRunning) async -> EnableOutcome {
        let printed = await commands.capture([path, "print-disabled", domain], environment: nil)
        guard printed.status == 0, isDisabled(label, inPrintDisabled: printed.stdout) else { return .notDisabled }
        let enabled = await commands.run([path, "enable", "\(domain)/\(label)"])
        return enabled.status == 0 ? .enabled : .failed(enabled.status, enabled.output)
    }
}

/// Where an app bundle is running from.
public enum BundleLocation {
    /// A copy run from App Translocation (a quarantined download opened in
    /// place) lives under a random path that is gone after a reboot.
    public static func isTranslocated(_ bundleURL: URL) -> Bool {
        bundleURL.path.contains("/AppTranslocation/")
    }

    /// True only for a bundle inside `/Applications` or `~/Applications`
    /// (subfolders count) and never for a translocated copy. Symlinks are
    /// resolved and the path standardized first, so neither `..` nor a link
    /// can make another location look installed.
    ///
    /// Only the installed copy may set up the user's machine: a Debug build or a
    /// Downloads copy would point that setup at a bundle that may vanish.
    public static func isInstalledCopy(bundleURL: URL, homeDirectory: URL) -> Bool {
        guard !isTranslocated(bundleURL) else { return false }
        let path = bundleURL.standardizedFileURL.resolvingSymlinksInPath().path
        let roots = [URL(fileURLWithPath: "/Applications"),
                     homeDirectory.appendingPathComponent("Applications")]
            .map { $0.standardizedFileURL.resolvingSymlinksInPath().path }
        return roots.contains { path.hasPrefix($0 + "/") }
    }
}
