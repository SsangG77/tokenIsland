import ActivityKit
import Foundation
import TokenIslandKit

enum LiveActivityController {
    /// 기본 구성: 왼쪽 Claude 세션, 오른쪽 Claude 주간. 설정 화면이 생기면 사용자 선택으로 바꿈.
    static let defaultSlots = (
        leading: IslandSlot(provider: .claude, kind: .session),
        trailing: IslandSlot(provider: .claude, kind: .weekly)
    )

    static func start(snapshots: [UsageSnapshot]) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled,
              let leading = slotState(defaultSlots.leading, in: snapshots),
              let trailing = slotState(defaultSlots.trailing, in: snapshots) else { return }

        let state = UsageActivityAttributes.ContentState(leading: leading, trailing: trailing, updatedAt: .now)
        for activity in Activity<UsageActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        // pushType: .token 은 서버 푸시 갱신을 붙일 때 켬.
        _ = try? Activity<UsageActivityAttributes>.request(attributes: UsageActivityAttributes(), content: .init(state: state, staleDate: nil))
    }

    private static func slotState(_ slot: IslandSlot, in snapshots: [UsageSnapshot]) -> UsageActivityAttributes.SlotState? {
        guard let window = snapshots.first(where: { $0.provider == slot.provider })?.window(slot.kind) else { return nil }
        return .init(slot: slot, window: window)
    }
}
