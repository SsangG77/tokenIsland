import Foundation

public enum Forecast {
    /// 지금 속도가 유지될 때 한도 100%에 도달하는 시각.
    /// 창 시작부터 지금까지의 평균 속도로 계산함. 초기화 전에 도달하지 않으면 nil.
    public static func limitHitDate(window: LimitWindow, windowLength: TimeInterval, now: Date) -> Date? {
        guard let resetsAt = window.resetsAt, window.usedFraction > 0, window.usedFraction < 1 else { return nil }
        let elapsed = windowLength - resetsAt.timeIntervalSince(now)
        guard elapsed > 0 else { return nil }
        let rate = window.usedFraction / elapsed
        let hit = now.addingTimeInterval((1 - window.usedFraction) / rate)
        return hit < resetsAt ? hit : nil
    }

    /// 지금 평균 속도가 초기화까지 유지될 때의 사용률. 1을 넘을 수 있음.
    public static func projectedFraction(window: LimitWindow, windowLength: TimeInterval, now: Date) -> Double? {
        guard let resetsAt = window.resetsAt else { return nil }
        let elapsed = windowLength - resetsAt.timeIntervalSince(now)
        guard elapsed > 0, elapsed <= windowLength else { return nil }
        return window.usedFraction / elapsed * windowLength
    }
}
