import Foundation

/// 지금까지 쓴 양이 허용치(지난 시간만큼 고르게 쓴 양)에 견줘 어떤지.
/// 위젯 링과 막대 색을 정함.
public enum UsagePace: String, Sendable, CaseIterable {
    /// 지금 속도면 초기화 전에 한도를 넘음.
    case over
    /// 지금 속도면 초기화 즈음 한도에 맞게 다 씀.
    case steady
    /// 지금 속도면 초기화 때 한도가 남음.
    case relaxed

    /// 예상 사용률이 이 값 이상이면 적절, 1을 넘으면 초과.
    public static let steadyFrom = 0.8
    /// 창이 막 시작해 지난 시간이 이 비율보다 짧으면 속도 대신 지금 사용률로 판단함.
    /// 시작 직후 조금만 써도 초과로 보이지 않게 함.
    public static let minimumElapsed = 0.1

    /// 초기화 시각이 없거나 창 시작 직후일 때 쓰는 고정 기준.
    static func byFraction(_ fraction: Double) -> UsagePace {
        if fraction >= 0.9 { return .over }
        if fraction >= 0.7 { return .steady }
        return .relaxed
    }

    public static func of(window: LimitWindow, windowLength: TimeInterval, now: Date) -> UsagePace {
        if window.usedFraction >= 1 { return .over }
        guard let resetsAt = window.resetsAt, windowLength > 0 else { return byFraction(window.usedFraction) }
        let elapsed = (windowLength - resetsAt.timeIntervalSince(now)) / windowLength
        guard elapsed >= minimumElapsed, elapsed <= 1 else { return byFraction(window.usedFraction) }
        let projected = window.usedFraction / elapsed
        if projected > 1 { return .over }
        if projected >= steadyFrom { return .steady }
        return .relaxed
    }
}
