import SwiftUI

/// 초기화까지 남은 시간을 시:분으로 보여 주는 카운트다운. 초는 표시하지 않음. 예: "4:59", "0:45".
/// iOS 18 이상: 시스템이 분 단위로 계속 갱신 (앱이 꺼져 있어도 아일랜드에서 줄어듦).
/// iOS 17: 그리는 시점의 고정 글자 (Live Activity, 화면 갱신 때 바뀜).
struct HourMinuteCountdown: View {
    let reset: Date
    var now: Date = Date()

    var body: some View {
        if reset <= now {
            Text("0:00")
        } else if #available(iOS 18.0, *) {
            // durationOffset(to:)는 초기화 전 음수라 "-4:59"처럼 앞에 "-"가 붙음.
            // 시스템 포맷(.timer)은 시:분 모양을 못 내므로 이 포맷을 쓰고, "-"만 잘라 숨김.
            // 위젯(아일랜드)에서는 이 글자가 넓은 칸 왼쪽에 붙으므로, "-0:00" 너비 칸에 넣어
            // 오른쪽 정렬한 뒤 "0:00" 너비로 오른쪽 기준 자름.
            // roundSeconds .up: 음수에서 위로 올림 = 남은 시간 내림 (4:59:40 → 4:59).
            // 초기화 시각이 지나면 숫자가 다시 올라가므로, Live Activity staleDate를 초기화 시각으로 두어 다시 그리게 함 (그때 위 분기에서 "0:00").
            let digits = Self.placeholder(until: reset, now: now)
            Text(digits)
                .hidden()
                .overlay(alignment: .trailing) {
                    Text("-" + digits)
                        .hidden()
                        .fixedSize()
                        .overlay {
                            Text(
                                .durationOffset(to: reset),
                                format: .time(pattern: .hourMinute(padHourToLength: 1, roundSeconds: .up))
                            )
                            .lineLimit(1)
                            .multilineTextAlignment(.trailing)
                        }
                }
                .clipped()
        } else {
            Text(UsageText.resetShort(reset, now: now))
        }
    }

    /// 시:분 최대 자릿수와 같은 자리표시 글자.
    static func placeholder(until reset: Date, now: Date) -> String {
        reset.timeIntervalSince(now) >= 36_000 ? "00:00" : "0:00"
    }
}
