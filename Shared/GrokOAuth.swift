import CryptoKit
import Foundation
import TokenIslandKit

/// Grok CLI OAuth 로그인. xAI 로그인 페이지에서 승인하면 받는 토큰으로 사용량만 읽음.
/// 주소와 값의 출처는 docs/data-sources.md 참고.
enum GrokOAuth {
    /// Grok CLI의 공개 클라이언트 ID (xai-org/grok-build).
    static let clientID = "b1a00492-073a-47ea-816f-4c329264a828"
    /// 승인 뒤 돌아오는 주소. 이 기기에서 서버를 열지 않고 로그인 화면이 이 주소로 가는 요청을 가로챔.
    static let redirectURI = "http://127.0.0.1:56121/callback"
    static let scopes = "openid profile email offline_access grok-cli:access api:access"
    private static let authorizeEndpoint = "https://auth.x.ai/oauth2/authorize"
    private static let tokenEndpoint = "https://auth.x.ai/oauth2/token"

    /// 로그인 한 번에 쓰는 값.
    struct Attempt {
        let url: URL
        let verifier: String
        let state: String
    }

    enum CallbackResult: Equatable {
        case code(String)
        case failed(String)
    }

    static func begin() -> Attempt {
        let verifier = randomToken(bytes: 48)
        let state = randomToken(bytes: 24)
        let challenge = base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
        var components = URLComponents(string: authorizeEndpoint)!
        components.queryItems = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "scope", value: scopes),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "nonce", value: randomToken(bytes: 16)),
            URLQueryItem(name: "referrer", value: "tokenisland"),
        ]
        return Attempt(url: components.url!, verifier: verifier, state: state)
    }

    /// 돌아오는 주소면 결과를 읽음. 다른 주소면 nil.
    static func callback(from address: String, state: String) -> CallbackResult? {
        guard address.hasPrefix(redirectURI), let components = URLComponents(string: address) else { return nil }
        let items = components.queryItems ?? []
        func value(_ name: String) -> String? {
            items.first { $0.name == name }?.value.flatMap { $0.isEmpty ? nil : $0 }
        }
        if let error = value("error") {
            return .failed(value("error_description") ?? error)
        }
        guard let code = value("code") else { return .failed(String(localized: "승인 코드 미수신")) }
        guard value("state") == state else { return .failed(String(localized: "로그인 요청 불일치. 재시도")) }
        return .code(code)
    }

    /// 승인 코드를 토큰으로 바꿈.
    static func exchange(code: String, verifier: String) async throws -> ProviderCredential {
        try await requestToken([
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": redirectURI,
            "client_id": clientID,
            "code_verifier": verifier,
        ], previousRefreshToken: nil)
    }

    /// 만료가 가까운지. 만료 시각을 모르면 갱신하지 않음.
    static func needsRefresh(_ credential: ProviderCredential, now: Date = Date()) -> Bool {
        guard credential.refreshToken?.isEmpty == false, let expiresAt = credential.expiresAt else { return false }
        return expiresAt.timeIntervalSince(now) < 120
    }

    /// 토큰을 갱신함. xAI는 갱신 토큰을 한 번만 쓰게 하므로 같은 토큰의 요청은 하나로 묶음.
    static func refresh(_ credential: ProviderCredential) async throws -> ProviderCredential {
        guard let refreshToken = credential.refreshToken, !refreshToken.isEmpty else { throw UsageError.notSignedIn }
        var renewed = try await Refresher.shared.refresh(refreshToken)
        // 토큰만 바뀜. 무료 계정 조회에 쓰는 grok.com 세션은 그대로 둠.
        renewed.cookie = credential.cookie
        renewed.userAgent = credential.userAgent
        return renewed
    }

    private actor Refresher {
        static let shared = Refresher()
        private var tasks: [String: Task<ProviderCredential, Error>] = [:]

        func refresh(_ refreshToken: String) async throws -> ProviderCredential {
            if let task = tasks[refreshToken] { return try await task.value }
            let task = Task {
                try await GrokOAuth.requestToken([
                    "grant_type": "refresh_token",
                    "refresh_token": refreshToken,
                    "client_id": GrokOAuth.clientID,
                ], previousRefreshToken: refreshToken)
            }
            tasks[refreshToken] = task
            do {
                // 성공한 결과는 남겨 둠. 예전 토큰을 든 요청이 뒤늦게 와도 새 값을 받음.
                return try await task.value
            } catch {
                tasks[refreshToken] = nil
                throw error
            }
        }
    }

    private static func requestToken(_ form: [String: String], previousRefreshToken: String?) async throws -> ProviderCredential {
        var request = URLRequest(url: URL(string: tokenEndpoint)!)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = Data(form.map { "\(encode($0.key))=\(encode($0.value))" }.joined(separator: "&").utf8)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw UsageError.unexpectedResponse }
        guard (200..<300).contains(http.statusCode) else {
            // 400, 401은 승인 코드나 갱신 토큰이 더는 유효하지 않다는 뜻.
            if http.statusCode == 400 || http.statusCode == 401 { throw UsageError.notSignedIn }
            throw UsageError.http(status: http.statusCode)
        }
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let access = root["access_token"] as? String, !access.isEmpty else {
            throw UsageError.unexpectedResponse
        }
        let refresh = (root["refresh_token"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? previousRefreshToken
        let lifetime = (root["expires_in"] as? NSNumber)?.doubleValue
        return ProviderCredential(
            cookie: nil, token: access, userAgent: nil,
            refreshToken: refresh, expiresAt: lifetime.map { Date().addingTimeInterval($0) }
        )
    }

    private static func randomToken(bytes count: Int) -> String {
        var bytes = [UInt8](repeating: 0, count: count)
        _ = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        return base64URL(Data(bytes))
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func encode(_ text: String) -> String {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return text.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
    }

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }()
}
