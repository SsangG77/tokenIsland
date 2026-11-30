import Foundation

public enum UsageError: Error, Sendable {
    /// 로그인 세션이 없거나 만료됨. 다시 로그인 필요.
    case notSignedIn
    /// 서비스 응답 형식이 바뀜.
    case unexpectedResponse
    case http(status: Int)
}

/// 서비스별 사용량 조회기. 실제 구현은 docs/data-sources.md 의 경로를 기기에서 검증한 뒤 추가.
public protocol UsageProvider: Sendable {
    var provider: Provider { get }
    func fetchUsage() async throws -> UsageSnapshot
}

/// 화면 개발과 미리보기용 가짜 조회기.
public struct MockUsageProvider: UsageProvider {
    public let provider: Provider
    public init(provider: Provider) { self.provider = provider }

    public func fetchUsage() async throws -> UsageSnapshot {
        let now = Date()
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
