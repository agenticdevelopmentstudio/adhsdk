import Foundation

/// Connects to a daemon by its Mach service name, as launchd vends it for a
/// registered login item.
public struct ApplicationSuiteMachServiceConnector: ApplicationSuiteDaemonConnecting {

    public init() {}

    public func makeConnection(machServiceName: String) -> NSXPCConnection {
        NSXPCConnection(machServiceName: machServiceName, options: [])
    }
}
