import Foundation
import TokenIslandKit

struct ProviderResult: Sendable {
    var snapshot: UsageSnapshot
    /// 사용량 응답 원문. 필드 확인용.
    var raw: Data
}

/// 응답은 받았지만 해석하지 못함. 원문을 같이 넘김.
struct FetchFailure: Error {
    let underlying: Error
    let raw: Data
}

enum WebIdentity {
    /// 앱 안 웹 화면의 기본 표시 뒤에 붙이는 Safari 표시. 기기의 실제 OS 버전을 씀.
    static let safariSuffix: String = {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return "Version/\(version.majorVersion).\(version.minorVersion) Mobile/15E148 Safari/604.1"
    }()

    /// 웹 화면에서 표시를 읽지 못했을 때 쓰는 값.
    static let userAgent: String = {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return "Mozilla/5.0 (iPhone; CPU iPhone OS \(version.majorVersion)_\(version.minorVersion) like Mac OS X) "
            + "AppleWebKit/605.1.15 (KHTML, like Gecko) \(safariSuffix)"
    }()
}

/// 서비스별 사용량 조회. 경로와 형식은 docs/data-sources.md 참고.
enum ProviderFetcher {
    /// `onCredentialChange`는 조회 중 토큰을 갱신했을 때 새 값을 저장하라고 부름.
    /// `allowsRefresh`가 false면 토큰을 갱신하지 않음(위젯). 갱신 토큰은 한 번만 쓸 수 있어 앱과 위젯이 동시에 갱신하면 로그인이 끊길 수 있음.
    static func fetch(
        _ provider: Provider, credential: ProviderCredential, allowsRefresh: Bool = true,
        onCredentialChange: @Sendable (ProviderCredential) -> Void = { _ in }
    ) async throws -> ProviderResult {
        let agent = credential.userAgent ?? WebIdentity.userAgent
        switch provider {
        case .claude:
            guard let raw = CookieHeader.value(named: "sessionKey", in: credential.cookie ?? ""),
                  let sessionKey = ClaudeUsageProvider.sanitize(raw) else { throw UsageError.notSignedIn }
            let result = try await ClaudeUsageProvider(sessionKey: sessionKey).fetch()
            return ProviderResult(snapshot: result.snapshot, raw: result.rawUsage)

        case .chatgpt:
            let cookie = try cookieHeader(credential)
            let base = ["Cookie": cookie, "User-Agent": agent, "Accept": "application/json"]
            let session = try await send("https://chatgpt.com/api/auth/session", headers: base)
            guard let token = ChatGPTUsageParser.accessToken(session) else { throw UsageError.notSignedIn }
            var headers = base
            headers["Authorization"] = "Bearer \(token)"
            let raw = try await send("https://chatgpt.com/backend-api/wham/usage", headers: headers)
            return try parsed(raw) { try ChatGPTUsageParser.parseUsage($0) }

        case .gemini:
            let signature = "2/5lDNmBrHIZkSoin7wYb4bP/STTnKMgWgTsrorauoKeg="
            let variables = #"{"includeUsageLimits":true,"g1Request":{"entrypoints":["GEMINI_USAGE_SETTINGS_UPGRADE_BANNER","GEMINI_USAGE_SETTINGS_AI_CREDITS_UPSELL_CARD","GEMINI_USAGE_SETTINGS_UPGRADE_AND_CREDITS_BANNER"]},"workspaceRequest":{"recommendationsForSurfaceRequests":[{"recommendationSurface":{"rpOnramp":"GEMINI_CHAT_USAGE_LIMITS_UPSELL","version":"1"},"maxRecommendationCount":1}]}}"#
            let url = "https://gemini.google.com/_/BardChatUi/graphql/schemas/GEMINI_WEB_GRAPHQL/executeQuery"
                + "?query_signature=\(encode(signature))&variables=\(encode(variables))"
            let raw = try await send(url, headers: [
                "Cookie": try cookieHeader(credential), "User-Agent": agent,
                "Accept": "application/json", "Referer": "https://gemini.google.com/usage",
            ])
            return try parsed(raw) { try GeminiUsageParser.parseUsage($0) }

        case .perplexity:
            let raw = try await send("https://www.perplexity.ai/rest/billing/credits?version=2.18&source=default", headers: [
                "Cookie": try cookieHeader(credential), "User-Agent": agent, "Accept": "application/json",
                "Origin": "https://www.perplexity.ai", "Referer": "https://www.perplexity.ai/account/usage",
            ])
            try rejectHTML(raw)
            return try parsed(raw) { try PerplexityUsageParser.parseUsage($0) }

        case .grok:
            var current = credential
            guard current.token?.isEmpty == false else { throw UsageError.notSignedIn }
            var didRefresh = false
            if GrokOAuth.needsRefresh(current) {
                guard allowsRefresh else { throw UsageError.notSignedIn }
                current = try await GrokOAuth.refresh(current)
                onCredentialChange(current)
                didRefresh = true
            }
            let raw: Data
            do {
                raw = try await grokCredits(current)
            } catch UsageError.notSignedIn where allowsRefresh && !didRefresh && current.refreshToken?.isEmpty == false {
                // 만료 시각보다 먼저 토큰이 끊긴 경우. 한 번만 갱신하고 다시 시도함.
                current = try await GrokOAuth.refresh(current)
                onCredentialChange(current)
                raw = try await grokCredits(current)
            }
            // 요금제 이름은 선택 값. 실패해도 사용량은 보여 줌.
            let settings = try? await send("https://cli-chat-proxy.grok.com/v1/settings", headers: grokHeaders(current), timeout: 5)
            let plan = settings.flatMap { GrokUsageParser.planName(settings: $0) }
            let bearer = ["Authorization": "Bearer \(current.token ?? "")", "Accept": "application/json", "Content-Type": "application/json", "Origin": "https://grok.com"]
            // 요청 수 한도. 토큰으로 먼저 읽고, 안 되면 로그인 때 받은 grok.com 세션으로 웹 화면에서 읽음.
            let active = current
            func grokRateLimits() async -> ProviderResult? {
                for model in ["grok-3", "grok-4"] {
                    let body = try? JSONSerialization.data(withJSONObject: ["requestKind": "DEFAULT", "modelName": model])
                    if let limits = try? await send("https://grok.com/rest/rate-limits", method: "POST", headers: bearer, body: body, timeout: 8),
                       let result = try? parsed(limits, { try GrokUsageParser.parseRateLimits($0, plan: plan) }) {
                        return result
                    }
                }
                // 웹 화면(WKWebView) 조회는 앱에서만. 위젯은 메모리와 시간이 모자람.
                if !isExtension, let cookie = active.cookie.flatMap(CookieHeader.clean),
                   let limits = try? await GrokWebLimits.fetch(cookie: cookie, userAgent: active.userAgent),
                   let result = try? parsed(limits, { try GrokUsageParser.parseRateLimits($0, plan: plan) }) {
                    return result
                }
                return nil
            }
            do {
                let credits = try parsed(raw) { try GrokUsageParser.parseCredits($0, plan: plan, zeroWhenMissing: false) }
                // 무료 계정은 크레딧 응답이 주간 0%로 옴 (2026-12-14 실제 무료 계정 응답). 실제로 줄어드는 값은 하루 요청 수라서 그 값을 먼저 보여 줌.
                if credits.snapshot.session?.usedFraction == 0, let settings, GrokUsageParser.isFreeTier(settings: settings),
                   let limits = await grokRateLimits() {
                    return limits
                }
                return credits
            } catch let failure as FetchFailure where (failure.underlying as? UsageError) == .noQuota {
                // 크레딧 형식에 사용률이 없으면 예전 결제 응답을 시도함.
                if let legacy = try? await send("https://cli-chat-proxy.grok.com/v1/billing", headers: grokHeaders(current)),
                   let result = try? parsed(legacy, { try GrokUsageParser.parseLegacy($0, plan: plan) }) {
                    return result
                }
                // grok.com은 같은 토큰을 Bearer로 받음 (쿠키와 브라우저 키 증명 없이). 웹 크레딧, 그다음 요청 수 한도를 읽음.
                if let web = try? await send("https://grok.com/rest/grok/credits", headers: bearer, timeout: 8),
                   let result = try? parsed(web, { try GrokUsageParser.parseCredits($0, plan: plan, zeroWhenMissing: false) }) {
                    return result
                }
                // 같은 크레딧의 gRPC-web 주소. 본문은 `exclude_legacy_monthly_usage: false` 한 필드.
                let grpc = ["Authorization": "Bearer \(current.token ?? "")", "Accept": "*/*", "Content-Type": "application/grpc-web+proto", "x-grpc-web": "1", "x-user-agent": "connect-es/2.1.1", "Origin": "https://grok.com", "Referer": "https://grok.com/?_s=usage"]
                if let proto = try? await send("https://grok.com/grok_api_v2.GrokBuildBilling/GetGrokCreditsConfig", method: "POST", headers: grpc, body: Data([0, 0, 0, 0, 2, 8, 0]), timeout: 8),
                   let result = try? parsed(proto, { try GrokUsageParser.parseCreditsProto($0, plan: plan) }) {
                    return result
                }
                if let limits = await grokRateLimits() { return limits }
                // 그것도 없으면 진행 중인 주기를 0%로 봄.
                return try parsed(raw) { try GrokUsageParser.parseCredits($0, plan: plan) }
            }

        case .copilot:
            let raw = try await send("https://github.com/github-copilot/chat/entitlement", headers: [
                "Cookie": try cookieHeader(credential), "User-Agent": agent, "Accept": "application/json",
                "X-Requested-With": "XMLHttpRequest", "GitHub-Verified-Fetch": "true",
                "Referer": "https://github.com/copilot",
            ])
            try rejectHTML(raw)
            return try parsed(raw) { try CopilotUsageParser.parseUsage($0) }

        case .elevenlabs:
            guard let key = credential.token, !key.isEmpty else { throw UsageError.notSignedIn }
            let raw = try await send("https://api.elevenlabs.io/v1/user/subscription", headers: [
                "xi-api-key": key, "Accept": "application/json",
            ])
            return try parsed(raw) { try ElevenLabsUsageParser.parseUsage($0) }

        case .manus:
            guard let token = CookieHeader.value(named: "session_id", in: try cookieHeader(credential)) else {
                throw UsageError.notSignedIn
            }
            let raw = try await send("https://api.manus.im/user.v1.UserService/GetAvailableCredits", method: "POST", headers: [
                "Authorization": "Bearer \(token)", "User-Agent": agent, "Accept": "application/json",
                "Content-Type": "application/json", "Connect-Protocol-Version": "1",
                "Origin": "https://manus.im", "Referer": "https://manus.im/",
            ], body: Data("{}".utf8))
            return try parsed(raw) { try ManusUsageParser.parseUsage($0) }

        case .cursor:
            let raw = try await send("https://cursor.com/api/usage-summary", headers: [
                "Cookie": try cookieHeader(credential), "User-Agent": agent, "Accept": "application/json",
            ])
            try rejectHTML(raw)
            return try parsed(raw) { try CursorUsageParser.parseUsage($0) }

        case .t3chat:
            let input = #"{"0":{"json":{"sessionId":null},"meta":{"values":{"sessionId":["undefined"]}}}}"#
            let raw = try await send("https://t3.chat/api/trpc/getCustomerData?batch=1&input=\(encode(input))", headers: [
                "Cookie": try cookieHeader(credential), "User-Agent": agent, "Accept": "*/*",
                "Referer": "https://t3.chat/settings/customization",
                "trpc-accept": "application/jsonl", "x-trpc-source": "web-client", "x-trpc-batch": "true",
            ])
            try rejectHTML(raw)
            return try parsed(raw) { try T3ChatUsageParser.parseUsage($0) }
        }
    }

