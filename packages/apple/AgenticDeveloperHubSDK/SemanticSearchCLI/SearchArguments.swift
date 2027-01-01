/// An operation's flags, checked.
struct SearchArguments: Equatable {
    /// The database file, from `--db`.
    let database: String
    /// The model bundle's directory, from `--model`.
    let model: String?
    /// Whether `--ids` was given.
    let ids: Bool

    /// Reads the flags that follow the operation's name. `--ids` is refused
    /// unless `allowsIDs`.
    init(flags: some Sequence<String>, allowsIDs: Bool = false) throws(SearchCommandFailure) {
        var database: String?
        var model: String?
        var ids = false
        var rest = flags.makeIterator()
        while let flag = rest.next() {
            switch flag {
            case "--db": database = try Self.value(of: flag, rest.next())
            case "--model": model = try Self.value(of: flag, rest.next())
            case "--ids" where allowsIDs: ids = true
            default: throw SearchCommandFailure(.badInput, "unknown flag '\(flag)'")
            }
        }
        guard let database else { throw SearchCommandFailure(.badInput, "--db PATH is required") }
        self.database = database
        self.model = model
        self.ids = ids
    }

    /// `next` as the value of `flag`. Text that looks like another flag is a
    /// forgotten value: taken as a path, `--db --model` would create a
    /// database file named `--model`.
    private static func value(of flag: String, _ next: String?) throws(SearchCommandFailure) -> String {
        guard let next, !next.isEmpty, !next.hasPrefix("--") else {
            throw SearchCommandFailure(.badInput, "\(flag) needs a value")
        }
        return next
    }
}
