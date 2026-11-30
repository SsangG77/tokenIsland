import Foundation

/// 지원하는 AI 서비스.
public enum Provider: String, Codable, CaseIterable, Sendable, Identifiable {
    case claude, chatgpt, gemini

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .claude: "Claude"
        case .chatgpt: "ChatGPT"
        case .gemini: "Gemini"
        }
    }

    /// 다이나믹 아일랜드에 쓰는 한 글자 표시.
    public var initial: String {
        switch self {
        case .claude: "C"
        case .chatgpt: "O"
        case .gemini: "G"
        }
    }
}

/// 한도 종류. 세션은 5시간 창, 주간은 7일 창.
public enum LimitKind: String, Codable, CaseIterable, Sendable {
    case session, weekly

    public var shortTag: String {
        switch self {
        case .session: "5h"
        case .weekly: "7d"
        }
    }
}

/// 한 한도 창의 현재 상태.
public struct LimitWindow: Codable, Hashable, Sendable {
    /// 사용률. 0.0 ~ 1.0.
    public var usedFraction: Double
    /// 한도가 초기화되는 시각. 서비스가 주지 않으면 nil.
    public var resetsAt: Date?

    public init(usedFraction: Double, resetsAt: Date?) {
        self.usedFraction = min(max(usedFraction, 0), 1)
        self.resetsAt = resetsAt
    }

    public var usedPercent: Int { Int((usedFraction * 100).rounded()) }
}

/// 한 서비스 계정의 사용량 스냅샷.
public struct UsageSnapshot: Codable, Hashable, Sendable {
    public var provider: Provider
    public var plan: String?
    public var session: LimitWindow?
    public var weekly: LimitWindow?
    public var fetchedAt: Date

    public init(provider: Provider, plan: String? = nil, session: LimitWindow?, weekly: LimitWindow?, fetchedAt: Date) {
        self.provider = provider
        self.plan = plan
        self.session = session
        self.weekly = weekly
        self.fetchedAt = fetchedAt
    }

    public func window(_ kind: LimitKind) -> LimitWindow? {
        switch kind {
        case .session: session
        case .weekly: weekly
        }
    }
}

/// 다이나믹 아일랜드 한쪽에 무엇을 보여 줄지. 양쪽이 같은 서비스여도 됨.
public struct IslandSlot: Codable, Hashable, Sendable {
    public var provider: Provider
    public var kind: LimitKind

    public init(provider: Provider, kind: LimitKind) {
        self.provider = provider
        self.kind = kind
    }
}
