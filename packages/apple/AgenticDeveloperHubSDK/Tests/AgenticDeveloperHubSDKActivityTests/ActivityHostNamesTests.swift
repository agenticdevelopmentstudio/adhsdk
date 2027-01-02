import XCTest
// Not `@testable`: a host builds the value from outside the module, and this
// file compiles only while it can.
import AgenticDeveloperHubSDKActivity

final class ActivityHostNamesTests: XCTestCase {
    func testAHostBuildsTheValueAndReadsItsNamesBack() {
        let names = ActivityHostNames(
            appName: "Globex", daemonName: "globexd", logSubsystem: "com.example.globexd")

        XCTAssertEqual(names.appName, "Globex")
        XCTAssertEqual(names.daemonName, "globexd")
        XCTAssertEqual(names.logSubsystem, "com.example.globexd")
    }
}
