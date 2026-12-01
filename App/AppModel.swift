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
    /// 서비스별 마지막 사용량 응답 원문. 필드 확인 화면에서 보여 줌.
    @Published private(set) var lastResponses: [Provider: String] = [:]
    @Published private(set) var isLiveActivityRunning = LiveActivityController.isRunning
    /// 알림 권한이 거부됨. 알림 화면에서 안내함.
    @Published var isNotificationDenied = false

    @Published var islandConfig: IslandConfig {
        didSet {
            guard islandConfig != oldValue else { return }
            store.islandConfig = islandConfig
            Task { await LiveActivityController.update(snapshots: snapshots, config: islandConfig) }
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
                Provider.allCases.forEach { UsageNotifications.cancelReset(provider: $0) }
            }
        }
    }

    static let autoStartLevel = 0.7
    private static let autoStartKey = "island.autoStart.v1"

    private let store = SharedStore.make()

    init() {
        CredentialStore.migrateLegacyClaude()
        let linked = Set(Provider.allCases.filter { CredentialStore.load($0) != nil })
        connected = linked
        islandConfig = store.islandConfig
        autoStartIsland = UserDefaults.standard.bool(forKey: Self.autoStartKey)
        alerts = AlertSettings.load()
        snapshots = linked.isEmpty ? Self.sampleSnapshots() : store.snapshots().filter { linked.contains($0.provider) }
    }

    /// 연결된 서비스가 없으면 화면 확인용 예시 값을 보여 줌.
    var isShowingSampleData: Bool { connected.isEmpty }

    /// 화면에서 고를 수 있는 서비스. 연결 전에는 예시 서비스.
    var visibleProviders: [Provider] {
        isShowingSampleData ? Provider.sampleSet : Provider.allCases.filter { connected.contains($0) }
    }

    /// 화면 위에 보여 줄 오류 문구. 서비스 순서대로.
    var errorMessages: [String] {
        Provider.allCases.compactMap { errors[$0] }
    }

    func snapshot(for provider: Provider) -> UsageSnapshot? {
        snapshots.first { $0.provider == provider }
    }

    func isConnected(_ provider: Provider) -> Bool {
        connected.contains(provider)
    }

    /// 사용 기록. 연결 전에는 예시 기록.
    func history(for provider: Provider) -> [UsageSample] {
        if isShowingSampleData {
            return UsageAnalytics.sampleHistory(provider)
        }
        return store.history(for: provider)
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        let targets = Provider.allCases.filter { connected.contains($0) }
        guard !targets.isEmpty else {
            snapshots = Self.sampleSnapshots()
            errors = [:]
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
        snapshots = store.snapshots().filter { connected.contains($0.provider) }

        WidgetCenter.shared.reloadAllTimelines()
        await LiveActivityController.update(snapshots: snapshots, config: islandConfig)
        await autoStartIfNeeded()
    }

    private func apply(_ outcome: Result<ProviderResult, Error>, for provider: Provider) {
        // 조회하는 동안 연결을 해제했으면 결과를 버림.
        guard connected.contains(provider) else { return }
        switch outcome {
        case .success(let result):
            let previous = store.snapshots().first { $0.provider == provider }
            store.save(result.snapshot)
            lastResponses[provider] = String(data: result.raw, encoding: .utf8)
            errors[provider] = nil
            notifyIfNeeded(previous: previous, current: result.snapshot)
        case .failure(let error):
            if let failure = error as? FetchFailure {
                // 해석에 실패한 응답도 확인 화면에서 볼 수 있게 남김.
                lastResponses[provider] = String(decoding: failure.raw.prefix(20_000), as: UTF8.self)
                errors[provider] = Self.message(for: failure.underlying, provider: provider)
            } else {
                errors[provider] = Self.message(for: error, provider: provider)
            }
        }
    }

    /// 로그인으로 얻은 연결 값을 저장하고 바로 조회함. 저장하지 못하면 false.
    func connect(_ provider: Provider, credential: ProviderCredential) async -> Bool {
        guard CredentialStore.save(credential, for: provider) else { return false }
        if connected.isEmpty { snapshots = [] }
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
        lastResponses[provider] = nil
        errors[provider] = nil
        snapshots = connected.isEmpty
            ? Self.sampleSnapshots()
            : store.snapshots().filter { connected.contains($0.provider) }
        WidgetCenter.shared.reloadAllTimelines()
    }

    func toggleLiveActivity() async {
        if LiveActivityController.isRunning {
            await LiveActivityController.end()
        } else {
            await LiveActivityController.start(snapshots: snapshots, config: islandConfig)
        }
        isLiveActivityRunning = LiveActivityController.isRunning
    }

    var canStartLiveActivity: Bool {
        LiveActivityController.contentState(snapshots: snapshots, config: islandConfig) != nil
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
        guard autoStartIsland, !connected.isEmpty, !LiveActivityController.isRunning,
              let state = LiveActivityController.contentState(snapshots: snapshots, config: islandConfig) else { return }
        let highest = max(state.leading.window.usedFraction, state.trailing.window.usedFraction)
        guard highest >= Self.autoStartLevel else { return }
        await LiveActivityController.start(snapshots: snapshots, config: islandConfig)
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
            return "\(name) 응답 형식이 예상과 다름. 설정의 응답 원문 화면 참고."
        case UsageError.noQuota:
            return "\(name) 계정에 표시할 한도가 없음."
        default:
            return "\(name) 네트워크 오류: \(error.localizedDescription)"
        }
    }
}
