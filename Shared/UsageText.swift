import Foundation
import TokenIslandKit

/// 화면에 쓰는 문구. 앱과 위젯이 같이 씀.
enum UsageText {
    static func percent(_ window: LimitWindow?) -> String {
        guard let window else { return "-" }
        return "\(window.usedPercent)%"
    }

    /// 두 번째 한도 문구. 예: "7d 41%". 두 번째 한도가 없는 서비스는 대표 한도 이름.
    static func secondary(_ snapshot: UsageSnapshot) -> String {
        guard let weekly = snapshot.weekly else { return snapshot.title(.session) }
        return "\(snapshot.tag(.weekly)) \(weekly.usedPercent)%"
    }

    /// 짧은 남은 시간. 예: "1:12", "3일".
    static func resetShort(_ date: Date?, now: Date = Date()) -> String {
        guard let date else { return "-" }
        let seconds = max(0, Int(date.timeIntervalSince(now)))
        if seconds >= 86_400 { return String(localized: "\(seconds / 86_400)일") }
        let minutes = (seconds % 3600) / 60
        return "\(seconds / 3600):" + (minutes < 10 ? "0\(minutes)" : "\(minutes)")
    }

    /// 긴 남은 시간. 예: "1시간 12분 후 초기화".
    static func resetLong(_ date: Date?, now: Date = Date()) -> String {
        guard let date else { return String(localized: "초기화 시각 미확인") }
        // 초기화 시각이 지났으면 "0분 후 초기화"에 멈춰 있지 않게 함.
        if date <= now { return String(localized: "초기화 완료") }
        let seconds = max(0, Int(date.timeIntervalSince(now)))
        if seconds >= 86_400 { return String(localized: "\(seconds / 86_400)일 후 초기화") }
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        if hours > 0 { return String(localized: "\(hours)시간 \(minutes)분 후 초기화") }
        return String(localized: "\(minutes)분 후 초기화")
    }

    /// 예: "방금 갱신", "3분 전 갱신".
    static func updated(_ date: Date, now: Date = Date()) -> String {
        let minutes = Int(now.timeIntervalSince(date) / 60)
        if minutes < 1 { return String(localized: "방금 갱신") }
        if minutes < 60 { return String(localized: "\(minutes)분 전 갱신") }
        if minutes < 1_440 { return String(localized: "\(minutes / 60)시간 전 갱신") }
        return String(localized: "\(minutes / 1_440)일 전 갱신")
    }

    /// 위젯용 시각. 예: "15:41", 오늘이 아니면 "12/26".
    /// 위젯은 다시 그리기 전까지 글자가 그대로 남아서 "N분 전" 대신 시각으로 씀.
    static func clock(_ date: Date, now: Date = Date()) -> String {
        if Calendar.current.isDate(date, inSameDayAs: now) {
            return date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(Locale(identifier: "en_GB")))
        }
        return date.formatted(.dateTime.month(.defaultDigits).day())
    }

    /// 예: "15:41 갱신".
    static func updatedAt(_ date: Date, now: Date = Date()) -> String {
        String(localized: "\(clock(date, now: now)) 갱신")
    }

    static func duration(minutes: Int) -> String {
        if minutes >= 2_880 { return String(localized: "\(minutes / 1_440)일") }
        return minutes >= 60 ? String(localized: "\(minutes / 60)시간 \(minutes % 60)분") : String(localized: "\(minutes)분")
    }

    /// 지금 속도면 세션 한도에 도달하는 시각. 초기화 전에 도달하지 않으면 nil.
    static func limitHitDate(_ snapshot: UsageSnapshot, now: Date = Date()) -> Date? {
        guard let session = snapshot.session else { return nil }
        return Forecast.limitHitDate(window: session, windowLength: snapshot.length(.session), now: now)
    }

    /// 예: "지금 속도면 48분 뒤 한도 도달".
    static func forecastWarning(_ snapshot: UsageSnapshot, now: Date = Date()) -> String? {
        guard let hit = limitHitDate(snapshot, now: now) else { return nil }
        let minutes = max(1, Int(hit.timeIntervalSince(now) / 60))
        return String(localized: "현재 속도 기준 \(duration(minutes: minutes)) 후 한도 도달 예상")
    }
}

/// 위젯에서 앱을 여는 주소.
enum WidgetLink {
    static let scheme = "tokenisland"
    static let proHost = "pro"
    static let pro = URL(string: "tokenisland://pro")!
}
