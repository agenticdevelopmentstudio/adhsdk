/// The process exit codes of the `semantic-search` command. A caller reads
/// them as the class of a failure.
public enum SearchExitStatus: Int32, Sendable {
    /// The operation answered.
    case success = 0
    /// The command line, or a line of stdin, cannot be used, or stdin cannot be read.
    case badInput = 2
    /// The embedding model cannot be loaded or used.
    case model = 3
    /// The database cannot be opened, read or written.
    case database = 4
    /// The answer cannot be written to stdout. What the run did stays done.
    case output = 5
}
