/// One entry of a document's metadata: the caller's field names and their values.
typealias MetadataEntry = [String: String]

/// One document on `index`'s stdin.
struct IndexLine {
    let id: String
    let title: String
    /// Nil when the line gives none, which keeps the held text.
    let content: String?
    let entries: [MetadataEntry]
}

extension IndexLine: Decodable {
    private enum CodingKeys: String, CodingKey {
        case id, title, content, entries
    }

    init(from decoder: any Decoder) throws {
        let line = try decoder.container(keyedBy: CodingKeys.self)
        id = try line.decode(String.self, forKey: .id)
        title = try line.decode(String.self, forKey: .title)
        content = try line.decodeIfPresent(String.self, forKey: .content)
        // Only a missing list is an empty one; `decodeIfPresent` would also take a null.
        entries = line.contains(.entries) ? try line.decode([MetadataEntry].self, forKey: .entries) : []
    }
}
