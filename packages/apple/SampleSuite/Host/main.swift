import AppKit

// The sample suite's host app. Under the test probe it may never activate.
let delegate = SampleSuiteAppDelegate(appName: SampleSuite.hostName)
let application = NSApplication.shared
if delegate.isProbe {
    application.setActivationPolicy(.prohibited)
}
application.delegate = delegate
application.run()
