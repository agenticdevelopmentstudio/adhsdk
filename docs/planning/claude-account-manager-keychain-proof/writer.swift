// Keychain proof, writer side (criterion 1.8 of the Claude account manager
// phase-1 contract). Adds one generic-password item to the DATA-PROTECTION
// keychain under an explicit access group. Scratch service only: it never
// touches "Stenographer Claude Accounts" or Claude Code's own item.
//
// usage: writer <access-group> <marker>
import Foundation
import Security

let service = "claude-accounts-keychain-proof"
let account = "proof"

func message(_ status: OSStatus) -> String {
    (SecCopyErrorMessageString(status, nil) as String?) ?? "?"
}

let args = CommandLine.arguments
guard args.count == 3 else {
    print("usage: writer <access-group> <marker>")
    exit(2)
}
let group = args[1]
let marker = args[2]

let base: [String: Any] = [
    kSecClass as String: kSecClassGenericPassword,
    kSecUseDataProtectionKeychain as String: true,
    kSecAttrAccessGroup as String: group,
    kSecAttrService as String: service,
    kSecAttrAccount as String: account,
]

let leftover = SecItemDelete(base as CFDictionary)
print("writer: delete-leftover status=\(leftover) (\(message(leftover)))")

var add = base
add[kSecValueData as String] = Data(marker.utf8)
add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
let status = SecItemAdd(add as CFDictionary, nil)
print("writer: SecItemAdd status=\(status) (\(message(status)))")
exit(status == errSecSuccess ? 0 : 1)
