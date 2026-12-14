import Foundation
import TokenIslandKit

/// 서비스 연결에 쓰는 값. 기기 Keychain에만 둠 (앱과 위젯 공유).
struct ProviderCredential: Codable, Equatable {
    /// 웹 로그인으로 얻은 Cookie 헤더 값.
    var cookie: String?
    /// 직접 입력한 API 키, 또는 OAuth 접근 토큰.
    var token: String?
    /// 로그인할 때 쓴 브라우저 표시. 조회 요청에도 같은 값을 씀.
    var userAgent: String?
    /// OAuth 갱신 토큰. `token`이 만료되면 새 토큰을 받는 데 씀.
    var refreshToken: String? = nil
    /// `token`의 만료 시각.
    var expiresAt: Date? = nil
}

enum CredentialStore {
    private static let legacyClaudeKey = ClaudeUsageProvider.keychainKey

    /// Keychain 키. 서비스의 첫 계정은 예전 키(`cred.claude`)와 같음.
    private static func key(_ account: String) -> String { "cred.\(account)" }

    static func load(_ provider: Provider) -> ProviderCredential? {
        load(account: Account.primaryID(provider))
    }

    static func load(account: String) -> ProviderCredential? {
        guard let text = Keychain.get(key(account)), let data = text.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(ProviderCredential.self, from: data)
    }

    @discardableResult
    static func save(_ credential: ProviderCredential, for provider: Provider) -> Bool {
        save(credential, account: Account.primaryID(provider))
    }

    @discardableResult
    static func save(_ credential: ProviderCredential, account: String) -> Bool {
        guard let data = try? JSONEncoder().encode(credential), let text = String(data: data, encoding: .utf8) else {
            return false
        }
        return Keychain.set(text, for: key(account))
    }

    static func delete(account: String) {
        Keychain.delete(key(account))
        if account == Account.primaryID(.claude) { Keychain.delete(legacyClaudeKey) }
    }

    /// 위젯도 읽을 수 있게 계정 로그인 값을 공유 그룹으로 옮김. 1.0.1까지는 앱 전용으로 저장했음.
    static func shareWithWidgets(accounts: [String]) {
        for account in accounts { Keychain.moveToSharedGroup(key(account)) }
    }

    /// 0.2.0까지 쓰던 Claude 저장 값을 새 형식으로 옮김.
    static func migrateLegacyClaude() {
        guard let sessionKey = Keychain.get(legacyClaudeKey) else { return }
        if load(.claude) == nil {
            save(ProviderCredential(cookie: "sessionKey=\(sessionKey)", token: nil, userAgent: nil), for: .claude)
        }
        Keychain.delete(legacyClaudeKey)
    }
}

enum CookieHeader {
    /// 쿠키가 이 호스트로 가는 요청에 붙는지 확인.
    static func matches(_ cookie: HTTPCookie, host: String) -> Bool {
        var domain = cookie.domain.lowercased()
        if domain.hasPrefix(".") { domain.removeFirst() }
        let host = host.lowercased()
        return !domain.isEmpty && (host == domain || host.hasSuffix("." + domain))
    }

    /// Cookie 헤더 값을 만듦. 헤더를 깨는 문자가 든 쿠키는 뺌.
    static func make(_ cookies: [HTTPCookie]) -> String {
        cookies
            .filter { isSafe($0.name) && isSafe($0.value) && !$0.name.isEmpty && !$0.value.isEmpty }
            .map { "\($0.name)=\($0.value)" }
            .joined(separator: "; ")
    }

    /// 사용자가 붙여 넣은 값을 Cookie 헤더 값으로 다듬음. 쓸 수 없으면 nil.
    static func clean(_ text: String) -> String? {
        var value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.lowercased().hasPrefix("cookie:") {
            value = String(value.dropFirst(7)).trimmingCharacters(in: .whitespaces)
        }
        guard !value.isEmpty, value.unicodeScalars.allSatisfy({ $0.isASCII && $0.value >= 0x20 && $0.value != 0x7F }) else {
            return nil
        }
        return value
    }

    static func value(named name: String, in header: String) -> String? {
        for part in header.split(separator: ";") {
            let pair = part.split(separator: "=", maxSplits: 1)
            guard pair.count == 2, pair[0].trimmingCharacters(in: .whitespaces) == name else { continue }
            let value = pair[1].trimmingCharacters(in: .whitespaces)
            return value.isEmpty ? nil : value
        }
        return nil
    }

    private static func isSafe(_ text: String) -> Bool {
        text.unicodeScalars.allSatisfy { $0.isASCII && $0.value > 0x20 && $0.value != 0x7F && $0 != ";" && $0 != "," }
    }
}
