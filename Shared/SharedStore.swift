import Foundation
import TokenIslandKit

/// 앱과 위젯 확장이 같은 App Group 저장소를 쓰게 함.
enum SharedStore {
    static let appGroup = "group.com.ssangg77.tokenisland"

    static func make() -> UsageStore {
        let defaults = UserDefaults(suiteName: appGroup) ?? .standard
        let directory = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
            ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return UsageStore(defaults: defaults, historyDirectory: directory)
    }
}
