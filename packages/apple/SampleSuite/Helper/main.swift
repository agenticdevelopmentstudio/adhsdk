import AppKit

// The sample suite's helper app. Under the test probe it may never activate.
let delegate = SampleSuiteAppDelegate(appName: SampleSuite.helperName)
let application = NSApplication.shared
if delegate.isProbe {
    application.setActivationPolicy(.prohibited)
}
application.delegate = delegate
application.run()
