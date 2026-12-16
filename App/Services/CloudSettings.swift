import Foundation
import TokenIslandKit

/// iCloud 키-값 저장소. 같은 Apple 계정의 기기끼리 계정 목록과 설정을 맞춤.
/// 로그인 값(쿠키, 토큰)과 사용 기록은 올리지 않음. iCloud를 쓰지 않는 기기에서는 기기에만 저장됨.
@MainActor
final class CloudSettings {
    enum Key: String, CaseIterable {
        case accounts = "accounts.v1"
        case island = "island.config.v1"
        case alerts = "alerts.settings.v1"
        case autoStart = "island.autoStart.v1"
    }

    /// 다른 기기에서 값이 바뀜. 바뀐 키를 넘김.
    var onChange: ((Set<Key>) -> Void)?

    private let store = NSUbiquitousKeyValueStore.default
    private var observer: NSObjectProtocol?

    /// 변경 알림을 받기 시작하고 iCloud의 최신 값을 요청함.
    func start() {
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: store,
            queue: .main
        ) { [weak self] note in
            let reason = note.userInfo?[NSUbiquitousKeyValueStoreChangeReasonKey] as? Int
            let names = note.userInfo?[NSUbiquitousKeyValueStoreChangedKeysKey] as? [String] ?? []
            MainActor.assumeIsolated {
                self?.changed(reason: reason, names: names)
            }
        }
        store.synchronize()
    }

    private func changed(reason: Int?, names: [String]) {
        // 용량 초과 알림은 값이 바뀐 게 아님.
        guard reason != NSUbiquitousKeyValueStoreQuotaViolationChange else { return }
        let keys = Set(names.compactMap(Key.init(rawValue:)))
        // Apple 계정이 바뀌면 키 목록이 비어 올 수 있어 전부 다시 읽음.
        onChange?(keys.isEmpty ? Set(Key.allCases) : keys)
    }

    func has(_ key: Key) -> Bool {
        store.object(forKey: key.rawValue) != nil
    }

    var accounts: CloudAccounts? {
        get { decode(.accounts) }
        set { encode(newValue, .accounts) }
    }

    var islandConfig: IslandConfig? {
        get { decode(.island) }
        set { encode(newValue, .island) }
    }

    var alerts: AlertSettings? {
        get { decode(.alerts) }
        set { encode(newValue, .alerts) }
    }

    var autoStartIsland: Bool? {
        get { store.object(forKey: Key.autoStart.rawValue) as? Bool }
        set {
            if let newValue {
                store.set(newValue, forKey: Key.autoStart.rawValue)
            } else {
                store.removeObject(forKey: Key.autoStart.rawValue)
            }
        }
    }

    private func decode<Value: Decodable>(_ key: Key) -> Value? {
        guard let data = store.data(forKey: key.rawValue) else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }

    private func encode<Value: Encodable>(_ value: Value?, _ key: Key) {
        let encoder = JSONEncoder()
        // 키 순서를 고정해 같은 값이 같은 바이트가 되게 함.
        encoder.outputFormatting = .sortedKeys
        guard let value, let data = try? encoder.encode(value) else {
            store.removeObject(forKey: key.rawValue)
            return
        }
        // 같은 값은 다시 올리지 않음.
        if store.data(forKey: key.rawValue) != data {
            store.set(data, forKey: key.rawValue)
        }
    }
}
