import AgenticDeveloperHubSDKMacOS

// The sample suite's second helper: the toolkit's helper type and nothing else.
let app = ApplicationSuiteHelperAppDelegate(
    definition: SampleSuite.definition, helperName: SampleSuite.secondHelperName)
SampleSuite.attachSampleParts(to: app)
app.run()
