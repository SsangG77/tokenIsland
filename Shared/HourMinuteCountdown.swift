import SwiftUI

/// 초기화까지 남은 시간을 시:분으로 보여 주는 카운트다운. 초는 표시하지 않음.
/// iOS 18 이상은 시스템이 분 단위로 계속 갱신. iOS 17은 그리는 시점 값 (Live Activity, 화면 갱신 때 바뀜).
struct HourMinuteCountdown: View {
    let reset: Date
    var now: Date = Date()

    var body: some View {
        if reset <= now {
            Text("0:00")
        } else if #available(iOS 18.0, *) {
            Text(.currentDate, format: .timer(countingDownIn: now..<reset, maxPrecision: .seconds(60)))
        } else {
            Text(UsageText.resetShort(reset, now: now))
        }
    }
}
