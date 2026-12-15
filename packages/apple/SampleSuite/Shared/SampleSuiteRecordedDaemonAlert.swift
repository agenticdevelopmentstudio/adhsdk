import AgenticDeveloperHubSDKMacOS
import Foundation

/// The probe's stand-in for the Login Items prompt: records it on standard
/// output and answers Not Now, so a live check never shows a modal alert.
@MainActor
final class SampleSuiteRecordedDaemonAlert: ApplicationSuiteDaemonAlertPresenting {
    func presentLoginItemOff(daemonName: String, appName: String, suiteName: String) -> Bool {
        let title = ApplicationSuiteLoginItemAlert.title(daemonName: daemonName)
        FileHandle.standardOutput.write(Data("daemon-alert \(title)\n".utf8))
        return false
    }
}
