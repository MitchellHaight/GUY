import Foundation
import Security

enum Keychain {
    private static func q(_ k: String) -> [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "local.guy", kSecAttrAccount as String: k] }
    static func get(_ k: String) -> String? {
        var x = q(k), r: CFTypeRef?; x[kSecReturnData as String] = true
        return SecItemCopyMatching(x as CFDictionary, &r) == errSecSuccess ? (r as? Data).map { String(decoding: $0, as: UTF8.self) } : nil
    }
    @discardableResult static func set(_ k: String, _ v: String?) -> Bool {
        SecItemDelete(q(k) as CFDictionary)
        guard let v, !v.isEmpty else { return true }
        var x = q(k); x[kSecValueData as String] = Data(v.utf8); x[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(x as CFDictionary, nil) == errSecSuccess
    }
}
