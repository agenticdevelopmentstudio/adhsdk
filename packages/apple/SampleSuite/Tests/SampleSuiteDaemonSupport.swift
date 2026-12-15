import Foundation
import XCTest

/// What the daemon's real-process tests read from the machine: launchd's
/// job for a label, a bundle's signed entitlements, a process's
/// LaunchServices type. Read only; nothing here changes the machine.
enum SampleSuiteDaemonSupport {

    /// `launchctl print gui/<uid>/<label>`, stdout and stderr.
    static func launchctlPrint(_ label: String) -> String {
        run("/bin/launchctl", ["print", "gui/\(getuid())/\(label)"])
    }

    /// The job's pid, or nil when it is not loaded or not running.
    static func jobPID(_ label: String) -> Int32? {
        for line in launchctlPrint(label).components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("pid = "), let pid = Int32(trimmed.dropFirst("pid = ".count)) { return pid }
        }
        return nil
    }

    /// Whether launchd has a service for `label` (not merely an entry in its
    /// table of disabled services).
    static func jobLoaded(_ label: String) -> Bool {
        !launchctlPrint(label).contains("Could not find service")
    }

    /// The entitlements `bundle` is signed with.
    static func entitlements(_ bundle: URL) -> [String: Any] {
        let xml = run("/usr/bin/codesign", ["-d", "--entitlements", "-", "--xml", bundle.path])
        guard let start = xml.range(of: "<?xml")?.lowerBound,
              let plist = try? PropertyListSerialization.propertyList(
                from: Data(xml[start...].utf8), format: nil) as? [String: Any]
        else { return [:] }
        return plist
    }

    /// The team the bundle is signed by (`codesign -dv`'s TeamIdentifier).
    static func teamIdentifier(_ bundle: URL) -> String? {
        run("/usr/bin/codesign", ["-dv", bundle.path]).components(separatedBy: "\n")
            .first { $0.hasPrefix("TeamIdentifier=") }
            .map { String($0.dropFirst("TeamIdentifier=".count)) }
    }

    /// `lsappinfo info -only ApplicationType <pid>`.
    static func applicationType(_ pid: Int32) -> String {
        run("/usr/bin/lsappinfo", ["info", "-only", "ApplicationType", "\(pid)"])
    }

    /// The file names in `~/Library/LaunchAgents`.
    static func launchAgents() -> [String] {
        let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents")
        return ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
    }

    static func isAlive(_ pid: Int32) -> Bool { kill(pid, 0) == 0 }

    /// Waits for `condition` up to `timeout` seconds; whether it held.
    static func wait(_ timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            Thread.sleep(forTimeInterval: 0.1)
        }
        return condition()
    }

    @discardableResult
    static func run(_ tool: String, _ arguments: [String]) -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do { try process.run() } catch { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(data: data, encoding: .utf8) ?? ""
    }
}
