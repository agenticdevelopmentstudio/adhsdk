import Foundation

/// The one JSON dialect the agents framework stores and serves: ISO-8601 dates
/// and sorted keys, so a stored row, an HTTP body and a test fixture read the
/// same. Public so a client of the HTTP surface (a CLI) decodes it the same
/// way. Each call returns a fresh coder, because `JSONEncoder` and
/// `JSONDecoder` are not `Sendable`.
public enum AgentsJSON {

    /// Now, to the whole second: the precision of the ISO-8601 dates this
    /// dialect writes. A whole number of seconds is also exact through a
    /// store's `timeIntervalSince1970`. Every time the host stamps on something
    /// it serves (an activity entry, an undo, a message, an approval) comes
    /// from here, so the value the host holds, the row read back and the value
    /// a client decodes are equal, and times sorted together (a transcript's
    /// messages, activity and approvals) share one precision in process as
    /// they do on the wire.
    public static func now() -> Date {
        wholeSecond(Date())
    }

    /// `date` to the whole second, down unless `rule` says otherwise: a
    /// deadline rounds up, so it never comes early.
    public static func wholeSecond(_ date: Date, _ rule: FloatingPointRoundingRule = .down) -> Date {
        Date(timeIntervalSince1970: date.timeIntervalSince1970.rounded(rule))
    }

    public static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return encoder
    }

    public static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    public static func encode<Value: Encodable>(_ value: Value) throws -> Data {
        try encoder().encode(value)
    }

    public static func encodeString<Value: Encodable>(_ value: Value) throws -> String {
        String(bytes: try encode(value), encoding: .utf8) ?? ""
    }

    public static func decode<Value: Decodable>(_ type: Value.Type, from data: Data) throws -> Value {
        try decoder().decode(type, from: data)
    }

    public static func decode<Value: Decodable>(_ type: Value.Type, from string: String) throws -> Value {
        try decode(type, from: Data(string.utf8))
    }
}
