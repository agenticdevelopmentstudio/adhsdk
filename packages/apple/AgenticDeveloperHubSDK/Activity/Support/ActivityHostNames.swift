/// The names the host app gives the activity code, for the places where it
/// writes one: the tracking settings' notes, the permission advice and the
/// daemon's log lines.
///
/// This module is shared and runs in two of a host's processes, its app and
/// its daemon, so it cannot know what either is called. No name has a default:
/// a host that leaves one out does not compile, where a default would show one
/// host's name in another's settings.
public struct ActivityHostNames {
    /// The app as System Settings lists it. macOS authorizes a daemon shipped
    /// inside the app bundle under this name too.
    public let appName: String

    /// The daemon as its log lines and the settings notes call it.
    public let daemonName: String

    /// The os_log subsystem the host's daemon logs under. Given rather than
    /// built from `daemonName`, so the activity code's entries sit with the
    /// rest of the daemon's.
    public let logSubsystem: String

    public init(appName: String, daemonName: String, logSubsystem: String) {
        self.appName = appName
        self.daemonName = daemonName
        self.logSubsystem = logSubsystem
    }
}

extension ActivityHostNames: Equatable {}

extension ActivityHostNames: Sendable {}
