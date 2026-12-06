import Foundation
import TokenIslandKit
import UserNotifications

/// 알림 설정. 기기에 저장하고 iCloud로 다른 기기와 맞춤. 알림 권한은 기기마다 따로임.
struct AlertSettings: Codable, Equatable {
    /// 대표 한도 사용률 알림 기준(%).
    var threshold = 80
    var thresholdEnabled = false
    var resetEnabled = false
    /// 알림을 끈 서비스.
    var disabledProviders: [String] = []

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
    static func requestAuthorization() async -> Bool {
        let granted = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        return granted ?? false
    }

    /// `label`은 화면에 쓰는 계정 이름. 예: "Claude · 회사".
    static func notifyThreshold(account: Account, label: String, percent: Int, threshold: Int) {
        let content = UNMutableNotificationContent()
        content.title = "\(label) \(account.provider.title(.session)) \(percent)%"
        content.body = "설정한 기준 \(threshold)%를 넘음."
        content.sound = .default
        let request = UNNotificationRequest(identifier: "threshold.\(account.id)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
    }

    /// 세션 한도가 초기화되는 시각에 알림을 예약함. 같은 계정의 이전 예약은 바꿈.
    static func scheduleReset(account: Account, label: String, at date: Date) {
        cancelReset(account: account.id)
        let interval = date.timeIntervalSinceNow
        guard interval > 5 else { return }
        let content = UNMutableNotificationContent()
        content.title = "\(label) \(account.provider.title(.session)) 초기화"
        content.body = "한도가 다시 참."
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
