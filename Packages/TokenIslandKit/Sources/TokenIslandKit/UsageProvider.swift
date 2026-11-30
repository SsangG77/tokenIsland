import Foundation

public enum UsageError: Error, Sendable, Equatable {
    /// 로그인 세션이 없거나 만료됨. 다시 로그인 필요.
    case notSignedIn
    /// 서비스 응답 형식이 바뀜.
    case unexpectedResponse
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
        }
        return UsageSnapshot(
            provider: provider,
            plan: nil,
            session: LimitWindow(usedFraction: s, resetsAt: now.addingTimeInterval(72 * 60)),
            weekly: LimitWindow(usedFraction: w, resetsAt: now.addingTimeInterval(3 * 86_400)),
            fetchedAt: now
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
