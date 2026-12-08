import AppKit
import AgenticDeveloperHubSDKCore
import AgenticDeveloperHubSDKDatabase

/// One notation for Cocoa Scripting: `notation id "…"` of the application.
/// Read on each access from the feature's snapshot, which follows the store's
/// changes (Cocoa Scripting asks synchronously; the store answers
/// asynchronously); `content` is writable and saves through the store.
@MainActor
@objc(ScriptableNotation)
public final class ScriptableNotation: NSObject {

    public let notationID: UUID
    private let store: any NotationsStoring
    private let lookup: @MainActor (UUID) -> Notation?
    private let contentWritten: @MainActor (UUID, String) -> Void

    /// - Parameters:
    ///   - lookup: The notation as last read, or `nil` once gone.
    ///   - contentWritten: Told of a script's write before it is saved, so
    ///     what `lookup` answers can show it at once: a script that sets the
    ///     content and reads it back must get what it set.
    public init(
        notationID: UUID,
        store: any NotationsStoring,
        lookup: @escaping @MainActor (UUID) -> Notation?,
        contentWritten: @escaping @MainActor (UUID, String) -> Void = { _, _ in },
        whenStored: @escaping @MainActor (UUID) async -> ScriptingError? = { _ in nil }
    ) {
        self.notationID = notationID
        self.store = store
        self.lookup = lookup
        self.contentWritten = contentWritten
        self.storedHook = whenStored
        super.init()
    }

    private let storedHook: @MainActor (UUID) async -> ScriptingError?

    private var notation: Notation? { lookup(notationID) }

    @objc var uniqueID: String { notationID.uuidString }
    @objc var projectName: String { notation?.projectName ?? "" }
    @objc var projectPath: String { notation?.projectPath ?? "" }
    @objc var branch: String { notation?.branch ?? "" }
    @objc var notationState: String { notation?.state.rawValue ?? "" }
    @objc var createdAt: Date? { notation?.createdAt }
    @objc var modifiedAt: Date? { notation?.modifiedAt }
    @objc var archivedAt: Date? { notation?.archivedAt }

    @objc var content: String {
        get { notation?.content ?? "" }
        set {
            let store = store, id = notationID
            contentWritten(id, newValue)
            NotationsSaveQueue.shared.enqueue { _ = try? await store.updateContent(id: id, content: newValue) }
        }
    }

    public override nonisolated var objectSpecifier: NSScriptObjectSpecifier? {
        applicationElementSpecifier(key: "notations") { self.uniqueID }
    }
}

/// `archive notation "<id>"`: archives an active notation now, without
/// waiting for its branch to merge.
@objc(ArchiveNotationCommand)
public final class ArchiveNotationCommand: MainActorScriptCommand, @unchecked Sendable {
    public override func performMain() -> Any? {
        guard let (feature, id) = resolve() else { return nil }
        let store = feature.store
        runQueued(feature: feature, id: id) { id in
            do {
                guard try await store.archive(id: id, at: Date()) else {
                    return "No active notation has id \(id.uuidString)."
                }
                return nil
            } catch {
                return error.localizedDescription
            }
        }
        return nil
    }
}

/// `delete notation "<id>"`: deletes an archived notation. An active one is
/// refused, as the Notations window refuses it.
///
/// AppleScript compiles a bare `delete notation id "<id>"` (no parentheses)
/// to this command rather than the Standard Suite's `delete`, with the
/// notation's specifier as the direct parameter. A notation named as an
/// object therefore gets the Standard Suite's meaning, as `delete (notation
/// id "<id>")` does: archived if active, then deleted. Only text keeps the
/// archived-only meaning saved scripts were written against.
@objc(DeleteNotationCommand)
public final class DeleteNotationCommand: MainActorScriptCommand, @unchecked Sendable {
    public override func performMain() -> Any? {
        if let feature = NSApp.scriptingHost?.feature(NotationsFeature.self),
           let named = Self.notations(named: directParameter ?? receiversSpecifier, in: feature) {
            guard !named.isEmpty else {
                fail("No such notation.")
                return nil
            }
            for notation in named { feature.deleteScriptedNotation(notation.notationID) }
            return nil
        }
        guard let (feature, id) = resolve() else { return nil }
        let store = feature.store
        runQueued(feature: feature, id: id) { id in
            do {
                guard try await store.deleteArchived(id: id) else {
                    return "No archived notation has id \(id.uuidString)."
                }
                return nil
            } catch {
                return error.localizedDescription
            }
        }
        return nil
    }

