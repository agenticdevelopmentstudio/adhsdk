import Foundation

/// How one notice is displayed, whatever the routing rules say. It wins over
/// the rule overrides and the urgency's set in
/// `NoticeRoutingRules.style(for:effectiveUrgency:)`.
///
/// Coded as the bare urgency string (`"now"`), `"hide"`, or
/// `{"items": <NoticeStyleSet>}`, so the first two read like a rule
/// override's `Target`. `{"style": "now"}` is accepted on decode as well.
public enum NoticeDisplayOverride: Codable, Sendable, Equatable {
    /// Use that urgency's style set.
    case style(Notice.Urgency)
    /// Use exactly these presentation items.
    case items(NoticeStyleSet)
    /// Never present; the notice stays in history only.
    case hide

    private enum CodingKeys: String, CodingKey {
        case style, items
    }

    public init(from decoder: Decoder) throws {
        if let raw = try? decoder.singleValueContainer().decode(String.self) {
            self = try Self.fromString(raw, codingPath: decoder.codingPath)
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let set = try container.decodeIfPresent(NoticeStyleSet.self, forKey: .items) {
            self = .items(set)
        } else if let raw = try container.decodeIfPresent(String.self, forKey: .style) {
            guard let urgency = Notice.Urgency(rawValue: raw) else {
                throw DecodingError.dataCorruptedError(
                    forKey: .style, in: container, debugDescription: "unknown urgency \(raw)")
            }
            self = .style(urgency)
        } else {
            throw DecodingError.dataCorrupted(.init(
                codingPath: decoder.codingPath, debugDescription: "display override needs style or items"))
        }
    }

    private static func fromString(_ raw: String, codingPath: [CodingKey]) throws -> NoticeDisplayOverride {
        if raw == "hide" { return .hide }
        guard let urgency = Notice.Urgency(rawValue: raw) else {
            throw DecodingError.dataCorrupted(.init(
                codingPath: codingPath, debugDescription: "unknown display override \(raw)"))
        }
        return .style(urgency)
    }

    public func encode(to encoder: Encoder) throws {
        switch self {
        case .hide:
            var container = encoder.singleValueContainer()
            try container.encode("hide")
        case .style(let urgency):
            var container = encoder.singleValueContainer()
            try container.encode(urgency.rawValue)
        case .items(let set):
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(set, forKey: .items)
        }
    }
}
