import Foundation

public enum UsageError: Error, Sendable, Equatable {
    /// 로그인 세션이 없거나 만료됨. 다시 로그인 필요.
    case notSignedIn
    /// 서비스 응답 형식이 바뀜.
    case unexpectedResponse
    /// 로그인은 됐지만 이 계정에 표시 가능한 한도 미제공
    case noQuota
    case http(status: Int)
}

/// 서비스별 사용량 조회기.
public protocol UsageProvider: Sendable {
    var provider: Provider { get }
    func fetchUsage() async throws -> UsageSnapshot
}

extension UsageSnapshot {
    /// 화면 개발, 미리보기, 위젯 자리 표시용 예시 값.
    public static func sample(_ provider: Provider, now: Date = Date()) -> UsageSnapshot {
        let (s, w): (Double, Double) = switch provider {
        case .claude: (0.72, 0.41)
        case .chatgpt: (0.35, 0.22)
        case .gemini: (0.18, 0.09)
        case .perplexity: (0.44, 0)
        case .grok: (0.6, 0)
        case .copilot: (0.31, 0.12)
        case .elevenlabs: (0.27, 0)
        case .manus: (0.52, 0.2)
        case .cursor: (0.38, 0)
        case .t3chat: (0.15, 0.33)
        }
        let hasSecond = provider.kinds.contains(.weekly)
        let hasModel = provider.kinds.contains(.model)
        return UsageSnapshot(
            provider: provider,
            plan: nil,
            session: LimitWindow(usedFraction: s, resetsAt: now.addingTimeInterval(min(72 * 60, provider.length(.session) / 2))),
            weekly: hasSecond ? LimitWindow(usedFraction: w, resetsAt: now.addingTimeInterval(provider.length(.weekly) * 3 / 7)) : nil,
            fetchedAt: now,
            model: hasModel ? LimitWindow(usedFraction: w * 0.7, resetsAt: now.addingTimeInterval(provider.length(.model) * 3 / 7)) : nil,
            modelName: hasModel ? "Fable" : nil
        )
    }
}

/// 예시 값을 돌려주는 가짜 조회기.
public struct MockUsageProvider: UsageProvider {
    public let provider: Provider
    public init(provider: Provider) { self.provider = provider }

    public func fetchUsage() async throws -> UsageSnapshot {
        .sample(provider)
    }
}
