import Foundation
import Security
import AgenticDeveloperHubSDKCore

/// A fake `SecItemCopyMatching`: answers every query with `status`, and with
/// `value` as the item's data on success. Counts its calls.
final class FakeItemCopier: @unchecked Sendable {
    private let lock = NSLock()
    private var storedStatus: OSStatus
    private let value: String?
    private var storedCopies = 0

    init(status: OSStatus, value: String? = nil) {
        self.storedStatus = status
        self.value = value
    }

    var status: OSStatus {
        get { lock.withLock { storedStatus } }
        set { lock.withLock { storedStatus = newValue } }
    }

    var copies: Int { lock.withLock { storedCopies } }

    var copier: KeychainHelper.ItemCopier {
        { [self] _, result in
            let status = lock.withLock { () -> OSStatus in
                storedCopies += 1
                return storedStatus
            }
            if status == errSecSuccess, let value {
                result?.pointee = Data(value.utf8) as CFData
            }
            return status
        }
    }
}
