import AgenticDeveloperHubSDKMacOS
import Foundation

// The sample suite's daemon: a login item in the host's
// Contents/Library/LoginItems/, started by launchd. It always declares
// itself, whatever the apps' environment.
let definition = SampleSuite.definition(environment: [SampleSuite.daemonVariable: "1"])
do {
    try ApplicationSuiteDaemonListener(definition: definition).run()
} catch {
    FileHandle.standardError.write(Data("SampleDaemon: \(error.localizedDescription)\n".utf8))
    exit(1)
}
