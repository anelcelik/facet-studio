import Foundation
import Security

/// Small Codable values in the Keychain. Used for the free-download week, so deleting and
/// reinstalling the app doesn't hand out another free download. Only on this device
/// (ThisDeviceOnly: not synced, not in backups to other devices).
enum Keychain {
  private static let service = "com.anelcelik.FacetStudio"

  static func load<T: Decodable>(_ type: T.Type, account: String) -> T? {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: account,
      kSecReturnData as String: true,
      kSecMatchLimit as String: kSecMatchLimitOne,
    ]
    var out: CFTypeRef?
    guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
    return try? JSONDecoder().decode(T.self, from: data)
  }

  @discardableResult
  static func save<T: Encodable>(_ value: T, account: String) -> Bool {
    guard let data = try? JSONEncoder().encode(value) else { return false }
    let match: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: account,
    ]
    let update: [String: Any] = [kSecValueData as String: data]
    let status = SecItemUpdate(match as CFDictionary, update as CFDictionary)
    if status == errSecSuccess { return true }
    guard status == errSecItemNotFound else { return false }
    var add = match
    add[kSecValueData as String] = data
    add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
  }
}

/// Codable values in UserDefaults (the design, printer, filament price, rating counter).
enum Saved {
  static func load<T: Decodable>(_ type: T.Type, key: String) -> T? {
    guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
    return try? JSONDecoder().decode(T.self, from: data)
  }

  static func save<T: Encodable>(_ value: T, key: String) {
    if let data = try? JSONEncoder().encode(value) { UserDefaults.standard.set(data, forKey: key) }
  }
}
