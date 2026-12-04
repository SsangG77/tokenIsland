import ActivityKit
import Foundation
import TokenIslandKit

enum LiveActivityController {
    static var isRunning: Bool {
        !Activity<UsageActivityAttributes>.activities.isEmpty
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
        return .init(leading: leading, trailing: trailing, updatedAt: Date(), mode: config.valueMode, single: single)
    }

    @discardableResult
    static func start(snapshots: [UsageSnapshot], accounts: [Account], config: IslandConfig, single: Bool) async -> Bool {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return false }
        let state = contentState(snapshots: snapshots, accounts: accounts, config: config, single: single)
        await end()
        // pushType: .token 은 서버 푸시 갱신을 붙일 때 켬.
        let activity = try? Activity<UsageActivityAttributes>.request(
            attributes: UsageActivityAttributes(),
            content: .init(state: state, staleDate: nil)
        )
        return activity != nil
    }

    static func update(snapshots: [UsageSnapshot], accounts: [Account], config: IslandConfig, single: Bool) async {
        let state = contentState(snapshots: snapshots, accounts: accounts, config: config, single: single)
        for activity in Activity<UsageActivityAttributes>.activities {
            await activity.update(.init(state: state, staleDate: nil))
        }
    }

    static func end() async {
        for activity in Activity<UsageActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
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
