import Foundation
import TokenIslandKit
import WidgetKit

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var snapshots: [UsageSnapshot] = []
    @Published private(set) var isClaudeConnected: Bool
    @Published private(set) var isRefreshing = false
    @Published private(set) var errorMessage: String?
    /// 마지막 Claude 사용량 응답 원문. 필드 확인 화면에서 보여 줌.
    @Published private(set) var lastClaudeResponse: String?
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
        isClaudeConnected = Keychain.get(ClaudeUsageProvider.keychainKey) != nil
        islandConfig = store.islandConfig
        autoStartIsland = UserDefaults.standard.bool(forKey: Self.autoStartKey)
        alerts = AlertSettings.load()
        snapshots = store.snapshots()
        if snapshots.isEmpty && !isClaudeConnected {
            snapshots = Self.sampleSnapshots()
        }
    }

    /// 연결된 서비스가 없으면 화면 확인용 예시 값을 보여 줌.
    var isShowingSampleData: Bool { !isClaudeConnected }

    func snapshot(for provider: Provider) -> UsageSnapshot? {
        snapshots.first { $0.provider == provider }
    }

    func isConnected(_ provider: Provider) -> Bool {
        provider == .claude && isClaudeConnected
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

        guard let sessionKey = Keychain.get(ClaudeUsageProvider.keychainKey) else {
            snapshots = Self.sampleSnapshots()
            errorMessage = nil
            return
        }

        let previous = store.snapshots().first { $0.provider == .claude }
        do {
            let result = try await ClaudeUsageProvider(sessionKey: sessionKey).fetch()
            store.save(result.snapshot)
            snapshots = store.snapshots()
            lastClaudeResponse = String(data: result.rawUsage, encoding: .utf8)
            errorMessage = nil
            notifyIfNeeded(previous: previous, current: result.snapshot)
        } catch {
            snapshots = store.snapshots()
            errorMessage = Self.message(for: error)
        }

        WidgetCenter.shared.reloadAllTimelines()
        await LiveActivityController.update(snapshots: snapshots, config: islandConfig)
        await autoStartIfNeeded()
    }

    /// 로그인으로 얻은 세션 값을 저장하고 바로 조회함. 값이 올바르지 않으면 false.
    func connectClaude(sessionKey: String) async -> Bool {
        guard let value = ClaudeUsageProvider.sanitize(sessionKey),
              Keychain.set(value, for: ClaudeUsageProvider.keychainKey) else { return false }
        isClaudeConnected = true
        snapshots = []
        await refresh()
        return true
    }

    func disconnectClaude() {
        Keychain.delete(ClaudeUsageProvider.keychainKey)
        store.removeSnapshot(for: .claude)
        store.removeHistory(for: .claude)
        UsageNotifications.cancelReset(provider: .claude)
        isClaudeConnected = false
        lastClaudeResponse = nil
        errorMessage = nil
        snapshots = Self.sampleSnapshots()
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
        guard autoStartIsland, isClaudeConnected, !LiveActivityController.isRunning,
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
        Provider.allCases.map { UsageSnapshot.sample($0) }
    }

    private static func message(for error: Error) -> String {
        switch error {
        case UsageError.notSignedIn:
            "Claude 로그인이 만료됨. 설정에서 다시 연결 필요."
        case UsageError.http(let status):
            "Claude 조회 실패 (HTTP \(status)). 403이면 서비스 쪽 차단일 수 있음."
        case UsageError.unexpectedResponse:
            "Claude 응답 형식이 예상과 다름. 설정의 응답 원문 화면 참고."
        default:
            "네트워크 오류: \(error.localizedDescription)"
        }
    }
}
