import Foundation

/// Tells the user a helper they chose from the Applications menu or the
/// status menu could not be launched: `ApplicationSuiteLaunchFailureAlert`
/// in the app, a recording stand-in in tests.
@MainActor
public protocol ApplicationSuiteLaunchFailurePresenting: AnyObject {
    /// Shows that the helper with this display name could not be launched,
    /// and why.
    func presentLaunchFailure(helperName: String, error: any Error)
}
