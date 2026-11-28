import Foundation

/// Where the partner keeps its files: a `partner` folder in the app's own
/// storage folder, and the skills it writes in the home's `.claude/skills`.
public struct PartnerPaths: Sendable, Equatable {
    public let home: URL
    /// The folder the partner's files are in.
    public let directory: URL

    /// `<home>/.<token>/partner`: the partner's folder in the app's dotfolder
    /// (`~/.adkitchen/partner`), as before the app had a support folder.
    public init(home: URL, token: String) {
        self.init(home: home, directory: home.appendingPathComponent(".\(token)").appendingPathComponent("partner"))
    }

    /// `<support folder>/partner`: the partner's folder beside the app's one
    /// database, in `~/Library/Application Support/<Name>/`
    /// (`AppStorageLocation.supportDirectory`). `home` is still the home the
    /// skills go under (`<home>/.claude/skills`), since Claude Code reads
    /// them from there; under a test home both are the test home's.
    public init(supportDirectory: URL, home: URL) {
        self.init(home: home, directory: supportDirectory.appendingPathComponent("partner", isDirectory: true))
    }

    private init(home: URL, directory: URL) {
        self.home = home
        self.directory = directory
    }

    public var mcpConfig: URL { directory.appendingPathComponent("mcp.json") }
    public var systemPrompt: URL { directory.appendingPathComponent("system-prompt.md") }
    public var jobsDirectory: URL { directory.appendingPathComponent("jobs") }
    public var reviewsDirectory: URL { directory.appendingPathComponent("reviews") }
    public var skillsDirectory: URL { home.appendingPathComponent(".claude").appendingPathComponent("skills") }

    public func skillFile(jobID: String) -> URL {
        skillsDirectory.appendingPathComponent("adkitchen-partner-\(jobID)").appendingPathComponent("SKILL.md")
    }
}
