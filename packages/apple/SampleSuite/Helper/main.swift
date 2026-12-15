import AgenticDeveloperHubSDKMacOS

// The sample suite's helper: the toolkit's helper type and nothing else.
let app = ApplicationSuiteHelperAppDelegate(definition: SampleSuite.definition, helperName: SampleSuite.buildHelperName)
SampleSuite.attachSampleParts(to: app)
app.run()
