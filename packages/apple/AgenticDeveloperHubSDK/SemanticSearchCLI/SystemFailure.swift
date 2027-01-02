import Darwin

/// An error number the system gave.
struct SystemFailure: Error, Equatable {
    let code: Int32
}

extension SystemFailure: CustomStringConvertible {
    var description: String { String(cString: strerror(code)) }
}
