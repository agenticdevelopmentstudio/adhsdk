/// What `search` prints for one query.
struct SearchResultLine: Encodable {
    let id: String
    let hits: [SearchHitLine]
}

/// One document that answers a query, by its best passage.
struct SearchHitLine {
    let documentID: String
    let chunk: Int
    /// Nil for a hit that came from a keyword list.
    let similarity: Float?
    let content: String
    let entries: [MetadataEntry]
}

extension SearchHitLine: Encodable {
    private enum CodingKeys: String, CodingKey {
        case documentID = "document_id"
        case chunk, similarity, content, entries
    }

    /// Writes a nil `similarity` as null; the synthesized encoder would leave
    /// the key out.
    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(documentID, forKey: .documentID)
        try container.encode(chunk, forKey: .chunk)
        try container.encode(similarity, forKey: .similarity)
        try container.encode(content, forKey: .content)
        try container.encode(entries, forKey: .entries)
    }
}
