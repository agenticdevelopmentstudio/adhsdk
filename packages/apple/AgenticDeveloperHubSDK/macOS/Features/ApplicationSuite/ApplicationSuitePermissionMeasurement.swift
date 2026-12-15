import AgenticDeveloperHubSDKPermissions
import ApplicationServices
import CoreServices
import Foundation
import UserNotifications

/// What this process reads, without asking, for each permission of the
/// permission-sharing record (`ApplicationSuitePermissionRecord`): the
/// measurement each app of a suite makes of its own grants, so that a grant
/// made to one app can be looked for in another. Nothing here prompts, and
/// nothing is shown: the caller writes the readings where a test reads them.
///
/// | Permission | Read with |
/// |---|---|
/// | Accessibility | `AXIsProcessTrustedWithOptions`, prompt off |
/// | Notifications | `UNUserNotificationCenter.notificationSettings()` |
/// | Automation | `AEDeterminePermissionToAutomateTarget`, `askUserIfNeeded` false |
public enum ApplicationSuitePermissionMeasurement {

    /// One permission's reading in this process.
    public struct Reading: Sendable, Equatable {
        /// The record's name for the permission.
        public let name: String
        /// The API's own answer, spelled as the API spells it
        /// (`trusted=false`, `authorizationStatus=notDetermined`, `OSStatus=-1744`).
        public let raw: String
        /// The answer as granted, denied or undetermined.
        public let status: PermissionStatus
    }

    /// Reads every permission of the record in this process.
    public static func measure() async -> [Reading] {
        var readings: [Reading] = []
        for entry in ApplicationSuitePermissionRecord.entries {
            readings.append(await read(entry))
        }
        return readings
    }

    private static func read(_ entry: ApplicationSuitePermissionRecord.Entry) async -> Reading {
        switch entry.permission {
        case .accessibility:
            let options = ["AXTrustedCheckOptionPrompt": false] as CFDictionary
            let trusted = AXIsProcessTrustedWithOptions(options)
            return Reading(name: entry.name, raw: "trusted=\(trusted)", status: trusted ? .granted : .denied)
        case .notifications:
            let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
            return Reading(
                name: entry.name, raw: "authorizationStatus=\(name(of: status))", status: permission(of: status))
        case .automation(let bundleID):
            let status = await automation(bundleID)
            let mapped: PermissionStatus = switch status {
            case noErr: .granted
            case OSStatus(errAEEventNotPermitted): .denied
            default: .undetermined
            }
            return Reading(name: entry.name, raw: "OSStatus=\(status)", status: mapped)
        default:
            return Reading(name: entry.name, raw: "not-measured", status: .undetermined)
        }
    }

    /// `AEDeterminePermissionToAutomateTarget` for `bundleID`, never asking,
    /// off the cooperative pool (it can block).
    private static func automation(_ bundleID: String) async -> OSStatus {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                var target = AEAddressDesc()
                let bytes = Array(bundleID.utf8)
                let created = bytes.withUnsafeBufferPointer {
                    AECreateDesc(DescType(typeApplicationBundleID), $0.baseAddress, $0.count, &target)
                }
                guard created == noErr else { return continuation.resume(returning: OSStatus(created)) }
                defer { AEDisposeDesc(&target) }
                let status = AEDeterminePermissionToAutomateTarget(&target, typeWildCard, typeWildCard, false)
                continuation.resume(returning: status)
            }
        }
    }

    private static func name(of status: UNAuthorizationStatus) -> String {
        switch status {
        case .notDetermined: "notDetermined"
        case .denied: "denied"
        case .authorized: "authorized"
        case .provisional: "provisional"
        case .ephemeral: "ephemeral"
        @unknown default: "unknown(\(status.rawValue))"
        }
    }

    private static func permission(of status: UNAuthorizationStatus) -> PermissionStatus {
        switch status {
        case .authorized, .provisional, .ephemeral: .granted
        case .denied: .denied
        default: .undetermined
        }
    }
}
