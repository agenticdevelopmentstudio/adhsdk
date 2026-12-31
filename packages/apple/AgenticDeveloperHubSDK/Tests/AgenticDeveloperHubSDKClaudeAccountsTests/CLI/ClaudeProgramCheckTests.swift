@testable import AgenticDeveloperHubSDKClaudeAccountsCLI
import Foundation
import XCTest

/// ``ClaudeProgramCheck``: which file a start would run, over stand-in
/// directories, and the real signature check, over programs made here. No
/// program is run and no installed `claude` is looked at.
final class ClaudeProgramCheckTests: XCTestCase {

    // MARK: - Finding

    func testTheFirstClaudeThatPassesIsTheOneToStart() throws {
        let claude = try StandInClaude()
        let path = try claude.install(in: "a")
        try claude.install(in: "b")
        XCTAssertEqual(claude.check(path: ["empty", "a", "b"]).run(), .passed(path: path))
        XCTAssertEqual(claude.checked.all, [path])
    }

    func testAFirstClaudeThatFailsIsRefusedEvenWhenALaterOneWouldPass() throws {
        let claude = try StandInClaude { $0.contains("/good/") }
        let bad = try claude.install(in: "bad")
        try claude.install(in: "good")
        XCTAssertEqual(claude.check(path: ["bad", "good"]).run(), .refused(path: bad))
        XCTAssertEqual(claude.checked.all, [bad], "the search went on past the first claude")
    }

    func testNoClaudeOnThePathIsNotFound() throws {
        let claude = try StandInClaude()
        try claude.install(in: "elsewhere")
        XCTAssertEqual(claude.check(path: ["empty"]).run(), .notFound)
        XCTAssertEqual(claude.checked.all, [])
    }

    /// `execvp` has a path of its own for an unset one. None of it is tried,
    /// and neither is the working directory.
    func testAnUnsetOrEmptyPathIsNotFound() throws {
        let claude = try StandInClaude()
        let directory = try claude.directory("here")
        try claude.install(in: "here")
        XCTAssertEqual(claude.check(searchPath: nil, workingDirectory: directory.path).run(), .notFound)
        XCTAssertEqual(claude.check(searchPath: "", workingDirectory: directory.path).run(), .notFound)
    }

    func testAnEmptyOrRelativeEntryIsMadeAbsolute() throws {
        let claude = try StandInClaude()
        let path = try claude.install(in: "here/bin")
        let here = try claude.directory("here").path
        XCTAssertEqual(claude.check(searchPath: "bin", workingDirectory: here).run(), .passed(path: path))
        XCTAssertEqual(claude.check(searchPath: "../here/bin", workingDirectory: here).run(), .passed(path: path))
        let inside = claude.check(searchPath: "/nowhere:", workingDirectory: here + "/bin")
        XCTAssertEqual(inside.run(), .passed(path: path))
        XCTAssertEqual(claude.checked.all, [path, path, path])
    }

    func testARelativeEntryWithNoWorkingDirectoryLeadsNowhere() throws {
        let claude = try StandInClaude()
        let path = try claude.install(in: "bin")
        let absolute = claude.root.appendingPathComponent("bin").path
        XCTAssertEqual(
            claude.check(searchPath: ".:\(absolute)", workingDirectory: "").run(), .passed(path: path))
    }

    func testADirectoryAFileWithoutPermissionAndADanglingLinkArePassedOver() throws {
        let claude = try StandInClaude()
        try claude.directory("directory/claude")
        try claude.install(in: "plain", executable: false)
        try claude.link(in: "dangling", to: "/nowhere/claude")
        let path = try claude.install(in: "good")
        XCTAssertEqual(claude.check(path: ["directory", "plain", "dangling", "good"]).run(), .passed(path: path))
        XCTAssertEqual(claude.checked.all, [path])
    }

    func testAChainOfLinksIsResolvedOnceAndRetargetingItChangesNothing() throws {
        let claude = try StandInClaude()
        let file = try claude.install(in: "versions/1")
        let other = try claude.install(in: "versions/2")
        try claude.link(in: "current", to: file)
        try claude.link(in: "bin", to: claude.root.appendingPathComponent("current/claude").path)
        claude.onCheck = { [weak claude] _ in try? claude?.link(in: "bin", to: other) }
        XCTAssertEqual(claude.check(path: ["bin"]).run(), .passed(path: file))
        XCTAssertEqual(claude.checked.all, [file])
    }

    // MARK: - The real signature check

