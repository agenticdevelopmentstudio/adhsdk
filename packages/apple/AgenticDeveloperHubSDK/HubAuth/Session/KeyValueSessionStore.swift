import AgenticDeveloperHubAuth
import Foundation

/// A hub session kept as three string items in a store the caller supplies,
/// named as `KeychainSessionStore` names them (`<prefix>.token`,
/// `<prefix>.token.kind`, `<prefix>.refresh`): for a session kept somewhere
/// other than this app's own Keychain items, such as the shared secure
/// location of an application suite, where one sign-in serves every app.
///
/// Stateless: every call reads or writes the store, so two instances over
/// one store see one session.
public struct KeyValueSessionStore: SessionStore {

    /// Reads, writes and deletes one item by name. Called from any thread.
    public struct Items: Sendable {
        public let get: @Sendable (String) -> String?
        public let set: @Sendable (String, String) -> Void
        public let delete: @Sendable (String) -> Void

        public init(
            get: @escaping @Sendable (String) -> String?,
            set: @escaping @Sendable (String, String) -> Void,
            delete: @escaping @Sendable (String) -> Void
        ) {
            self.get = get
            self.set = set
            self.delete = delete
        }
    }

    private let items: Items
    let tokenKey: String
    let kindKey: String
    let refreshKey: String

    public init(items: Items, keyPrefix: String = "adh.api") {
        self.items = items
        tokenKey = "\(keyPrefix).token"
        kindKey = "\(keyPrefix).token.kind"
        refreshKey = "\(keyPrefix).refresh"
    }

    /// Every item this store reads or writes, and exactly the ones `clear()`
    /// deletes.
    public var accountKeys: [String] { [tokenKey, kindKey, refreshKey] }

    public func currentSession() -> HubSession? {
        guard let token = items.get(tokenKey) else { return nil }
        let kind = items.get(kindKey).flatMap(Credentials.Kind.init(rawValue:)) ?? .jwt
        return HubSession(credentials: Credentials(token: token, kind: kind), refreshToken: items.get(refreshKey))
    }

    public func save(_ session: HubSession) {
        items.set(session.credentials.token, tokenKey)
        items.set(session.credentials.kind.rawValue, kindKey)
        if let refreshToken = session.refreshToken {
            items.set(refreshToken, refreshKey)
        } else {
            items.delete(refreshKey)
        }
    }

    public func clear() {
        accountKeys.forEach(items.delete)
    }
}
