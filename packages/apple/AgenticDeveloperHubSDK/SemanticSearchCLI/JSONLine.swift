import Foundation

/// How the command writes JSON: one object per line, keys sorted so the same
/// answer is always the same text.
enum JSONLine {
    static func encode(_ value: some Encodable) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        // JSONEncoder writes UTF-8, so nothing is ever replaced here.
        // swiftlint:disable:next optional_data_string_conversion
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }

    /// The stderr line for a failure.
    static func error(_ reason: String) -> String {
        (try? encode(ErrorEvent(reason: reason))) ?? #"{"event":"error","reason":"unencodable"}"#
    }
}

extension JSONLine {
    private struct ErrorEvent: Encodable {
        let event = "error"
        let reason: String
    }
}
