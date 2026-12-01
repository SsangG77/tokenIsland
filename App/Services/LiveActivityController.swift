import ActivityKit
import Foundation
import TokenIslandKit

enum LiveActivityController {
    static var isRunning: Bool {
        !Activity<UsageActivityAttributes>.activities.isEmpty
    }

    /// 설정한 구성에 맞는 값이 모두 있을 때만 상태를 만듦. `single`이면 왼쪽만 씀.
    static func contentState(snapshots: [UsageSnapshot], config: IslandConfig, single: Bool) -> UsageActivityAttributes.ContentState? {
        guard let leading = slotState(config.leading, in: snapshots) else { return nil }
        if single {
            return .init(leading: leading, trailing: leading, updatedAt: Date(), mode: config.valueMode, single: true)
        }
        guard let trailing = slotState(config.trailing, in: snapshots) else { return nil }
        return .init(leading: leading, trailing: trailing, updatedAt: Date(), mode: config.valueMode, single: false)
    }

    @discardableResult
    static func start(snapshots: [UsageSnapshot], config: IslandConfig, single: Bool) async -> Bool {
        guard ActivityAuthorizationInfo().areActivitiesEnabled,
              let state = contentState(snapshots: snapshots, config: config, single: single) else { return false }
        await end()
        // pushType: .token 은 서버 푸시 갱신을 붙일 때 켬.
        let activity = try? Activity<UsageActivityAttributes>.request(
            attributes: UsageActivityAttributes(),
            content: .init(state: state, staleDate: nil)
        )
        return activity != nil
    }

    static func update(snapshots: [UsageSnapshot], config: IslandConfig, single: Bool) async {
        guard let state = contentState(snapshots: snapshots, config: config, single: single) else { return }
        for activity in Activity<UsageActivityAttributes>.activities {
            await activity.update(.init(state: state, staleDate: nil))
        }
    }

    static func end() async {
        for activity in Activity<UsageActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    private static func slotState(_ slot: IslandSlot, in snapshots: [UsageSnapshot]) -> UsageActivityAttributes.SlotState? {
        guard let window = snapshots.first(where: { $0.provider == slot.provider })?.window(slot.kind) else { return nil }
        return .init(slot: slot, window: window)
    }
}
