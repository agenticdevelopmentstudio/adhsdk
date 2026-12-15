import AgenticDeveloperHubSDKMacOS

// The sample suite's host: the toolkit's host type, with the global menu
// unless SAMPLE_SUITE_GLOBAL_MENU=0.
let app = ApplicationSuiteHostAppDelegate(definition: SampleSuite.definition, globalMenu: SampleSuite.globalMenu())
SampleSuite.attachSampleParts(to: app)
app.run()
