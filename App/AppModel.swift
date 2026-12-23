import Foundation
import TokenIslandKit
import WidgetKit

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var snapshots: [UsageSnapshot] = []
    /// 로그인한 계정. 같은 서비스에 여러 개일 수 있음.
    @Published private(set) var accounts: [Account]
    /// 다른 기기에서 연결한 계정. iCloud로 이름만 넘어오고, 이 기기에서는 로그인이 필요함.
    @Published private(set) var pendingAccounts: [Account] = []
    @Published private(set) var isRefreshing = false
    /// 계정별 마지막 조회 오류. 키는 계정 ID.
    @Published private(set) var errors: [String: String] = [:]
    /// 로그인은 됐지만 서비스가 한도 값을 주지 않는 계정. 무료 요금제 등. 오류가 아니라 안내로 보여 줌.
    @Published private(set) var noQuotaAccounts: Set<String> = []
    @Published private(set) var isLiveActivityRunning = LiveActivityController.isRunning
    /// 개발자 모드. TestFlight 빌드에서만 켤 수 있고, 켜면 유료 기능을 모두 씀.
    @Published private(set) var isDeveloperMode: Bool
    /// Pro 구매 또는 구독이 유효함.
    @Published private(set) var hasPurchase: Bool
    /// 알림 권한이 거부됨. 알림 화면에서 안내함.
    @Published var isNotificationDenied = false

    @Published var islandConfig: IslandConfig {
        didSet {
            guard islandConfig != oldValue else { return }
            store.islandConfig = islandConfig
            if !isApplyingCloud { cloud.islandConfig = islandConfig }
            Task { await updateIsland() }
        }
    }

    /// 한도 70%를 넘으면 Live Activity를 자동으로 시작.
    @Published var autoStartIsland: Bool {
        didSet {
            UserDefaults.standard.set(autoStartIsland, forKey: Self.autoStartKey)
            if !isApplyingCloud { cloud.autoStartIsland = autoStartIsland }
        }
    }

    /// Live Activity를 켜 둠. 설치 직후 기본으로 켜져 있고, 사용자가 끄면 꺼진 채로 둠.
    /// iOS가 시간 제한으로 끝냈으면 앱을 열 때 다시 켬.
    private var keepIslandOn: Bool {
        didSet { UserDefaults.standard.set(keepIslandOn, forKey: Self.keepOnKey) }
    }

    @Published var alerts: AlertSettings {
        didSet {
            guard alerts != oldValue else { return }
            alerts.save()
            if !isApplyingCloud { cloud.alerts = alerts }
            if !alerts.resetEnabled {
                accounts.forEach { UsageNotifications.cancelReset(account: $0.id) }
            }
        }
    }

    static let autoStartLevel = 0.7
    /// 무료에서 연결할 수 있는 계정 수. 서비스 조합은 자유 (같은 서비스 2개도 됨).
    static let freeConnectionLimit = 2
    /// 한 서비스에 둘 수 있는 계정 수.
    static let accountsPerProvider = 5
    /// 개발자 모드에서 여러 계정 화면을 확인하는 더미 두 번째 계정.
    private static let demoSecond = Account(id: "claude-demo2", provider: .claude, name: String(localized: "회사"))
    private static let developerKey = "developer.mode.v1"
    private static let autoStartKey = "island.autoStart.v1"
    private static let keepOnKey = "island.keepOn.v1"

    /// 앱 전체가 쓰는 하나의 모델. 화면과 백그라운드 갱신이 같은 것을 씀.
    static let shared = AppModel()

    private let store = SharedStore.make()
    /// iCloud 동기화. 계정 목록과 설정만 올리고 로그인 값은 올리지 않음.
    private let cloud = CloudSettings()
    /// iCloud에서 받은 값을 넣는 중. 받은 값을 다시 올리지 않게 함.
    private var isApplyingCloud = false
    /// 결제. 페이월이 직접 봄.
    let purchases = PurchaseStore()

    init() {
        CredentialStore.migrateLegacyClaude()
        CredentialStore.shareWithWidgets(accounts: store.accounts().map(\.id))
        accounts = Self.loadAccounts(store)
        isDeveloperMode = (BuildChannel.isTestFlight && UserDefaults.standard.bool(forKey: Self.developerKey)) || DebugLaunch.isDemo
        hasPurchase = purchases.isEntitled
        islandConfig = store.islandConfig
        autoStartIsland = UserDefaults.standard.bool(forKey: Self.autoStartKey)
        keepIslandOn = UserDefaults.standard.object(forKey: Self.keepOnKey) as? Bool ?? true
        alerts = AlertSettings.load()
        cloud.onChange = { [weak self] keys in
            self?.applyCloud(keys)
        }
        cloud.start()
        applyCloud(Set(CloudSettings.Key.allCases), refreshes: false)
        rebuildSnapshots()
        syncWidgetFlags()
        purchases.onChange = { [weak self] isEntitled in
            self?.purchaseChanged(isEntitled)
        }
    }

    /// 유료 기능을 쓸 수 있는지. 구매했거나 개발자 모드일 때.
    var isPro: Bool { (hasPurchase || isDeveloperMode) && !DebugLaunch.isFree }

    private func purchaseChanged(_ isEntitled: Bool) {
        hasPurchase = isEntitled
        syncWidgetFlags()
        WidgetCenter.shared.reloadAllTimelines()
        Task { await updateIsland() }
    }

    /// 로그인한 계정 목록을 읽음. 예전 버전(서비스당 1개)에서 올라왔으면 서비스별 첫 계정을 만듦.
    /// 첫 계정 ID가 서비스 이름이라 Keychain과 기록 파일은 옮기지 않음.
    private static func loadAccounts(_ store: UsageStore) -> [Account] {
        var list: [Account] = []
        if store.hasAccountList {
            // 로그인 값이 없는 계정(더미, 기기 복원 뒤)은 뺌.
            list = store.accounts().filter { CredentialStore.load(account: $0.id) != nil }
        }
        for provider in Provider.shown where list.find(Account.primaryID(provider)) == nil {
            if CredentialStore.load(provider) != nil {
                list.append(Account.primary(provider))
            }
        }
        return Provider.shown.flatMap { list.of($0) }
    }

    // MARK: iCloud 동기화

    /// iCloud의 값을 이 기기에 반영함. 이 기기에만 있는 값은 올림.
    /// - Parameter refreshes: 계정 이름이 바뀌면 화면, 위젯, 아일랜드를 다시 그림. 시작할 때는 뒤에서 한 번에 함.
    private func applyCloud(_ keys: Set<CloudSettings.Key>, refreshes: Bool = true) {
        isApplyingCloud = true
        defer { isApplyingCloud = false }
        // 설정을 처음 올리는 건 계정이 있는 기기만 함. 새 기기의 기본값이 다른 기기 설정을 덮지 않게 함.
        let seeds = !accounts.isEmpty

        if keys.contains(.accounts) {
            let merge = AccountSync.merge(local: accounts, cloud: cloud.accounts)
            pendingAccounts = merge.pending
            if merge.needsPush { cloud.accounts = merge.cloud }
            if merge.local != accounts {
                accounts = merge.local
                if refreshes {
                    rebuildSnapshots()
                    WidgetCenter.shared.reloadAllTimelines()
                    Task { await updateIsland() }
                }
            }
        }
        if keys.contains(.island) {
            if let config = cloud.islandConfig {
                islandConfig = config
            } else if seeds, !cloud.has(.island) {
                cloud.islandConfig = islandConfig
            }
        }
        if keys.contains(.alerts) {
            if let remote = cloud.alerts {
                let turnedOn = (remote.thresholdEnabled && !alerts.thresholdEnabled)
                    || (remote.resetEnabled && !alerts.resetEnabled)
                    || (remote.forecastEnabled && !alerts.forecastEnabled)
                alerts = remote
                // 다른 기기에서 켠 알림이 이 기기에서도 울리게 권한을 물음. 거부해도 설정은 그대로 둠 (다른 기기 알림을 끄지 않음).
                if turnedOn {
                    Task { _ = await UsageNotifications.requestAuthorization() }
                }
            } else if seeds, !cloud.has(.alerts) {
                cloud.alerts = alerts
            }
        }
        if keys.contains(.autoStart) {
            if let value = cloud.autoStartIsland {
                autoStartIsland = value
            } else if seeds {
                cloud.autoStartIsland = autoStartIsland
            }
        }
    }

    /// 이 기기에서 바꾼 계정 목록을 iCloud에 올림.
    private func pushAccounts(removed: [String] = [], restored: [String] = []) {
        let next = AccountSync.write(local: accounts, cloud: cloud.accounts, removed: removed, restored: restored)
        cloud.accounts = next
        pendingAccounts = AccountSync.pending(local: accounts, cloud: next)
    }

    /// 다른 기기에서 넘어온 계정을 목록에서 지움. 로그인한 기기에서는 그대로 남음.
    func dismissPending(_ account: Account) {
        guard pendingAccounts.find(account.id) != nil else { return }
        pushAccounts(removed: [account.id])
    }

    /// 연결된 서비스.
    var connected: Set<Provider> { Set(accounts.map(\.provider)) }

    /// 화면에 보여 줄 계정. 로그인한 계정과 개발자 모드의 더미 계정. 서비스 순서.
    var displayAccounts: [Account] {
        if isShowingSampleData { return Provider.sampleSet.map { Account.primary($0) } }
        return Provider.shown.flatMap { provider -> [Account] in
            let real = accounts.of(provider)
            if !real.isEmpty { return real }
            return isDeveloperMode ? Self.demoAccounts(provider) : []
        }
    }

    private static func demoAccounts(_ provider: Provider) -> [Account] {
        provider == .claude ? [Account(id: Account.primaryID(.claude), provider: .claude, name: String(localized: "개인")), demoSecond] : [Account.primary(provider)]
    }

    /// 화면에 보여 줄 이 서비스의 계정.
    func accounts(for provider: Provider) -> [Account] {
        displayAccounts.of(provider)
    }

    /// 화면에 쓰는 계정 이름. 계정이 하나인 서비스는 서비스 이름만.
    func label(_ account: Account) -> String {
        displayAccounts.label(account)
    }

    /// 이 서비스에 계정을 새로 추가할 수 있는지. 무료는 계정 합계 2개까지.
    func canAddAccount(_ provider: Provider) -> Bool {
        guard accounts.of(provider).count < Self.accountsPerProvider else { return false }
        return isPro || accounts.count < Self.freeConnectionLimit
    }

    /// 이 서비스의 계정 수가 상한에 닿음. 계정 추가 버튼을 숨길 때 씀.
    func isAccountLimitReached(_ provider: Provider) -> Bool {
        accounts.of(provider).count >= Self.accountsPerProvider
    }

    private func updateIsland() async {
        await LiveActivityController.update(snapshots: snapshots, accounts: displayAccounts, config: islandConfig, single: !isPro)
    }

    /// 비밀번호가 맞으면 개발자 모드를 켬. TestFlight 빌드가 아니면 항상 false.
    func unlockDeveloperMode(code: String) -> Bool {
        guard BuildChannel.isTestFlight, DeveloperGate.matches(code) else { return false }
        setDeveloperMode(true)
        return true
    }

    func turnOffDeveloperMode() {
        setDeveloperMode(false)
    }

    private func setDeveloperMode(_ isOn: Bool) {
        isDeveloperMode = isOn
        UserDefaults.standard.set(isOn, forKey: Self.developerKey)
        rebuildSnapshots()
        syncWidgetFlags()
        WidgetCenter.shared.reloadAllTimelines()
        Task { await updateIsland() }
    }

    /// 위젯이 읽는 Pro, 개발자 모드 값을 저장소에 씀.
    private func syncWidgetFlags() {
        store.isPro = isPro
        store.isDeveloperMode = isDeveloperMode
    }

    /// 연결된 서비스가 없으면 화면 확인용 예시 값을 보여 줌.
    var isShowingSampleData: Bool { accounts.isEmpty && !isDeveloperMode }

    /// 개발자 모드에서 더미 값으로 보여 주는 서비스. 로그인하지 않은 서비스임.
    func isDemo(_ provider: Provider) -> Bool {
        isDeveloperMode && !connected.contains(provider)
    }

    /// 값을 보여 줄 수 있는 서비스. 로그인했거나 개발자 모드의 더미 값이 있음.
    func hasData(_ provider: Provider) -> Bool {
        isDeveloperMode || connected.contains(provider)
    }

    /// 값을 보여 줄 수 있는 서비스 전체.
    var available: Set<Provider> {
        isDeveloperMode ? Set(Provider.shown) : connected
    }

    /// 화면에 쓸 값을 다시 만듦.
    /// 개발자 모드에서는 로그인하지 않은 서비스의 더미 값을 저장소에도 넣어 위젯과 아일랜드가 같이 씀.
    private func rebuildSnapshots() {
        if isShowingSampleData {
            store.snapshots().forEach { store.removeSnapshot(account: $0.account) }
            store.saveAccounts([])
            snapshots = Self.sampleSnapshots()
            return
        }
        let display = displayAccounts
        store.saveAccounts(display)
        let real = Set(accounts.map(\.id))
        for account in display where !real.contains(account.id) {
            store.save(Self.demoSnapshot(account, name: display.shortName(account)), recordsHistory: false)
        }
        for snapshot in store.snapshots() {
            guard let account = display.find(snapshot.account) else {
                store.removeSnapshot(account: snapshot.account)
                continue
            }
            // 계정 이름이 바뀌었거나 계정 수가 달라졌으면 저장된 값의 이름도 맞춤.
            let name = display.shortName(account)
            if snapshot.accountName != name {
                var renamed = snapshot
                renamed.accountName = name
                store.save(renamed, recordsHistory: false)
            }
        }
        snapshots = store.snapshots()
    }

    /// 더미 계정의 값. 두 번째 계정은 값이 달라 보이게 함.
    private static func demoSnapshot(_ account: Account, name: String?) -> UsageSnapshot {
        var snapshot = UsageSnapshot.sample(account.provider)
        snapshot.accountID = account.id
        snapshot.accountName = name
        if account.id == demoSecond.id {
            snapshot.session?.usedFraction = 0.28
            snapshot.weekly?.usedFraction = 0.63
            snapshot.model?.usedFraction = 0.12
        }
        return snapshot
    }

    /// 화면에서 고를 수 있는 서비스. 연결 전에는 예시 서비스.
    var visibleProviders: [Provider] {
        isShowingSampleData ? Provider.sampleSet : Provider.shown.filter { hasData($0) }
    }

    /// 화면 위에 보여 줄 오류 문구. 서비스 순서대로.
    var errorMessages: [String] {
        accounts.compactMap { errors[$0.id] }
    }

    /// 이 서비스 첫 계정의 값.
    func snapshot(for provider: Provider) -> UsageSnapshot? {
        snapshots.first { $0.provider == provider }
    }

    func snapshot(account: Account) -> UsageSnapshot? {
        snapshots.first { $0.account == account.id }
    }

    /// 더미 값으로 보여 주는 계정.
    func isDemo(_ account: Account) -> Bool {
        isDeveloperMode && accounts.find(account.id) == nil
    }

    func isConnected(_ provider: Provider) -> Bool {
        connected.contains(provider)
    }

    /// 사용 기록. 연결 전에는 예시 기록.
    func history(for provider: Provider) -> [UsageSample] {
        guard let account = accounts(for: provider).first else { return UsageAnalytics.sampleHistory(provider) }
        return history(account: account)
    }

    /// 계정의 사용 기록. 예시, 더미 계정은 예시 기록.
    func history(account: Account) -> [UsageSample] {
        if isShowingSampleData || isDemo(account) {
            var sample = UsageAnalytics.sampleHistory(account.provider)
            if DebugLaunch.isSparse {
                let cutoff = Date().addingTimeInterval(-5 * 3600)
                sample.removeAll { $0.date > cutoff }
            }
            guard account.id == Self.demoSecond.id else { return sample }
            // 두 번째 더미 계정은 값이 달라 보이게 함.
            return sample.map { UsageSample(date: $0.date, session: $0.session.map { $0 * 0.55 }, weekly: $0.weekly.map { min(1, $0 * 1.3) }, model: $0.model.map { $0 * 0.4 }) }
        }
        // 무료의 3일 제한은 화면에서 흐리게 가려서 적용함. 기록은 전부 넘김.
        return store.history(account: account.id)
    }

    /// 앱이 앞에 있는 동안 갱신 간격. 갱신마다 사용 기록도 남음(UsageStore.historyInterval과 같음).
    /// 1분: 비슷한 Claude 사용량 메뉴 막대 앱이 고를 수 있는 30초~10분 중 중간값. 더 짧으면 서비스가 차단할 위험.
    static let foregroundInterval: TimeInterval = 60
    private var autoRefreshTask: Task<Void, Never>?

    /// 앱이 앞에 있는 동안 `foregroundInterval`마다 갱신. 앱이 뒤로 가면 `stopAutoRefresh`.
    func startAutoRefresh() {
        guard autoRefreshTask == nil else { return }
        autoRefreshTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(Self.foregroundInterval * 1_000_000_000))
                guard !Task.isCancelled, let self else { return }
                await self.refresh()
            }
        }
    }

    func stopAutoRefresh() {
        autoRefreshTask?.cancel()
        autoRefreshTask = nil
    }

    /// - Parameter inBackground: iOS가 뒤에서 깨워 돌리는 갱신. Live Activity는 앱이 앞에 있을 때만 시작할 수 있어,
    ///   새로 띄우지 않고 값만 갱신함. (뒤에서 다시 띄우려 하면 켜져 있던 것만 꺼짐)
    func refresh(inBackground: Bool = false) async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        // 앱을 열거나 새로 고칠 때 iCloud 값도 다시 맞춤.
        applyCloud(Set(CloudSettings.Key.allCases))
        // 조회가 끝나기 전에 앱을 나가도 다시 켜지도록 먼저 확인함.
        if !inBackground { await keepIslandRunning() }

        let targets = accounts
        guard !targets.isEmpty else {
            rebuildSnapshots()
            errors = [:]
            if isDeveloperMode {
                WidgetCenter.shared.reloadAllTimelines()
                await updateIsland()
            }
            if !inBackground { await keepIslandRunning() }
            return
        }

        // 계정마다 따로 조회함. 같은 서비스의 여러 계정도 각자 로그인 값으로 요청함.
        typealias Outcome = (account: Account, result: Result<ProviderResult, Error>)
        let outcomes = await withTaskGroup(of: Outcome.self, returning: [Outcome].self) { group in
            for account in targets {
                guard let credential = CredentialStore.load(account: account.id) else { continue }
                group.addTask {
                    do {
                        let result = try await ProviderFetcher.fetch(account.provider, credential: credential) { updated in
                            CredentialStore.save(updated, account: account.id)
                        }
                        return (account: account, result: .success(result))
                    } catch {
                        return (account: account, result: .failure(error))
                    }
                }
            }
            var collected: [Outcome] = []
            for await outcome in group {
                collected.append(outcome)
            }
            return collected
        }
        for outcome in outcomes {
            apply(outcome.result, for: outcome.account)
        }
        rebuildSnapshots()

        WidgetCenter.shared.reloadAllTimelines()
        await updateIsland()
        guard !inBackground else { return }
        await keepIslandRunning()
        await autoStartIfNeeded()
    }

    private func apply(_ outcome: Result<ProviderResult, Error>, for account: Account) {
        // 조회하는 동안 연결을 해제했으면 결과를 버림.
        guard accounts.find(account.id) != nil else { return }
        let label = accounts.label(account)
        switch outcome {
        case .success(let result):
            let previous = store.snapshots().first { $0.account == account.id }
            var snapshot = result.snapshot
            snapshot.accountID = account.id
            snapshot.accountName = accounts.shortName(account)
            store.save(snapshot)
            errors[account.id] = nil
            noQuotaAccounts.remove(account.id)
            notifyIfNeeded(previous: previous, current: snapshot, account: account)
        case .failure(let error):
            let reason = ((error as? FetchFailure)?.underlying ?? error) as? UsageError
            if reason == .noQuota {
                // 한도를 주지 않는 계정은 빨간 오류 대신 설정 줄에 안내만 둠.
                noQuotaAccounts.insert(account.id)
                errors[account.id] = nil
                return
            }
            noQuotaAccounts.remove(account.id)
            if let failure = error as? FetchFailure {
                var text = Self.message(for: failure.underlying, name: label)
                // 응답 형식 문제는 응답의 키 이름을 붙여서 원인을 좁힐 수 있게 함. 값은 넣지 않음.
                if reason == .unexpectedResponse {
                    text += String(localized: " (응답: \(ClaudeUsageParser.shape(failure.raw)))")
                }
                errors[account.id] = text
            } else {
                errors[account.id] = Self.message(for: error, name: label)
            }
        }
    }

    /// 로그인으로 얻은 연결 값을 저장하고 바로 조회함. 저장하지 못하면 false.
    /// `accountID`가 있으면 그 계정에 다시 로그인하고, 없으면 새 계정을 추가함.
    func connect(_ provider: Provider, credential: ProviderCredential, accountID: String? = nil) async -> Bool {
        if let accountID, let existing = accounts.find(accountID), existing.provider == provider {
            guard CredentialStore.save(credential, account: existing.id) else { return false }
            errors[existing.id] = nil
            await refresh()
            return true
        }
        guard canAddAccount(provider) else { return false }
        // 다른 기기에서 넘어온 계정에 로그인하면 그 ID와 이름을 그대로 씀.
        let pending = accountID.flatMap { pendingAccounts.find($0) }.flatMap { $0.provider == provider ? $0 : nil }
        // 서비스의 첫 계정은 서비스 이름을 ID로 씀.
        let id = pending?.id ?? (accounts.of(provider).isEmpty ? Account.primaryID(provider) : UUID().uuidString)
        guard CredentialStore.save(credential, account: id) else { return false }
        if accounts.isEmpty { snapshots = [] }
        // 더미 값이 들어 있었으면 지움. 실제 값과 섞이지 않게 함.
        store.removeSnapshot(account: id)
        // 같은 ID가 다른 기기에 있으면(서비스의 첫 계정) 그 이름을 따름.
        let name = pending?.name ?? pendingAccounts.find(id)?.name ?? (accounts + pendingAccounts).nextName(provider)
        let account = Account(id: id, provider: provider, name: name)
        accounts = Provider.shown.flatMap { (accounts + [account]).of($0) }
        errors[id] = nil
        pushAccounts(restored: [id])
        await refresh()
        return true
    }

    func disconnect(_ account: Account) {
        CredentialStore.delete(account: account.id)
        store.removeSnapshot(account: account.id)
        store.removeHistory(account: account.id)
        UsageNotifications.cancelReset(account: account.id)
        UsageNotifications.setLastForecastReset(nil, account: account.id)
        accounts.removeAll { $0.id == account.id }
        errors[account.id] = nil
        noQuotaAccounts.remove(account.id)
        pushAccounts(removed: [account.id])
        // 아일랜드가 이 계정을 가리키고 있었으면 그 서비스의 첫 계정으로 돌림.
        var config = islandConfig
        if config.leading.accountID == account.id { config.leading.accountID = nil }
        if config.trailing.accountID == account.id { config.trailing.accountID = nil }
        if var expanded = config.expanded {
            for index in expanded.indices where expanded[index].accountID == account.id { expanded[index].accountID = nil }
            config.expanded = expanded
        }
        islandConfig = config
        rebuildSnapshots()
        WidgetCenter.shared.reloadAllTimelines()
        Task { await updateIsland() }
    }

    /// 계정 이름을 바꿈. 비어 있으면 그대로 둠.
    func rename(_ account: Account, to text: String) {
        guard let name = Account.cleanName(text), let index = accounts.firstIndex(where: { $0.id == account.id }) else { return }
        accounts[index].name = name
        pushAccounts()
        rebuildSnapshots()
        WidgetCenter.shared.reloadAllTimelines()
        Task { await updateIsland() }
    }

    func toggleLiveActivity() async {
        if LiveActivityController.isRunning {
            await LiveActivityController.end()
        } else {
            await LiveActivityController.start(snapshots: snapshots, accounts: displayAccounts, config: islandConfig, single: !isPro)
        }
        isLiveActivityRunning = LiveActivityController.isRunning
        keepIslandOn = isLiveActivityRunning
    }

    /// 켜 둔 Live Activity가 꺼졌거나 시스템이 끝냈거나 오래됐으면 다시 시작함. 첫 실행에도 여기서 켜짐.
    /// iOS는 앱이 앞에 있을 때만 시작을 허용하므로, 앱을 열거나 새로 고칠 때 부름.
    /// 사용량이 없는 쪽은 빈 상태로, 무료는 왼쪽만 시작함.
    private func keepIslandRunning() async {
        if keepIslandOn, LiveActivityController.needsRestart {
            await LiveActivityController.start(snapshots: snapshots, accounts: displayAccounts, config: islandConfig, single: !isPro)
        }
        isLiveActivityRunning = LiveActivityController.isRunning
    }

    /// 고른 쪽 중 사용량이 아직 없는 쪽이 있음. 빈 상태로 시작됨을 안내할 때 씀.
    var islandHasEmptySlot: Bool {
        let state = LiveActivityController.contentState(snapshots: snapshots, accounts: displayAccounts, config: islandConfig, single: !isPro)
        return state.leading.window == nil || (isPro && state.trailing.window == nil)
    }

    /// 알림을 켤 때 권한을 요청함. 거부되면 알림 설정을 다시 끔.
    func requestNotificationPermission() {
        Task {
            let granted = await UsageNotifications.requestAuthorization()
            if !granted {
                alerts.thresholdEnabled = false
                alerts.resetEnabled = false
                alerts.forecastEnabled = false
                isNotificationDenied = true
            }
        }
    }

    private func autoStartIfNeeded() async {
        guard autoStartIsland, !accounts.isEmpty, !LiveActivityController.isRunning else { return }
        let state = LiveActivityController.contentState(snapshots: snapshots, accounts: displayAccounts, config: islandConfig, single: !isPro)
        let highest = max(state.leading.usedFraction, state.trailing.usedFraction)
        guard highest >= Self.autoStartLevel else { return }
        await LiveActivityController.start(snapshots: snapshots, accounts: displayAccounts, config: islandConfig, single: !isPro)
        isLiveActivityRunning = LiveActivityController.isRunning
    }

    private func notifyIfNeeded(previous: UsageSnapshot?, current: UsageSnapshot, account: Account) {
        let label = accounts.label(account)
        guard alerts.isEnabled(current.provider), let session = current.session else { return }
        if alerts.thresholdEnabled {
            let limit = Double(alerts.threshold) / 100
            let before = previous?.session?.usedFraction ?? 0
            if before < limit && session.usedFraction >= limit {
                UsageNotifications.notifyThreshold(account: account, label: label, percent: session.usedPercent, threshold: alerts.threshold)
            }
        }
        if alerts.resetEnabled, let reset = session.resetsAt, session.usedFraction > 0 {
            UsageNotifications.scheduleReset(account: account, label: label, at: reset)
        }
        // 한도 도달 예측은 Pro 기능. 구독이 끝나면 설정이 켜져 있어도 울리지 않음.
        if alerts.forecastEnabled, isPro {
            let hit = Forecast.warningDate(
                window: session,
                windowLength: current.length(.session),
                now: Date(),
                lead: AlertSettings.forecastLead,
                lastWarnedReset: UsageNotifications.lastForecastReset(account: account.id)
            )
            if let hit {
                UsageNotifications.notifyForecast(account: account, label: label, percent: session.usedPercent, hit: hit)
                UsageNotifications.setLastForecastReset(session.resetsAt, account: account.id)
            }
        }
    }

    private static func sampleSnapshots() -> [UsageSnapshot] {
        Provider.sampleSet.map { UsageSnapshot.sample($0) }
    }

    private static func message(for error: Error, name: String) -> String {
        switch error {
        case UsageError.notSignedIn:
            return String(localized: "\(name) 로그인 만료. 설정에서 재연결 필요")
        case UsageError.http(let status):
            return String(localized: "\(name) 조회 실패 (HTTP \(status)). 403이면 서비스 측 차단 가능성")
        case UsageError.unexpectedResponse:
            return String(localized: "\(name) 응답 형식 불일치")
        case UsageError.noQuota:
            return String(localized: "\(name) 계정에 표시 가능한 한도 미제공")
        default:
            return String(localized: "\(name) 네트워크 오류: \(error.localizedDescription)")
        }
    }
}