    /// Signs copies of a system program. Every refusal below is paired with
    /// the same file passing a requirement it does meet, so it is refused for
    /// what is wrong with it and not because the check refuses everything.
    private func program(in claude: StandInClaude, _ name: String) throws -> String {
        let file = try claude.directory(name).appendingPathComponent("claude")
        try FileManager.default.copyItem(at: URL(fileURLWithPath: "/usr/bin/true"), to: file)
        return file.path
    }

    private func codesign(_ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        process.arguments = arguments
        process.standardError = FileHandle.nullDevice
        let done = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in done.signal() }
        try process.run()
        XCTAssertEqual(done.wait(timeout: .now() + 60), .success, "codesign did not finish")
        XCTAssertEqual(process.terminationStatus, 0, "codesign \(arguments)")
    }

    private let claimsToBeClaudeCode = #"identifier "com.anthropic.claude-code""#

    func testAScriptIsRefused() throws {
        let claude = try StandInClaude()
        XCTAssertFalse(ClaudeProgramCheck.isSignedByAnthropic(try claude.install(in: "bin")))
    }

    func testAnUnsignedProgramIsRefused() throws {
        let claude = try StandInClaude()
        let path = try program(in: claude, "bin")
        try codesign(["--remove-signature", path])
        XCTAssertFalse(ClaudeProgramCheck.isSignedByAnthropic(path))
    }

    func testAnAdHocSignatureWithTheRightIdentifierIsRefused() throws {
        let claude = try StandInClaude()
        let path = try program(in: claude, "bin")
        try codesign(["--force", "--sign", "-", "--identifier", "com.anthropic.claude-code", path])
        XCTAssertTrue(ClaudeProgramCheck.satisfies(claimsToBeClaudeCode, path: path))
        XCTAssertFalse(ClaudeProgramCheck.isSignedByAnthropic(path))
    }

    /// Apple's own programs meet `anchor apple generic`; the team and the
    /// identifier are what refuse them.
    func testAProgramSignedBySomeoneElseIsRefused() {
        XCTAssertTrue(ClaudeProgramCheck.satisfies("anchor apple generic", path: "/usr/bin/true"))
        XCTAssertFalse(ClaudeProgramCheck.isSignedByAnthropic("/usr/bin/true"))
    }

    func testAProgramChangedAfterItWasSignedIsRefused() throws {
        let claude = try StandInClaude()
        let path = try program(in: claude, "bin")
        try codesign(["--force", "--sign", "-", "--identifier", "com.anthropic.claude-code", path])
        XCTAssertTrue(ClaudeProgramCheck.satisfies(claimsToBeClaudeCode, path: path))

        var bytes = try Data(contentsOf: URL(fileURLWithPath: path))
        bytes.append(0)
        try bytes.write(to: URL(fileURLWithPath: path))
        XCTAssertFalse(ClaudeProgramCheck.satisfies(claimsToBeClaudeCode, path: path))
    }

    /// The bundle's signature speaks for its main program and its seal, not
    /// for another file beside the main one.
    func testABundleVouchesOnlyForItsMainProgramAndOnlyWhileItsSealHolds() throws {
        let claude = try StandInClaude()
        let app = claude.root.appendingPathComponent("claude.app")
        let main = try program(in: claude, "claude.app/Contents/MacOS")
        let info = try PropertyListSerialization.data(
            fromPropertyList: [
                "CFBundleExecutable": "claude", "CFBundleIdentifier": "com.anthropic.claude-code",
                "CFBundlePackageType": "APPL"
            ], format: .xml, options: 0)
        try info.write(to: app.appendingPathComponent("Contents/Info.plist"))
        let resource = try claude.directory("claude.app/Contents/Resources").appendingPathComponent("notes.txt")
        try Data("sealed".utf8).write(to: resource)
        try codesign(["--force", "--sign", "-", app.path])
        XCTAssertTrue(ClaudeProgramCheck.satisfies(claimsToBeClaudeCode, path: main))
        XCTAssertFalse(ClaudeProgramCheck.satisfies(claimsToBeClaudeCode, path: app.path))
        XCTAssertFalse(ClaudeProgramCheck.satisfies(claimsToBeClaudeCode, path: resource.path))

        try Data("changed".utf8).write(to: resource)
        XCTAssertFalse(ClaudeProgramCheck.satisfies(claimsToBeClaudeCode, path: main))
    }

    func testAFileThatIsGoneOrARequirementThatDoesNotParseIsRefused() {
        XCTAssertFalse(ClaudeProgramCheck.isSignedByAnthropic("/nowhere/claude"))
        XCTAssertFalse(ClaudeProgramCheck.satisfies("not a requirement (", path: "/usr/bin/true"))
    }
}
