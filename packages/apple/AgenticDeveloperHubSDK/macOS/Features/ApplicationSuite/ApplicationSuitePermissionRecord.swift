import AgenticDeveloperHubSDKPermissions
import Foundation

/// Which permissions are one grant for every app of a suite and which each
/// app holds on its own: what was measured with the sample suite, and what
/// a suite's Permissions panel follows (the Shared card holds exactly the
/// permissions marked shared, the app's card the rest).
///
/// The record the document `docs/architecture/application-suite-permission-sharing.md`
/// reflects, row for row: the document says how each was measured. A
/// permission the record does not list is per-app (``scope(of:)``).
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

    /// When and where the readings behind the record were taken.
    public static let measuredOn = "2026-12-14"
    public static let measuredOnMacOS = "macOS 27.2.1 (26B131)"

    /// Every permission the suite's Permissions panel shows, in its order.
    public static let entries: [Entry] = [
        Entry(
            permission: .accessibility, name: "Accessibility", scope: .perApp,
            evidence: "AXIsProcessTrustedWithOptions with the prompt off, read by SampleSuite, SampleHelper and "
                + "SampleHelperTwo each in its own process (open -g -n): trusted=false in all three. TCC "
                + "files the grant under the client's code identity; the grant to SampleSuite alone, which "
                + "only a person can make in System Settings, is the owner's step in the document."),
        Entry(
            permission: .notifications, name: "Notifications", scope: .perApp,
            evidence: "UNUserNotificationCenter.notificationSettings(), read by each sample app in its own "
                + "process: notDetermined in all three. Notification Center authorizes each bundle id on its "
                + "own; a grant is a person's answer to the app's prompt."),
        Entry(
            permission: .automation(targetBundleID: "com.googlecode.iterm2"), name: "Automation (iTerm2)",
            scope: .perApp,
            evidence: "AEDeterminePermissionToAutomateTarget with askUserIfNeeded false, read by each sample "
                + "app in its own process: -1744 (consent not yet asked) in all three. Apple Events consent "
                + "is filed per client and target; a grant is a person's answer to the consent prompt.")
    ]

    /// The permissions the record marks shared.
    public static var shared: Set<AgenticDeveloperHubSDKPermissions.Permission> {
        Set(entries.filter { $0.scope == .shared }.map(\.permission))
    }

    /// The permissions the suite's Permissions panel shows: every row's.
    public static var permissions: [AgenticDeveloperHubSDKPermissions.Permission] {
        entries.map(\.permission)
    }

    /// The scope the record gives `permission`; a permission it does not
    /// list is per-app.
    public static func scope(
        of permission: AgenticDeveloperHubSDKPermissions.Permission
    ) -> ApplicationSuiteSettingScope {
        entries.first { $0.permission == permission }?.scope ?? .perApp
    }

    /// The permissions of `shown` the record does not list: each is shown
    /// per-app, and a test notices it.
    public static func unlisted(
        in shown: [AgenticDeveloperHubSDKPermissions.Permission]
    ) -> [AgenticDeveloperHubSDKPermissions.Permission] {
        shown.filter { permission in !entries.contains { $0.permission == permission } }
    }
}
