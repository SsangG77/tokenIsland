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
    @Published var islandConfig: IslandConfig {
        didSet {
            guard islandConfig != oldValue else { return }
            store.islandConfig = islandConfig
            Task { await LiveActivityController.update(snapshots: snapshots, config: islandConfig) }
        }
    }

    private let store = SharedStore.make()

    init() {
        isClaudeConnected = Keychain.get(ClaudeUsageProvider.keychainKey) != nil
        islandConfig = store.islandConfig
        snapshots = store.snapshots()
    }

    /// 연결된 서비스가 없으면 화면 확인용 예시 값을 보여 줌.
    var isShowingSampleData: Bool { !isClaudeConnected }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        guard let sessionKey = Keychain.get(ClaudeUsageProvider.keychainKey) else {
            snapshots = Provider.allCases.map { UsageSnapshot.sample($0) }
            errorMessage = nil
            return
        }

        do {
            let result = try await ClaudeUsageProvider(sessionKey: sessionKey).fetch()
            store.save(result.snapshot)
            snapshots = store.snapshots()
            lastClaudeResponse = String(data: result.rawUsage, encoding: .utf8)
            errorMessage = nil
        } catch {
            snapshots = store.snapshots()
            errorMessage = Self.message(for: error)
        }

        WidgetCenter.shared.reloadAllTimelines()
        await LiveActivityController.update(snapshots: snapshots, config: islandConfig)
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
        isClaudeConnected = false
        lastClaudeResponse = nil
        errorMessage = nil
        snapshots = Provider.allCases.map { UsageSnapshot.sample($0) }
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

    private static func message(for error: Error) -> String {
        switch error {
        case UsageError.notSignedIn:
            "Claude 로그인이 만료됨. 설정에서 다시 연결 필요."
        case UsageError.http(let status):
            "Claude 조회 실패 (HTTP \(status)). 403이면 서비스 쪽 차단일 수 있음."
        case UsageError.unexpectedResponse:
            "Claude 응답 형식이 예상과 다름. 설정의 응답 확인 화면 참고."
        default:
            "네트워크 오류: \(error.localizedDescription)"
        }
    }
}
