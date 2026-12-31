import Foundation

/// 위젯 타임라인 항목을 둘 시각.
public enum WidgetTimeline {
    /// 남은 시간을 1분마다 바꾸는 기간(분).
    static let minuteSteps = 60
    /// 그 뒤 10분마다 바꾸는 기간(분). iOS가 새로 고침을 미룰 때를 대비함.
    static let coarseSteps = 360

    /// 지금과 초기화 시각들. `countsDown`이면 남은 시간이 줄어들게 분 단위 시각도 넣음.
    public static func dates(from now: Date, resets: [Date], countsDown: Bool) -> [Date] {
        var dates = Set(resets.filter { $0 > now })
        dates.insert(now)
        if countsDown {
            let minutes = Array(1...minuteSteps) + Array(stride(from: minuteSteps + 10, through: coarseSteps, by: 10))
            dates.formUnion(minutes.map { now.addingTimeInterval(TimeInterval($0) * 60) })
        }
        return dates.sorted()
    }
}
