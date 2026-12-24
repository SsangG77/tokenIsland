import ActivityKit
import Foundation
import TokenIslandKit

enum LiveActivityController {
    /// 시작한 지 이 시간이 넘으면 앱을 열 때 새로 띄움.
    /// iOS는 Live Activity를 시작 8시간 뒤에 끝내므로, 앱을 열 때마다 남은 시간을 넉넉히 되돌려 둠.
    static let renewAfter: TimeInterval = 4 * 3600
    private static let startedAtKey = "liveActivityStartedAt"

    /// 지금 살아 있는 Live Activity가 있는지.
    /// 시스템이 끝낸 것(8시간 경과)은 잠금화면에 한동안 남아 목록에도 있으므로 상태로 구분함.
    static var isRunning: Bool {
        Activity<UsageActivityAttributes>.activities.contains(where: isAlive)
    }

    /// 화면에 떠 있는 상태. staleDate(세션 초기화 시각)가 지나면 .stale이 되지만 계속 떠 있으므로 갱신 대상에 넣음.
    private static func isAlive(_ activity: Activity<UsageActivityAttributes>) -> Bool {
        activity.activityState == .active || activity.activityState == .stale
    }

    /// 꺼졌거나, 시스템이 끝냈거나, 시작한 지 오래돼 곧 끝날 상태. 앱이 앞에 있을 때 새로 띄워야 함.
    static var needsRestart: Bool {
        guard isRunning else { return true }
        guard let startedAt = UserDefaults.standard.object(forKey: startedAtKey) as? Date else { return true }
        return Date().timeIntervalSince(startedAt) >= renewAfter
    }

    /// 설정한 구성에 맞는 값이 모두 있을 때만 상태를 만듦. `single`이면 왼쪽만 씀.
    /// 사용량이 아직 없는 쪽도 빈 상태로 만듦. 사용량이 생기면 update로 채워짐.
    static func contentState(snapshots: [UsageSnapshot], accounts: [Account], config: IslandConfig, single: Bool) -> UsageActivityAttributes.ContentState {
        var leading = slotState(config.leading, in: snapshots, accounts: accounts)
        // 무료는 오른쪽 값을 넣지 않음. 위젯에서 잠금 표시로 그림.
        var trailing = single ? .init(slot: config.trailing, window: nil) : slotState(config.trailing, in: snapshots, accounts: accounts)
        // 양쪽이 같은 서비스의 다른 계정이면 계정 번호만 남김. 그 외에는 색으로 구분하므로 번호 없음.
        if !single, leading.slot.provider == trailing.slot.provider,
           let left = leading.accountID, let right = trailing.accountID, left != right {
            leading.accountNumber = number(of: left, provider: leading.slot.provider, in: accounts)
            trailing.accountNumber = number(of: right, provider: trailing.slot.provider, in: accounts)
        }
        // 펼친 화면 3칸. 무료는 첫 칸만 값을 넣고 나머지는 잠금으로 그림.
        let expanded = config.expandedSlots.enumerated().map { index, slot in
            single && index > 0 ? .init(slot: slot, window: nil) : slotState(slot, in: snapshots, accounts: accounts)
        }
        return .init(leading: leading, trailing: trailing, updatedAt: Date(), mode: config.valueMode, single: single, expanded: expanded)
    }

    @discardableResult
    static func start(snapshots: [UsageSnapshot], accounts: [Account], config: IslandConfig, single: Bool) async -> Bool {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return false }
        let state = contentState(snapshots: snapshots, accounts: accounts, config: config, single: single)
        await end()
        // pushType: .token 은 서버 푸시 갱신을 붙일 때 켬.
        let activity = try? Activity<UsageActivityAttributes>.request(
            attributes: UsageActivityAttributes(),
            content: .init(state: state, staleDate: staleDate(for: state))
        )
        if activity != nil {
            UserDefaults.standard.set(Date(), forKey: startedAtKey)
        }
        return activity != nil
    }

    static func update(snapshots: [UsageSnapshot], accounts: [Account], config: IslandConfig, single: Bool) async {
        let state = contentState(snapshots: snapshots, accounts: accounts, config: config, single: single)
        for activity in Activity<UsageActivityAttributes>.activities where isAlive(activity) {
            await activity.update(.init(state: state, staleDate: staleDate(for: state)))
        }
    }

    /// 가장 가까운 초기화 시각(5시간, 주간, 모델별 모두). 이때 시스템이 아일랜드와 잠금화면을 다시 그림.
    /// 다시 그릴 때 위젯이 지난 쪽을 0%로 바꾸므로(`ContentState.resolved`), 앱이 꺼져 있어도 재충전이 보임.
    /// 시:분 카운트다운도 이때 "0:00"으로 멈춤 (초기화 시각이 지나면 숫자가 다시 올라가기 때문).
    static func staleDate(for state: UsageActivityAttributes.ContentState) -> Date? {
        let now = Date()
        return ([state.leading, state.trailing] + (state.expanded ?? []))
            .compactMap { $0.window?.resetsAt }
            .filter { $0 > now }
            .min()
    }

    static func end() async {
        for activity in Activity<UsageActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        UserDefaults.standard.removeObject(forKey: startedAtKey)
    }

    /// 한쪽 값. 계정 지정이 없거나 지워진 계정이면 그 서비스의 첫 계정을 씀.
    /// 같은 서비스에 계정이 여러 개일 때만 계정 이름을 넣음.
    private static func slotState(_ slot: IslandSlot, in snapshots: [UsageSnapshot], accounts: [Account]) -> UsageActivityAttributes.SlotState {
        guard let account = accounts.resolve(slot) else {
            return .init(slot: slot, window: snapshots.first(where: { $0.provider == slot.provider })?.window(slot.kind))
        }
        let snapshot = snapshots.first { $0.account == account.id }
        return .init(slot: slot, window: snapshot?.window(slot.kind), accountName: accounts.shortName(account), accountID: account.id)
    }

    /// 서비스 안에서 몇 번째 계정인지 (1부터).
    private static func number(of accountID: String, provider: Provider, in accounts: [Account]) -> Int? {
        accounts.of(provider).firstIndex { $0.id == accountID }.map { $0 + 1 }
    }
}
