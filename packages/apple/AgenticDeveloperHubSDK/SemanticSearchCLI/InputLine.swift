import Foundation

/// One line of stdin, read the way every operation that takes lines reads it.
struct InputLine {
    /// The line's place on stdin, from 1.
    let number: Int
    let json: Data

    /// The line as a `Value`, which `kind` names in the reason when it is not one.
    func decode<Value: Decodable>(_ type: Value.Type, as kind: String) throws(SearchCommandFailure) -> Value {
        // The decoder would also read UTF-16 and UTF-32, which hold zero bytes here.
        guard String(validating: json, as: UTF8.self) != nil, !json.contains(0) else {
            throw refused("not JSON in UTF-8")
        }
        let value: Value
        let repeatedKey: String?
        do {
            value = try JSONDecoder().decode(type, from: json)
            repeatedKey = try RepeatedKey.first(in: json)
        } catch {
            throw refused("not \(kind): \(error)")
        }
        if let repeatedKey { throw refused("one object gives the key '\(repeatedKey)' twice") }
        return value
    }

    /// Hands each line that `next` gives to `body`. Input that cannot be read
    /// ends the run as bad input, and is not taken for the end of the lines.
    static func forEach(
        of next: () throws -> Data?, _ body: (InputLine) throws(SearchCommandFailure) -> Void
    ) throws(SearchCommandFailure) {
        var number = 0
        while true {
            let json: Data?
            do {
                json = try next()
            } catch {
                throw SearchCommandFailure(.badInput, "stdin cannot be read after \(number) lines: \(error)")
            }
            guard let json else { return }
            number += 1
            try body(InputLine(number: number, json: json))
        }
    }

    func refused(_ reason: String) -> SearchCommandFailure {
        SearchCommandFailure(.badInput, "line \(number): \(reason)")
    }
}

/// The ids the lines read so far have given. They are bytes, because Swift
/// takes two strings that differ only in Unicode normalization for equal and
/// the database does not.
struct GivenIDs {
    private var ids = Set<Data>()

    /// Adds the id of `line`, or refuses the line when the id is empty or
    /// another line gave it.
    mutating func add(_ id: String, of line: InputLine) throws(SearchCommandFailure) {
        if id.isEmpty { throw line.refused("the id is empty") }
        if !ids.insert(Data(id.utf8)).inserted { throw line.refused("the id '\(id)' was already given") }
    }
}

extension KeyedDecodingContainer {
    /// The value of `key`, or `value` when the key is missing. A null is not a
    /// missing key and is refused, which `decodeIfPresent` would not do.
    func decode<Value: Decodable>(_ key: Key, whenMissing value: Value) throws -> Value {
        contains(key) ? try decode(Value.self, forKey: key) : value
    }
}

extension Decoder {
    /// The object being decoded, refused when it has a key that `Keys` does
    /// not name: what a misspelled key holds would be dropped unseen.
    func container<Keys: CodingKey>(withOnly keys: Keys.Type) throws -> KeyedDecodingContainer<Keys> {
        let given = try container(keyedBy: AnyKey.self)
        if let unknown = given.allKeys.first(where: { Keys(stringValue: $0.stringValue) == nil }) {
            throw DecodingError.dataCorruptedError(
                forKey: unknown, in: given, debugDescription: "unknown key '\(unknown.stringValue)'")
        }
        return try container(keyedBy: keys)
    }
}

private struct AnyKey: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }

    init(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
}
