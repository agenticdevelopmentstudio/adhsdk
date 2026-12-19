import AgenticDeveloperHubSDKPermissions
import Foundation

/// Which permissions are one grant for every app of a suite and which each
/// app holds on its own: what was measured with the sample suite, and what
/// a suite's Permissions panel follows (the Shared card holds exactly the
/// permissions marked shared, the app's card the rest).
///
/// The record the document `docs/architecture/application-suite-permission-sharing.md`
/// reflects, row for row: the document says how each was measured. A row
/// stands for its permission's kind: the Automation row was measured with
/// iTerm2 as the target, and it holds for Automation of every target,
/// because macOS files an Apple Events grant by the asking app, not the
/// target. A permission of a kind the record does not list is per-app
/// (``scope(of:)``).
public enum ApplicationSuitePermissionRecord {

    /// One permission's row.
    public struct Entry: Sendable, Equatable {
        /// The permission, as the Permissions panel shows it.
        public let permission: AgenticDeveloperHubSDKPermissions.Permission
        /// Its name in the panel and the document.
        public let name: String
        /// Whether a grant made to one app is in force in another.
        public let scope: ApplicationSuiteSettingScope
        /// How the row was decided: what was measured, or why it could not be.
        public let evidence: String
    }

    /// The document that reflects the record, relative to the adhsdk root.
    public static let documentPath = "docs/architecture/application-suite-permission-sharing.md"

    /// When and where the readings behind the record were taken: the grants
    /// and the readings after them (the no-grant baseline was 2026-12-14).
    public static let measuredOn = "2026-12-18"
    public static let measuredOnMacOS = "macOS 27.2.1 (26B131)"

    /// Every permission the suite's Permissions panel shows, in its order.
    public static let entries: [Entry] = [
        Entry(
            permission: .accessibility, name: "Accessibility", scope: .perApp,
            evidence: "Granted to SampleSuite alone by the owner, then AXIsProcessTrustedWithOptions with the "
                + "prompt off, read by SampleSuite, SampleHelper and SampleHelperTwo each in its own process "
                + "(open -g -n): trusted=true in the host, trusted=false in both helpers."),
        Entry(
            permission: .notifications, name: "Notifications", scope: .perApp,
            evidence: "Allowed for SampleSuite alone by the owner, then UNUserNotificationCenter."
                + "notificationSettings(), read by each sample app in its own process: authorized in the "
                + "host, notDetermined in both helpers."),
        Entry(
            permission: .automation(targetBundleID: "com.googlecode.iterm2"), name: "Automation (iTerm2)",
            scope: .shared,
            evidence: "Allowed for SampleSuite alone by the owner (only SampleSuite is listed in the Automation "
                + "pane), then AEDeterminePermissionToAutomateTarget with askUserIfNeeded false, read by each "
                + "sample app in its own process: 0 (granted) in all three, where all three read -1744 before. "
                + "It holds for Automation of any target, not iTerm2 alone: macOS files an Apple Events grant by "
                + "the asking app, not the target, and the helpers ask as the host whose bundle holds them.")
    ]

    /// The permissions the record's rows mark shared, as measured (Automation
    /// with its measured target). Whether any one permission is shared is
    /// ``isShared(_:)``, which reads every Automation target as its row.
    public static var shared: Set<AgenticDeveloperHubSDKPermissions.Permission> {
        Set(entries.filter { $0.scope == .shared }.map(\.permission))
    }

    /// The permissions the suite's Permissions panel shows: every row's.
    public static var permissions: [AgenticDeveloperHubSDKPermissions.Permission] {
        entries.map(\.permission)
    }

    /// The row that stands for `permission`: the row of the same kind, so
    /// Automation of any target is the Automation row; nil for a kind the
    /// record does not list.
    public static func entry(
        for permission: AgenticDeveloperHubSDKPermissions.Permission
    ) -> Entry? {
        entries.first { sameKind($0.permission, permission) }
    }

    /// The scope the record gives `permission`; a permission of a kind it
    /// does not list is per-app.
    public static func scope(
        of permission: AgenticDeveloperHubSDKPermissions.Permission
    ) -> ApplicationSuiteSettingScope {
        entry(for: permission)?.scope ?? .perApp
    }

    /// Whether `permission` goes in the Shared card: ``scope(of:)`` is shared.
    public static func isShared(_ permission: AgenticDeveloperHubSDKPermissions.Permission) -> Bool {
        scope(of: permission) == .shared
    }

    /// The permissions of `shown` the record does not list: each is shown
    /// per-app, and a test notices it. Automation of any target is listed.
    public static func unlisted(
        in shown: [AgenticDeveloperHubSDKPermissions.Permission]
    ) -> [AgenticDeveloperHubSDKPermissions.Permission] {
        shown.filter { entry(for: $0) == nil }
    }

    /// Whether two permissions are the same kind: equal, or both Automation
    /// whatever their targets.
    private static func sameKind(
        _ lhs: AgenticDeveloperHubSDKPermissions.Permission, _ rhs: AgenticDeveloperHubSDKPermissions.Permission
    ) -> Bool {
        switch (lhs, rhs) {
        case (.automation, .automation): return true
        default: return lhs == rhs
        }
    }
}
