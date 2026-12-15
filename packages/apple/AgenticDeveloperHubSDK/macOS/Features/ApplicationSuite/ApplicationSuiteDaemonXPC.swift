import Foundation

/// What every suite daemon answers over XPC, on the Mach service named by
/// its bundle id (`ApplicationSuiteDefinition.daemonMachServiceName`).
@objc public protocol ApplicationSuiteDaemonXPC {
    /// The daemon's process id, version and current run mode.
    func daemonStatus(withReply reply: @escaping @Sendable (Int32, String, String) -> Void)
    /// An app of the suite attaches: the daemon counts it until its
    /// connection goes, and takes its run mode. Replies with the daemon's pid.
    func attach(appName: String, runMode: String, withReply reply: @escaping @Sendable (Int32) -> Void)
    /// The run mode changed in an app.
    func setRunMode(_ runMode: String, withReply reply: @escaping @Sendable () -> Void)
    /// Answers `text` back, with the daemon's pid: the plain call a suite's
    /// apps and tests make to see the daemon answer.
    func echo(_ text: String, withReply reply: @escaping @Sendable (String, Int32) -> Void)
    /// Replies, then exits; launchd starts it again at the next call
    /// (Restart).
    func terminate(withReply reply: @escaping @Sendable () -> Void)
}
