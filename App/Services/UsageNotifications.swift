import Foundation
import TokenIslandKit
import UserNotifications

/// 알림 설정. 기기에 저장하고 iCloud로 다른 기기와 맞춤. 알림 권한은 기기마다 따로임.
struct AlertSettings: Codable, Equatable {
    /// 대표 한도 사용률 알림 기준(%).
    var threshold = 80
    var thresholdEnabled = false
    var resetEnabled = false
    /// 한도 도달 예측 알림. Pro에서만 울림.
    var forecastEnabled = false
    /// 알림을 끈 서비스.
    var disabledProviders: [String] = []

    /// 예상 도달이 이 시간 안으로 들어오면 예측 알림을 보냄.
    static let forecastLead: TimeInterval = 30 * 60

    init() {}

    /// 예전 버전이 저장한 값에는 새 항목이 없으므로, 없는 항목은 기본값으로 읽음.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        threshold = try values.decodeIfPresent(Int.self, forKey: .threshold) ?? 80
        thresholdEnabled = try values.decodeIfPresent(Bool.self, forKey: .thresholdEnabled) ?? false
        resetEnabled = try values.decodeIfPresent(Bool.self, forKey: .resetEnabled) ?? false
        forecastEnabled = try values.decodeIfPresent(Bool.self, forKey: .forecastEnabled) ?? false
        disabledProviders = try values.decodeIfPresent([String].self, forKey: .disabledProviders) ?? []
    }

    /// 켜 둔 알림이 하나라도 있음.
    var isAnyEnabled: Bool { thresholdEnabled || resetEnabled || forecastEnabled }

    func isEnabled(_ provider: Provider) -> Bool {
        !disabledProviders.contains(provider.rawValue)
    }

    private static let key = "alerts.settings.v1"

    static func load() -> AlertSettings {
        guard let data = UserDefaults.standard.data(forKey: key),
              let settings = try? JSONDecoder().decode(AlertSettings.self, from: data) else { return AlertSettings() }
        return settings
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }
}

/// 기기 알림. 앱이 사용량을 갱신할 때 호출함.
enum UsageNotifications {
    /// 앱이 열려 있을 때도 알림을 배너로 보여 줌. 사용량 갱신이 주로 앱을 연 상태에서 일어나므로,
    /// 이 설정이 없으면 iOS가 임계값, 예측 알림을 화면에 띄우지 않음. 앱을 시작할 때 한 번 호출함.
    static func showWhileAppIsOpen() {
        UNUserNotificationCenter.current().delegate = ForegroundPresenter.shared
    }

    static func requestAuthorization() async -> Bool {
        let granted = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        return granted ?? false
    }

    /// `label`은 화면에 쓰는 계정 이름. 예: "Claude · 회사".
    static func notifyThreshold(account: Account, label: String, percent: Int, threshold: Int) {
        let content = UNMutableNotificationContent()
        content.title = "\(label) \(account.provider.title(.session)) \(percent)%"
        content.body = String(localized: "설정 기준 \(threshold)% 초과")
        content.sound = .default
        let request = UNNotificationRequest(identifier: "threshold.\(account.id)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }

    /// 지금 속도면 곧 한도에 도달한다는 알림. `hit`은 예상 도달 시각.
    static func notifyForecast(account: Account, label: String, percent: Int, hit: Date, now: Date = Date()) {
        let minutes = max(1, Int((hit.timeIntervalSince(now) / 60).rounded()))
        let content = UNMutableNotificationContent()
        content.title = String(localized: "\(label) \(account.provider.title(.session)) 곧 소진")
        content.body = String(localized: "현재 \(percent)%. 이 속도면 약 \(minutes)분 후 한도 도달 예상")
        content.sound = .default
        let request = UNNotificationRequest(identifier: "forecast.\(account.id)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }

    /// 예측 알림을 마지막으로 보낸 창의 초기화 시각. 같은 창에서 두 번 알리지 않으려고 기기에 저장함.
    static func lastForecastReset(account: String) -> Date? {
        let value = UserDefaults.standard.double(forKey: forecastKey(account))
        return value > 0 ? Date(timeIntervalSince1970: value) : nil
    }

    static func setLastForecastReset(_ date: Date?, account: String) {
        if let date {
            UserDefaults.standard.set(date.timeIntervalSince1970, forKey: forecastKey(account))
        } else {
            UserDefaults.standard.removeObject(forKey: forecastKey(account))
        }
    }

    private static func forecastKey(_ account: String) -> String {
        "alerts.forecast.reset.\(account)"
    }

    /// 세션 한도가 초기화되는 시각에 알림을 예약함. 같은 계정의 이전 예약은 바꿈.
    static func scheduleReset(account: Account, label: String, at date: Date) {
        cancelReset(account: account.id)
        let interval = date.timeIntervalSinceNow
        guard interval > 5 else { return }
        let content = UNMutableNotificationContent()
        content.title = String(localized: "\(label) \(account.provider.title(.session)) 초기화")
        content.body = String(localized: "한도 재충전 완료")
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(identifier: resetIdentifier(account.id), content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }

    static func cancelReset(account: String) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [resetIdentifier(account)])
    }

    /// 알림 ID. 첫 계정은 예전 ID(`reset.claude`)와 같음.
    private static func resetIdentifier(_ account: String) -> String {
        "reset.\(account)"
    }
}

/// 앱이 앞에 있을 때 온 알림을 배너, 소리, 알림 센터로 보여 줌.
private final class ForegroundPresenter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = ForegroundPresenter()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }
}
