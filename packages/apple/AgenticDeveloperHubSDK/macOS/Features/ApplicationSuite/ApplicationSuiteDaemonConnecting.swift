import Foundation

/// Makes the XPC connection to a suite's daemon:
/// `NSXPCConnection(machServiceName:)` in the app
/// (`ApplicationSuiteMachServiceConnector`), a recording stand-in in tests.
public protocol ApplicationSuiteDaemonConnecting: Sendable {
    /// A new, not yet resumed connection to `machServiceName`.
    func makeConnection(machServiceName: String) -> NSXPCConnection
}
