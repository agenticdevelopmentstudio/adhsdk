import AgenticDeveloperHubSDKSemanticSearchCLI
import Foundation
import Testing

/// Lines read from a file descriptor, and the two ways reading stops.
struct DescriptorLinesTests {
    private let scratch: ScratchDirectory

    init() throws {
        scratch = try ScratchDirectory()
    }

    @Test(arguments: [
        ("", []), ("one\ntwo\n", ["one", "two"]), ("one\ntwo", ["one", "two"]), ("\n\none\r\n", ["", "", "one\r"])
    ])
    func linesAreGivenUntilTheEnd(text: String, expected: [String]) throws {
        #expect(try read(Data(text.utf8)) == expected.map { Data($0.utf8) })
    }

    @Test func bytesThatAreNotTextAreGivenAsTheyAre() throws {
        #expect(try read(Data([0xFF, 0x00, 0x0A, 0xC3])) == [Data([0xFF, 0x00]), Data([0xC3])])
    }

    @Test func aDirectoryCannotBeRead() throws {
        let lines = DescriptorLines(open(FileManager.default.temporaryDirectory.path, O_RDONLY))
        let failure = #expect(throws: (any Error).self) { try lines.next() }
        #expect(String(describing: try #require(failure)) == "Is a directory")
    }

    @Test func aDescriptorThatIsNotOpenCannotBeRead() {
        #expect(throws: (any Error).self) { try DescriptorLines(-1).next() }
    }

    @Test func aFailurePartWayThroughIsNotTheEnd() throws {
        // Reading an empty pipe that does not wait fails while its other end is open.
        let pipe = Pipe()
        let reader = dup(pipe.fileHandleForReading.fileDescriptor)
        #expect(fcntl(reader, F_SETFL, O_NONBLOCK) == 0)
        try pipe.fileHandleForWriting.write(contentsOf: Data("one\npart of a line".utf8))
        let lines = DescriptorLines(reader)
        #expect(try lines.next() == Data("one".utf8))
        #expect(throws: (any Error).self) { try lines.next() }
    }

    private func read(_ bytes: Data) throws -> [Data] {
        let path = scratch.path("input")
        try bytes.write(to: URL(fileURLWithPath: path))
        let lines = DescriptorLines(open(path, O_RDONLY))
        var read: [Data] = []
        while let line = try lines.next() { read.append(line) }
        return read
    }
}
