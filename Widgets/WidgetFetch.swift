import Foundation
import TokenIslandKit

/// 위젯이 새로 고칠 때 사용량을 직접 조회해 저장함. 앱을 닫아 둔 동안에도 사용 기록이 쌓이게 함.
/// - 로그인 값은 앱이 Keychain 공유 그룹에 둔 것을 읽기만 함. 토큰 갱신은 앱에서만 함.
/// - 여러 위젯이 동시에 새로 고쳐도 한 번만 조회함. 최근에 받은 값이 있으면 조회하지 않음.
enum WidgetFetch {
    /// 이보다 최근에 받은 값이 있으면 조회하지 않음. 여러 위젯이 거의 동시에 새로 고칠 때 중복 조회를 막음.
    /// 위젯 새로 고침 요청은 15분 유지: iOS가 위젯마다 하루 새로 고침 횟수(약 40~70회)를 정해 두어 더 짧게 요청하면 낮에 다 써 버림.
    static let minimumInterval: TimeInterval = 5 * 60
    /// 위젯 새로 고침에 쓸 수 있는 시간이 짧아 전체 조회 시간을 제한함.
    static let timeLimit: TimeInterval = 12

    private static let lastRunKey = "widgetFetch.lastRun"
    private static let lock = NSLock()

    /// 개발자 모드(더미 값)에서는 조회하지 않음.
    static func runIfNeeded(now: Date = Date()) async {
        let store = SharedStore.make()
        guard !store.isDeveloperMode else { return }
        let accounts = store.accounts()
        guard !accounts.isEmpty, claim(store: store, now: now) else { return }

        let snapshots = store.snapshots()
        let stale = accounts.filter { account in
            guard let last = snapshots.first(where: { $0.account == account.id }) else { return true }
            return now.timeIntervalSince(last.fetchedAt) >= minimumInterval
        }
        guard !stale.isEmpty else { return }

        let results = await withTaskGroup(of: (Account, UsageSnapshot)?.self, returning: [(Account, UsageSnapshot)].self) { group in
            for account in stale {
                guard let credential = CredentialStore.load(account: account.id) else { continue }
                group.addTask {
                    guard let result = try? await ProviderFetcher.fetch(account.provider, credential: credential, allowsRefresh: false) else { return nil }
                    return (account, result.snapshot)
                }
            }
            // 시간 제한. 끝나지 않은 조회는 버림.
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(timeLimit * 1_000_000_000))
                return nil
            }
            var collected: [(Account, UsageSnapshot)] = []
            var remaining = stale.count
            while remaining > 0, let next = await group.next() {
                guard let next else {
                    // 시간 제한 작업이 끝났거나 조회 실패. 시간 제한이면 멈춤.
                    if Date().timeIntervalSince(now) >= timeLimit { break }
                    remaining -= 1
                    continue
                }
                collected.append(next)
                remaining -= 1
            }
            group.cancelAll()
            return collected
        }

        for (account, fetched) in results {
            // 조회하는 동안 앱에서 계정을 지웠으면 버림.
            guard store.accounts().find(account.id) != nil else { continue }
            var snapshot = fetched
            snapshot.accountID = account.id
            snapshot.accountName = accounts.shortName(account)
            store.save(snapshot)
        }
    }

    /// 같은 시각 근처에 다른 위젯이 이미 조회를 시작했으면 false.
    private static func claim(store: UsageStore, now: Date) -> Bool {
        lock.lock(); defer { lock.unlock() }
        let defaults = UserDefaults(suiteName: SharedStore.appGroup) ?? .standard
        if let last = defaults.object(forKey: lastRunKey) as? Date, now.timeIntervalSince(last) < minimumInterval {
            return false
        }
        defaults.set(now, forKey: lastRunKey)
        return true
    }
}
