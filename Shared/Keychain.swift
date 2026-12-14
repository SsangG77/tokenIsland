import Foundation
import Security

/// 로그인 세션 값을 기기 Keychain에 보관. 다른 기기로 옮겨지지 않음.
/// 앱과 위젯이 함께 읽도록 App Group을 Keychain 공유 그룹으로 씀. 위젯은 앱을 닫아 둔 동안 이 값으로 사용량을 조회함.
enum Keychain {
    private static let service = "com.ssangg77.tokenisland"
    /// App Group 이름. App Group은 같은 팀 앱끼리 Keychain 공유 그룹으로도 쓸 수 있음.
    static let sharedGroup = "group.com.ssangg77.tokenisland"

    @discardableResult
    static func set(_ value: String, for key: String) -> Bool {
        delete(key)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecValueData as String: Data(value.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        var shared = query
        shared[kSecAttrAccessGroup as String] = sharedGroup
        let status = SecItemAdd(shared as CFDictionary, nil)
        if status == errSecMissingEntitlement {
            // 서명 없는 빌드(시뮬레이터 테스트 등)는 공유 그룹 권한이 없음. 앱 전용으로 저장함.
            return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
        }
        return status == errSecSuccess
    }

    /// 공유 그룹이 아닌 곳(예전 버전)에 저장된 값을 공유 그룹으로 옮김. 앱에서만 호출.
    static func moveToSharedGroup(_ key: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecAttrAccessGroup as String: sharedGroup,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        guard SecItemCopyMatching(query as CFDictionary, nil) == errSecItemNotFound,
              let value = get(key) else { return }
        set(value, for: key)
    }

    static func get(_ key: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func delete(_ key: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
        ]
        SecItemDelete(query as CFDictionary)
    }
}
