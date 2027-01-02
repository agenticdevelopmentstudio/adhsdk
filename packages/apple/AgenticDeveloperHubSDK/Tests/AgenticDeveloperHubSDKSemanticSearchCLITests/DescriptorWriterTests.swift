import AgenticDeveloperHubSDKSemanticSearchCLI
import Foundation
import Testing

/// Lines written to a file descriptor, and the ways writing fails.
struct DescriptorWriterTests {
    @Test func eachLineIsWrittenAtOnceWithItsNewline() throws {
        let pipe = Pipe()
        let writer = DescriptorWriter(pipe.fileHandleForWriting.fileDescriptor)
        try writer.write("one")
        #expect(pipe.fileHandleForReading.availableData == Data("one\n".utf8))
        try writer.write("caf\u{E9}")
        try writer.write("")
        #expect(pipe.fileHandleForReading.availableData == Data("caf\u{E9}\n\n".utf8))
    }

    @Test func aLineLongerThanAPipeHoldsIsWrittenWhole() async throws {
        let pipe = Pipe()
        let line = String(repeating: "0123456789", count: 100_000)
        async let read = Task.detached { pipe.fileHandleForReading.readDataToEndOfFile() }.value
        try DescriptorWriter(pipe.fileHandleForWriting.fileDescriptor).write(line)
        try pipe.fileHandleForWriting.close()
        #expect(await read == Data((line + "\n").utf8))
    }

    @Test func aDescriptorThatCannotBeWrittenThrows() throws {
        let readOnly = open("/dev/null", O_RDONLY)
        defer { close(readOnly) }
        for descriptor in [-1, readOnly] {
            #expect(throws: (any Error).self) { try DescriptorWriter(descriptor).write("one") }
        }
    }

    @Test func aPipeWhoseReaderIsGoneThrows() throws {
        let pipe = Pipe()
        let descriptor = pipe.fileHandleForWriting.fileDescriptor
        // The signal is for the process to ignore; a test only spares its own descriptor.
        #expect(fcntl(descriptor, F_SETNOSIGPIPE, 1) == 0)
        try pipe.fileHandleForReading.close()
        #expect(throws: (any Error).self) { try DescriptorWriter(descriptor).write("one") }
    }
}
