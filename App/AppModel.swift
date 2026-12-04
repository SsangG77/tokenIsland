import Foundation
import TokenIslandKit
import WidgetKit

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var snapshots: [UsageSnapshot] = []
    /// 연결된 서비스.
    @Published private(set) var connected: Set<Provider>
    @Published private(set) var isRefreshing = false
    /// 서비스별 마지막 조회 오류.
    @Published private(set) var errors: [Provider: String] = [:]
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
            Task { await LiveActivityController.update(snapshots: snapshots, config: islandConfig, single: !isPro) }
        }
    }

    /// 한도 70%를 넘으면 Live Activity를 자동으로 시작.
    @Published var autoStartIsland: Bool {
        didSet { UserDefaults.standard.set(autoStartIsland, forKey: Self.autoStartKey) }
    }

    @Published var alerts: AlertSettings {
        didSet {
            guard alerts != oldValue else { return }
            alerts.save()
            if !alerts.resetEnabled {
                Provider.shown.forEach { UsageNotifications.cancelReset(provider: $0) }
            }
        }
    }

    static let autoStartLevel = 0.7
    /// 무료에서 연결할 수 있는 서비스 수.
    static let freeConnectionLimit = 2
    private static let developerKey = "developer.mode.v1"
    private static let autoStartKey = "island.autoStart.v1"

    private let store = SharedStore.make()
    /// 결제. 페이월이 직접 봄.
    let purchases = PurchaseStore()

    init() {
        CredentialStore.migrateLegacyClaude()
        let linked = Set(Provider.shown.filter { CredentialStore.load($0) != nil })
        connected = linked
        isDeveloperMode = BuildChannel.isTestFlight && UserDefaults.standard.bool(forKey: Self.developerKey)
        hasPurchase = purchases.isEntitled
        islandConfig = store.islandConfig
        autoStartIsland = UserDefaults.standard.bool(forKey: Self.autoStartKey)
        alerts = AlertSettings.load()
        rebuildSnapshots()
        syncWidgetFlags()
        purchases.onChange = { [weak self] isEntitled in
            self?.purchaseChanged(isEntitled)
        }
    }

    /// 유료 기능을 쓸 수 있는지. 구매했거나 개발자 모드일 때.
    var isPro: Bool { hasPurchase || isDeveloperMode }

    private func purchaseChanged(_ isEntitled: Bool) {
        hasPurchase = isEntitled
        syncWidgetFlags()
        WidgetCenter.shared.reloadAllTimelines()
        Task { await LiveActivityController.update(snapshots: snapshots, config: islandConfig, single: !isPro) }
    }

    /// 이 서비스를 새로 연결할 수 있는지. 무료는 2개까지.
    func canConnect(_ provider: Provider) -> Bool {
        isPro || connected.contains(provider) || connected.count < Self.freeConnectionLimit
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
        Task { await LiveActivityController.update(snapshots: snapshots, config: islandConfig, single: !isPro) }
    }

    /// 위젯이 읽는 Pro, 개발자 모드 값을 저장소에 씀.
    private func syncWidgetFlags() {
        store.isPro = isPro
        store.isDeveloperMode = isDeveloperMode
    }

    /// 연결된 서비스가 없으면 화면 확인용 예시 값을 보여 줌.
    var isShowingSampleData: Bool { connected.isEmpty && !isDeveloperMode }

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
        for provider in Provider.shown where !connected.contains(provider) {
            if isDeveloperMode {
                store.save(.sample(provider), recordsHistory: false)
            } else {
                store.removeSnapshot(for: provider)
            }
        }
        if isShowingSampleData {
            snapshots = Self.sampleSnapshots()
        } else {
            snapshots = store.snapshots().filter { hasData($0.provider) }
        }
    }

    /// 화면에서 고를 수 있는 서비스. 연결 전에는 예시 서비스.
    var visibleProviders: [Provider] {
        isShowingSampleData ? Provider.sampleSet : Provider.shown.filter { hasData($0) }
    }

    /// 화면 위에 보여 줄 오류 문구. 서비스 순서대로.
    var errorMessages: [String] {
        Provider.shown.compactMap { errors[$0] }
    }

    func snapshot(for provider: Provider) -> UsageSnapshot? {
        snapshots.first { $0.provider == provider }
    }

    func isConnected(_ provider: Provider) -> Bool {
        connected.contains(provider)
    }

    /// 사용 기록. 연결 전에는 예시 기록.
    func history(for provider: Provider) -> [UsageSample] {
        if isShowingSampleData || isDemo(provider) {
            return UsageAnalytics.sampleHistory(provider)
        }
        // 무료의 3일 제한은 화면에서 흐리게 가려서 적용함. 기록은 전부 넘김.
        return store.history(for: provider)
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        let targets = Provider.shown.filter { connected.contains($0) }
        guard !targets.isEmpty else {
            rebuildSnapshots()
            errors = [:]
            if isDeveloperMode {
                WidgetCenter.shared.reloadAllTimelines()
                await LiveActivityController.update(snapshots: snapshots, config: islandConfig, single: !isPro)
            }
            return
        }

        typealias Outcome = (provider: Provider, result: Result<ProviderResult, Error>)
        let outcomes = await withTaskGroup(of: Outcome.self, returning: [Outcome].self) { group in
            for provider in targets {
                guard let credential = CredentialStore.load(provider) else { continue }
                group.addTask {
                    do {
                        let result = try await ProviderFetcher.fetch(provider, credential: credential)
                        return (provider: provider, result: .success(result))
                    } catch {
                        return (provider: provider, result: .failure(error))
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
            apply(outcome.result, for: outcome.provider)
        }
        rebuildSnapshots()

        WidgetCenter.shared.reloadAllTimelines()
        await LiveActivityController.update(snapshots: snapshots, config: islandConfig, single: !isPro)
        await autoStartIfNeeded()
    }

    private func apply(_ outcome: Result<ProviderResult, Error>, for provider: Provider) {
        // 조회하는 동안 연결을 해제했으면 결과를 버림.
        guard connected.contains(provider) else { return }
        switch outcome {
        case .success(let result):
            let previous = store.snapshots().first { $0.provider == provider }
            store.save(result.snapshot)
            errors[provider] = nil
            notifyIfNeeded(previous: previous, current: result.snapshot)
        case .failure(let error):
            if let failure = error as? FetchFailure {
                errors[provider] = Self.message(for: failure.underlying, provider: provider)
            } else {
                errors[provider] = Self.message(for: error, provider: provider)
            }
        }
    }

    /// 로그인으로 얻은 연결 값을 저장하고 바로 조회함. 저장하지 못하면 false.
    func connect(_ provider: Provider, credential: ProviderCredential) async -> Bool {
        guard canConnect(provider), CredentialStore.save(credential, for: provider) else { return false }
        if connected.isEmpty { snapshots = [] }
        // 더미 값이 들어 있었으면 지움. 실제 값과 섞이지 않게 함.
        if isDemo(provider) { store.removeSnapshot(for: provider) }
        connected.insert(provider)
        errors[provider] = nil
        await refresh()
        return true
    }

    func disconnect(_ provider: Provider) {
        CredentialStore.delete(provider)
        store.removeSnapshot(for: provider)
        store.removeHistory(for: provider)
        UsageNotifications.cancelReset(provider: provider)
        connected.remove(provider)
        errors[provider] = nil
        rebuildSnapshots()
        WidgetCenter.shared.reloadAllTimelines()
    }

    func toggleLiveActivity() async {
        if LiveActivityController.isRunning {
            await LiveActivityController.end()
        } else {
            await LiveActivityController.start(snapshots: snapshots, config: islandConfig, single: !isPro)
        }
        isLiveActivityRunning = LiveActivityController.isRunning
    }

    /// 고른 쪽 중 사용량이 아직 없는 쪽이 있음. 빈 상태로 시작됨을 안내할 때 씀.
    var islandHasEmptySlot: Bool {
        let state = LiveActivityController.contentState(snapshots: snapshots, config: islandConfig, single: !isPro)
        return state.leading.window == nil || (isPro && state.trailing.window == nil)
    }

    /// 알림을 켤 때 권한을 요청함. 거부되면 알림 설정을 다시 끔.
    func requestNotificationPermission() {
        Task {
            let granted = await UsageNotifications.requestAuthorization()
            if !granted {
                alerts.thresholdEnabled = false
                alerts.resetEnabled = false
                isNotificationDenied = true
            }
        }
    }

    private func autoStartIfNeeded() async {
        guard autoStartIsland, !connected.isEmpty, !LiveActivityController.isRunning else { return }
        let state = LiveActivityController.contentState(snapshots: snapshots, config: islandConfig, single: !isPro)
        let highest = max(state.leading.usedFraction, state.trailing.usedFraction)
        guard highest >= Self.autoStartLevel else { return }
        await LiveActivityController.start(snapshots: snapshots, config: islandConfig, single: !isPro)
        isLiveActivityRunning = LiveActivityController.isRunning
    }

    private func notifyIfNeeded(previous: UsageSnapshot?, current: UsageSnapshot) {
        guard alerts.isEnabled(current.provider), let session = current.session else { return }
        if alerts.thresholdEnabled {
            let limit = Double(alerts.threshold) / 100
            let before = previous?.session?.usedFraction ?? 0
            if before < limit && session.usedFraction >= limit {
                UsageNotifications.notifyThreshold(provider: current.provider, percent: session.usedPercent, threshold: alerts.threshold)
            }
        }
        if alerts.resetEnabled, let reset = session.resetsAt, session.usedFraction > 0 {
            UsageNotifications.scheduleReset(provider: current.provider, at: reset)
        }
    }

    private static func sampleSnapshots() -> [UsageSnapshot] {
        Provider.sampleSet.map { UsageSnapshot.sample($0) }
    }

    private static func message(for error: Error, provider: Provider) -> String {
        let name = provider.displayName
        switch error {
        case UsageError.notSignedIn:
            return "\(name) 로그인이 만료됨. 설정에서 다시 연결 필요."
        case UsageError.http(let status):
            return "\(name) 조회 실패 (HTTP \(status)). 403이면 서비스 쪽 차단일 수 있음."
        case UsageError.unexpectedResponse:
            return "\(name) 응답 형식이 예상과 다름."
        case UsageError.noQuota:
            return "\(name) 계정에 표시할 한도가 없음."
        default:
            return "\(name) 네트워크 오류: \(error.localizedDescription)"
        }
    }
}
