import Foundation

/// 지금까지 쓴 양이 적정선(초기화 뒤 지난 시간 비율)에 견줘 어떤지. 위젯 링과 막대 색을 정함.
/// 예 (상진 2026-12-29): 주간 한도가 월요일 초기화, 지금 목요일이라 56%가 지났으면
/// 50~56%가 적정, 50% 미만은 여유, 56% 초과는 초과.
public enum UsagePace: String, Sendable, CaseIterable {
    /// 지난 시간 비율보다 많이 씀.
    case over
    /// 지난 시간 비율에서 `steadyBand` 안쪽으로 적게 씀.
    case steady
    /// 그보다 적게 씀.
    case relaxed

    /// 적정 구간 폭. 지난 시간 비율에서 이만큼 아래까지 적정.
    public static let steadyBand = 0.06
    /// 창이 막 시작해 지난 시간이 이 비율보다 짧으면 속도 대신 지금 사용률로 판단함.
    /// 시작 직후 조금만 써도 초과로 보이지 않게 함.
    public static let minimumElapsed = 0.1

    /// 초기화 시각이 없거나 창 시작 직후일 때 쓰는 고정 기준.
    static func byFraction(_ fraction: Double) -> UsagePace {
        if fraction >= 0.9 { return .over }
        if fraction >= 0.7 { return .steady }
        return .relaxed
    }

    /// 창 길이를 서비스가 주지 않으면 그 서비스의 기본 길이로 판단함.
    public static func of(window: LimitWindow, provider: Provider, kind: LimitKind, now: Date) -> UsagePace {
        let length = window.length.flatMap { $0 > 0 ? $0 : nil } ?? provider.length(kind)
        return of(window: window, windowLength: length, now: now)
    }

    public static func of(window: LimitWindow, windowLength: TimeInterval, now: Date) -> UsagePace {
        if window.usedFraction >= 1 { return .over }
        guard let resetsAt = window.resetsAt, windowLength > 0 else { return byFraction(window.usedFraction) }
        let elapsed = (windowLength - resetsAt.timeIntervalSince(now)) / windowLength
        guard elapsed >= minimumElapsed, elapsed <= 1 else { return byFraction(window.usedFraction) }
        if window.usedFraction > elapsed { return .over }
        if window.usedFraction >= elapsed - steadyBand { return .steady }
        return .relaxed
    }
}
