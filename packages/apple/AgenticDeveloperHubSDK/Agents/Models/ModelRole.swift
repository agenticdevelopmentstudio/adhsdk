import Foundation

/// A role the suite names: the id an entry stores in `ModelEntry.roles` and a
/// selector resolves (`.role(id)`), with the name and summary a person sees.
/// Stored ids never change; `ModelEntry.roles` stays free-form, so an entry
/// may hold a role outside the catalog.
public struct ModelRole: Sendable, Equatable, Identifiable {
    public let id: String
    public let displayName: String
    public let summary: String

    public init(id: String, displayName: String, summary: String) {
        self.id = id
        self.displayName = displayName
        self.summary = summary
    }

    /// The roles the suite names, in the order they are shown.
    public static let catalog: [ModelRole] = [
        ModelRole(id: "smart", displayName: "Default", summary: "Chat and most agent work."),
        ModelRole(
            id: "fast", displayName: "Fast",
            summary: "Quick, cheap decisions, such as triaging a notice when it arrives."),
        ModelRole(id: "local", displayName: "Local", summary: "Work that must never leave this Mac."),
        ModelRole(id: "embedding", displayName: "Embedding", summary: "Embeddings for search.")
    ]

    /// The catalog name of `role`, or the raw id for a role outside the catalog.
    public static func displayName(for role: String) -> String {
        catalog.first { $0.id == role }?.displayName ?? role
    }
}
