/// A failure that ends the run: the exit status it maps to and why, in words.
struct SearchCommandFailure: Error, Equatable {
    let status: SearchExitStatus
    let reason: String

    init(_ status: SearchExitStatus, _ reason: String) {
        self.status = status
        self.reason = reason
    }
}