    /// 위젯 등 확장 프로그램에서 실행 중인지.
    static let isExtension = Bundle.main.bundlePath.hasSuffix(".appex")

    private static func grokHeaders(_ credential: ProviderCredential) -> [String: String] {
        ["Authorization": "Bearer \(credential.token ?? "")", "x-xai-token-auth": "xai-grok-cli", "Accept": "application/json"]
    }

    private static func grokCredits(_ credential: ProviderCredential) async throws -> Data {
        try await send("https://cli-chat-proxy.grok.com/v1/billing?format=credits", headers: grokHeaders(credential))
    }

    private static func parsed(_ raw: Data, _ parse: (Data) throws -> UsageSnapshot) throws -> ProviderResult {
        do {
            return ProviderResult(snapshot: try parse(raw), raw: raw)
        } catch {
            throw FetchFailure(underlying: error, raw: raw)
        }
    }

    private static func cookieHeader(_ credential: ProviderCredential) throws -> String {
        guard let cookie = credential.cookie.flatMap(CookieHeader.clean) else { throw UsageError.notSignedIn }
        return cookie
    }

    /// JSON 대신 웹 화면(HTML)이 오면 로그인 만료로 봄.
    private static func rejectHTML(_ data: Data) throws {
        let head = String(decoding: data.prefix(64), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        if head.hasPrefix("<") { throw UsageError.notSignedIn }
    }

    private static func encode(_ text: String) -> String {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return text.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
    }

    private static func send(_ address: String, method: String = "GET", headers: [String: String], body: Data? = nil, timeout: TimeInterval = 20) async throws -> Data {
        guard let url = URL(string: address) else { throw UsageError.unexpectedResponse }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        request.httpShouldHandleCookies = false
        request.timeoutInterval = timeout
        for (name, value) in headers {
            request.setValue(value, forHTTPHeaderField: name)
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw UsageError.unexpectedResponse }
        switch http.statusCode {
        case 200..<300: return data
        case 401: throw UsageError.notSignedIn
        default: throw UsageError.http(status: http.statusCode)
        }
    }

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }()
}
