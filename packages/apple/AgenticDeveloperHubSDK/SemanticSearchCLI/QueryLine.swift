import AgenticDeveloperHubSDKSemanticSearch
import Foundation

/// One query on `search`'s stdin, as its line gives it.
struct QueryLine {
    let id: String
    let text: String
    let terms: [String]
    let mode: String
    let limit: Int
    /// The values each field may have.
    let lists: [String: [String]]
    let ranges: [String: EntryConditions.Bounds]
}

extension QueryLine: Decodable {
    private enum CodingKeys: String, CodingKey {
        case id, text, terms, mode, limit
        case lists = "where"
        case ranges = "range"
    }

    init(from decoder: any Decoder) throws {
        let line = try decoder.container(withOnly: CodingKeys.self)
        id = try line.decode(String.self, forKey: .id)
        text = try line.decode(String.self, forKey: .text)
        terms = try line.decode(.terms, whenMissing: [])
        mode = try line.decode(.mode, whenMissing: SearchMode.combined.rawValue)
        limit = try line.decode(.limit, whenMissing: 10)
        lists = try line.decode(.lists, whenMissing: [:])
        ranges = try line.decode(.ranges, whenMissing: [:])
    }
}

extension EntryConditions.Bounds: Decodable {
    private enum CodingKeys: String, CodingKey {
        case first = "from"
        case last = "to"
    }

    init(from decoder: any Decoder) throws {
        let bounds = try decoder.container(withOnly: CodingKeys.self)
        first = try bounds.decode(.first, whenMissing: "")
        last = try bounds.decode(.last, whenMissing: "")
    }
}
