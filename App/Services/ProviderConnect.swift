import Foundation
import TokenIslandKit

/// 웹 로그인으로 연결하는 서비스의 설정.
struct WebLogin {
    /// 로그인 시작 주소.
    let start: String
    /// 사용량을 조회하는 호스트. 이 호스트로 가는 쿠키만 저장함.
    let host: String
    /// 로그인이 끝났는지 알려 주는 쿠키 이름(앞부분 일치). 비어 있으면 "완료" 버튼으로만 연결함.
    let sessionCookies: [String]
    /// 저장할 쿠키 이름. nil이면 호스트에 해당하는 쿠키 전부.
    var keepOnly: [String]? = nil
}

enum ConnectMethod {
    case web(WebLogin)
    /// API 키를 직접 입력. `help`는 키를 받는 위치 안내.
    case apiKey(help: String)
    /// Grok CLI OAuth. xAI 로그인 페이지에서 승인하고 토큰을 받음.
    case grokOAuth
}

extension Provider {
    var connectMethod: ConnectMethod {
        switch self {
        case .claude:
            .web(WebLogin(start: "https://claude.ai/login", host: "claude.ai", sessionCookies: ["sessionKey"], keepOnly: ["sessionKey"]))
        case .chatgpt:
            .web(WebLogin(start: "https://chatgpt.com/auth/login", host: "chatgpt.com", sessionCookies: ["__Secure-next-auth.session-token"]))
        case .gemini:
            .web(WebLogin(
                start: "https://accounts.google.com/ServiceLogin?continue=https%3A%2F%2Fgemini.google.com%2Fusage",
                host: "gemini.google.com", sessionCookies: ["__Secure-1PSID"]
            ))
        case .perplexity:
            .web(WebLogin(
                start: "https://www.perplexity.ai/", host: "www.perplexity.ai",
                sessionCookies: ["__Secure-authjs.session-token", "authjs.session-token", "__Secure-next-auth.session-token", "next-auth.session-token"]
            ))
        case .grok:
            .grokOAuth
        case .copilot:
            .web(WebLogin(
                start: "https://github.com/login?return_to=https%3A%2F%2Fgithub.com%2Fcopilot",
                host: "github.com", sessionCookies: ["user_session"]
            ))
        case .elevenlabs:
            .apiKey(help: String(localized: "elevenlabs.io 로그인 후 Developers, API Keys에서 키 생성. 권한은 User의 Read만 활성화"))
        case .manus:
            .web(WebLogin(start: "https://manus.im/login", host: "manus.im", sessionCookies: ["session_id"]))
        case .cursor:
            .web(WebLogin(start: "https://cursor.com/dashboard", host: "cursor.com", sessionCookies: ["WorkosCursorSessionToken"]))
        case .t3chat:
            .web(WebLogin(start: "https://t3.chat/", host: "t3.chat", sessionCookies: []))
        }
    }

    /// 연결 전 설정 화면에 보여 줄 안내.
    var connectHint: String {
        switch self {
        case .claude: String(localized: "Pro, Max · 듀엣 사용량 포함")
        case .chatgpt: String(localized: "ChatGPT Plus, Pro 계정")
        case .gemini: "Google AI Pro, Ultra"
        case .perplexity: String(localized: "Pro, Max 크레딧")
        case .grok: "SuperGrok, X Premium+"
        case .copilot: String(localized: "GitHub 로그인")
        case .elevenlabs: String(localized: "API 키 입력")
        case .manus: String(localized: "크레딧")
        case .cursor: "Pro, Ultra"
        case .t3chat: "Pro"
        }
    }
}
