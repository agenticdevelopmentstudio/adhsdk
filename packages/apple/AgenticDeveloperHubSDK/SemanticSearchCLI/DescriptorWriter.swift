import Foundation

/// Writes lines to a file descriptor as they come, with no buffer that could
/// fail later: an output of ``SearchCommand`` for a caller that is a process.
/// Such a caller ignores SIGPIPE, which would end it when a reader is gone.
public struct DescriptorWriter: Sendable {
    private let descriptor: Int32

    public init(_ descriptor: Int32) {
        self.descriptor = descriptor
    }

    /// Writes `line` and a newline. Throws when not all of it can be written.
    public func write(_ line: String) throws {
        try Data((line + "\n").utf8).withUnsafeBytes { bytes in
            var rest = bytes[...]
            while !rest.isEmpty {
                // The system refuses a count over `Int32.max`.
                let part = UnsafeRawBufferPointer(rebasing: rest.prefix(1 << 30))
                let written = Darwin.write(descriptor, part.baseAddress, part.count)
                if written >= 0 {
                    rest = rest.dropFirst(written)
                } else if errno != EINTR {
                    throw SystemFailure(code: errno)
                }
            }
        }
    }
}