    /// The notations a direct parameter names as objects, or `nil` when it
    /// is not an object (text, the id of an archived notation). A
    /// specifier no notation answers is an empty list.
    @MainActor
    static func notations(named parameter: Any?, in feature: NotationsFeature) -> [ScriptableNotation]? {
        switch parameter {
        case let notation as ScriptableNotation:
            return [notation]
        case let specifier as NSScriptObjectSpecifier:
            switch specifier.objectsByEvaluatingSpecifier {
            case let notation as ScriptableNotation:
                return [notation]
            case let list as [Any]:
                return list.compactMap { $0 as? ScriptableNotation }
            default:
                guard let unique = specifier as? NSUniqueIDSpecifier,
                      let raw = unique.uniqueID as? String,
                      let notation = feature.scriptableNotation(
                        uniqueID: raw.trimmingCharacters(in: .whitespacesAndNewlines))
                else { return [] }
                return [notation]
            }
        default:
            return nil
        }
    }
}

/// `show notations`: opens the Notations window.
@objc(ShowNotationsCommand)
public final class ShowNotationsCommand: MainActorScriptCommand, @unchecked Sendable {
    public override func performMain() -> Any? {
        guard let feature = NSApp.scriptingHost?.feature(NotationsFeature.self) else {
            scriptErrorNumber = errOSACantAssign
            scriptErrorString = "Notations are not available."
            return nil
        }
        feature.showWindow()
        return nil
    }
}

extension MainActorScriptCommand {
    /// The feature and the notation id named by the direct parameter, which
    /// is either the id's text or a `notation` specifier.
    @MainActor
    fileprivate func resolve() -> (NotationsFeature, UUID)? {
        guard let feature = NSApp.scriptingHost?.feature(NotationsFeature.self) else {
            fail("Notations are not available.")
            return nil
        }
        let raw: String?
        if let text = directParameter as? String {
            raw = text
        } else if let notation = directParameter as? ScriptableNotation {
            raw = notation.uniqueID
        } else if let specifier = directParameter as? NSUniqueIDSpecifier {
            raw = specifier.uniqueID as? String
        } else {
            raw = nil
        }
        guard let raw, let id = UUID(uuidString: raw.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            fail("A notation id is required.")
            return nil
        }
        return (feature, id)
    }

    /// Suspends the script while `body` runs against the store, then
    /// resumes it, failing with the message `body` answers, if any. Cocoa
    /// Scripting waits for the result without blocking the main thread.
    ///
    /// `body` runs on the notations' save queue, after every write a script
    /// queued before it, and is given the id the store knows the notation
    /// by: for one `make` answered, the row its save wrote, so the id `make`
    /// returned works here as it does everywhere else.
    @MainActor
    fileprivate func runQueued(
        feature: NotationsFeature, id: UUID, _ body: @escaping @Sendable (UUID) async -> String?
    ) {
        suspendExecution()
        Task { @MainActor in
            let message: String? = await withCheckedContinuation { continuation in
                NotationsSaveQueue.shared.enqueue {
                    let target = await MainActor.run { feature.storedID(forScripted: id) }
                    continuation.resume(returning: await body(target))
                }
            }
            if let message { self.fail(message) }
            self.resumeExecution(withResult: nil)
        }
    }

    @MainActor
    fileprivate func fail(_ message: String) {
        scriptErrorNumber = errOSACantAssign
        scriptErrorString = message
    }
}

extension ScriptableNotation: ScriptPendingElement {
    /// A made notation answers its `make` only once the store has written
    /// it, or with why it could not.
    public func whenStored() async -> ScriptingError? { await storedHook(notationID) }
}
