import AgenticDeveloperHubSDKMacOS
import Foundation

/// The sample suite, described once: the host SampleSuite and its one
/// helper SampleHelper, no daemon, not sandboxed. The targets' bundle ids in
/// `project.yml` follow this definition's scheme.
enum SampleSuite {

    static let hostName = "SampleSuite"
    static let helperName = "SampleHelper"

    static let definition = ApplicationSuiteDefinition.scheme(
        id: "com.agenticdevelopmentstudio.samplesuite",
        hostName: hostName,
        helperNames: [helperName],
        appGroupID: "K2NA732JAX.com.agenticdevelopmentstudio.samplesuite",
        isSandboxed: false)
}
