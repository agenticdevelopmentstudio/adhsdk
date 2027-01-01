/// What `status` prints first. `pending` and `stamp` are nil when no model loaded.
struct StatusLine: Equatable {
    let documents: Int
    let passages: Int
    let pending: Int?
    let stamp: String?
    let model: String
}

extension StatusLine: Codable {
    /// Writes a nil `pending` or `stamp` as null; the synthesized encoder
    /// would leave the key out.
    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(documents, forKey: .documents)
        try container.encode(passages, forKey: .passages)
        try container.encode(pending, forKey: .pending)
        try container.encode(stamp, forKey: .stamp)
        try container.encode(model, forKey: .model)
    }
}

/// What `status --ids` prints for each held document.
struct HeldDocument: Encodable {
    let id: String
    let title: String
    let entries: [MetadataEntry]
}
