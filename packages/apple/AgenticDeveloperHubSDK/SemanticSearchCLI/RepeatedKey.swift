import Foundation

/// Finds a key that one JSON object gives twice. Decoding cannot report it: a
/// decoded object has one value for each key, and the other value is gone.
enum RepeatedKey {
    /// The first key that its object has already given. `json` must be valid
    /// JSON in UTF-8. Two keys are the same when Swift's `String` says so, as
    /// in the dictionary an object is decoded into.
    static func first(in json: Data) throws -> String? {
        try json.withUnsafeBytes { bytes in
            // The keys given so far by each object that is open; nil for an array.
            var open: [Set<String>?] = []
            var index = 0
            while index < bytes.count {
                switch bytes[index] {
                case UInt8(ascii: "{"): open.append([])
                case UInt8(ascii: "["): open.append(nil)
                case UInt8(ascii: "}"), UInt8(ascii: "]"): open.removeLast()
                case UInt8(ascii: "\""):
                    let end = endOfString(in: bytes, from: index)
                    if isKey(in: bytes, endingAt: end) {
                        // Decoded, because a key may be written with escapes.
                        let key = try JSONDecoder().decode(String.self, from: Data(bytes[index...end]))
                        if open[open.count - 1]?.insert(key).inserted == false { return key }
                    }
                    index = end
                default: break
                }
                index += 1
            }
            return nil
        }
    }

    /// The closing quote of the string whose opening quote is at `start`.
    private static func endOfString(in bytes: UnsafeRawBufferPointer, from start: Int) -> Int {
        var index = start + 1
        while bytes[index] != UInt8(ascii: "\"") {
            index += bytes[index] == UInt8(ascii: "\\") ? 2 : 1
        }
        return index
    }

    /// Whether a colon follows the string whose closing quote is at `end`.
    private static func isKey(in bytes: UnsafeRawBufferPointer, endingAt end: Int) -> Bool {
        var index = end + 1
        while index < bytes.count, [0x20, 0x09, 0x0A, 0x0D].contains(bytes[index]) { index += 1 }
        return index < bytes.count && bytes[index] == UInt8(ascii: ":")
    }
}
