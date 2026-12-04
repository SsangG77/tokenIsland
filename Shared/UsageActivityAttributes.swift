import ActivityKit
import Foundation
import TokenIslandKit

/// Live Activity 데이터. 앱과 위젯 확장이 같이 씀.
struct UsageActivityAttributes: ActivityAttributes {
    struct SlotState: Codable, Hashable {
        var slot: IslandSlot
        /// 사용량 값. 아직 사용량이 없으면 nil이고 빈 상태로 보여 줌.
        var window: LimitWindow?

        /// 값이 없으면 0으로 봄. 경고, 자동 시작 비교에 씀.
        var usedFraction: Double { window?.usedFraction ?? 0 }
    }

    struct ContentState: Codable, Hashable {
        /// 다이나믹 아일랜드 왼쪽.
        var leading: SlotState
        /// 다이나믹 아일랜드 오른쪽.
        var trailing: SlotState
        var updatedAt: Date
        /// 표시 값. 없으면 사용률.
        var mode: IslandValueMode?
        /// true면 왼쪽만 값을 보여 주고 오른쪽은 잠금 표시 (무료). 없으면 양쪽.
        var single: Bool?
    }
}
