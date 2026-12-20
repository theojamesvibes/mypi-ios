import Foundation
import Security

/// Thrown by `KeychainStore` when a write fails. In simulator builds
/// `errSecMissingEntitlement` is the expected path and falls through to the
/// UserDefaults fallback without throwing; everything else (transient first-unlock failure on a
/// real device, duplicate-item conflict, etc.) is surfaced so the caller
/// can retry or tell the user instead of silently losing the secret.
enum KeychainError: LocalizedError {
    case writeFailed(OSStatus)

    var errorDescription: String? {
        switch self {
        case .writeFailed(let status):
            return "Keychain write failed (status \(status))."
        }
    }
}

/// Thin wrapper around the iOS Keychain for storing per-site API keys and
/// certificate fingerprints.
final class KeychainStore: Sendable {
    static let shared = KeychainStore()
    private let service = "net.myssdomain.mypi"

    private init() {}

    // MARK: - API Keys

    func saveAPIKey(_ key: String, for siteID: UUID) throws {
        try save(key, account: "apikey-\(siteID.uuidString)")
    }

    func apiKey(for siteID: UUID) -> String? {
        load(account: "apikey-\(siteID.uuidString)")
    }

    func deleteAPIKey(for siteID: UUID) {
        delete(account: "apikey-\(siteID.uuidString)")
    }

    // MARK: - Cert fingerprints

    func saveCertFingerprint(_ fingerprint: String, for siteID: UUID) throws {
        try save(fingerprint, account: "cert-\(siteID.uuidString)")
    }

    func deleteCertFingerprint(for siteID: UUID) {
        delete(account: "cert-\(siteID.uuidString)")
    }

    // MARK: - Private helpers

    /// On an unsigned simulator build `SecItemAdd` fails with
    /// errSecMissingEntitlement and the value would be lost. Fall back to
    /// UserDefaults **only for that status and only in simulator builds** so
    /// the app stays usable for local testing. The fallback is not compiled
    /// into device builds at all: there every Keychain error is surfaced as a
    /// failure, and a secret can never end up in a plain preferences file.
    private static let defaultsPrefix = "net.myssdomain.mypi.fallback."

    private func save(_ value: String, account: String) throws {
        guard let data = value.data(using: .utf8) else { return }
        delete(account: account)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlocked,
        ]
        let status = SecItemAdd(query as CFDictionary, nil)
        switch status {
        case errSecSuccess:
            return
        #if targetEnvironment(simulator)
        case errSecMissingEntitlement:
            UserDefaults.standard.set(value, forKey: Self.defaultsPrefix + account)
        #endif
        default:
            throw KeychainError.writeFailed(status)
        }
    }

    private func load(account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecSuccess,
           let data = result as? Data,
           let string = String(data: data, encoding: .utf8) {
            return string
        }
        #if targetEnvironment(simulator)
        return UserDefaults.standard.string(forKey: Self.defaultsPrefix + account)
        #else
        return nil
        #endif
    }

    private func delete(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
        UserDefaults.standard.removeObject(forKey: Self.defaultsPrefix + account)
    }
}
