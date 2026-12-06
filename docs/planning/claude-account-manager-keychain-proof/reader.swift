// Keychain proof, reader side. A separate source from writer.swift so the two
// binaries are built (and signed) independently. Reads the scratch item back
// from the DATA-PROTECTION keychain under an explicit access group, or
// deletes it. Scratch service only.
//
// usage: reader read <access-group>
//        reader delete <access-group>
import Foundation
import Security

let scratchService = "claude-accounts-keychain-proof"
let scratchAccount = "proof"

func describe(_ status: OSStatus) -> String {
    (SecCopyErrorMessageString(status, nil) as String?) ?? "?"
}

func query(group: String) -> [String: Any] {
    [
        kSecClass as String: kSecClassGenericPassword,
        kSecUseDataProtectionKeychain as String: true,
        kSecAttrAccessGroup as String: group,
        kSecAttrService as String: scratchService,
        kSecAttrAccount as String: scratchAccount,
    ]
}

let argv = CommandLine.arguments
guard argv.count == 3, ["read", "delete"].contains(argv[1]) else {
    print("usage: reader read|delete <access-group>")
    exit(2)
}
let mode = argv[1]
let group = argv[2]

switch mode {
case "read":
    var q = query(group: group)
    q[kSecReturnData as String] = true
    q[kSecReturnAttributes as String] = true
    q[kSecMatchLimit as String] = kSecMatchLimitOne
    var result: CFTypeRef?
    let status = SecItemCopyMatching(q as CFDictionary, &result)
    print("reader: SecItemCopyMatching status=\(status) (\(describe(status)))")
    if status == errSecSuccess, let dict = result as? [String: Any] {
        let data = dict[kSecValueData as String] as? Data ?? Data()
        let agrp = dict[kSecAttrAccessGroup as String] as? String ?? "?"
        print("reader: value=\(String(decoding: data, as: UTF8.self)) agrp=\(agrp)")
        exit(0)
    }
    exit(status == errSecItemNotFound ? 3 : 1)
default:
    let status = SecItemDelete(query(group: group) as CFDictionary)
    print("reader: SecItemDelete status=\(status) (\(describe(status)))")
    exit(status == errSecSuccess || status == errSecItemNotFound ? 0 : 1)
}
