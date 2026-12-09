import Foundation

/// Where this module keeps what it remembers: the keychain grants
/// (`KeychainPermissionLedger`) and whether the permission walkthrough has run.
///
/// The app's own defaults, unless the host hands over another store before the
/// first read: a copy run under `APP_TEST_HOME` hands over one that saves
/// nothing (`TestHomeSettings`), so it never changes the owner's records. Set
/// once at launch, before any feature reads it.
public enum PermissionRecords {
    /// `UserDefaults` is thread-safe; it is set once, at launch.
    public nonisolated(unsafe) static var defaults: UserDefaults = .standard
}
