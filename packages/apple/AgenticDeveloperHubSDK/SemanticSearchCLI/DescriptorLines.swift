import Foundation

/// The lines of a file descriptor, which it owns and closes: the input of
/// ``SearchCommand`` for a caller that is a process.
public final class DescriptorLines {
    private let stream: Result<UnsafeMutablePointer<FILE>, SystemFailure>

    public init(_ descriptor: Int32) {
        stream = fdopen(descriptor, "r").map { .success($0) } ?? .failure(SystemFailure(code: errno))
    }

    deinit {
        if case .success(let open) = stream { fclose(open) }
    }

    /// The next line as the bytes it holds, without its newline; nil once the
    /// input was read to its end. Throws when it cannot be read.
    public func next() throws -> Data? {
        let stream = try stream.get()
        var line: UnsafeMutablePointer<CChar>?
        var capacity = 0
        defer { free(line) }
        // `readLine` would replace bytes that are not UTF-8, and would return nil for a failure too.
        let length = getline(&line, &capacity, stream)
        let code = errno
        guard length > 0, let line else {
            if feof(stream) != 0 { return nil }
            throw SystemFailure(code: code)
        }
        let bytes = Data(bytes: line, count: length)
        return bytes.last == UInt8(ascii: "\n") ? bytes.dropLast() : bytes
    }
}
