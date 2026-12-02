import ActivityKit
import Foundation
import TokenIslandKit

/// Live Activity 데이터. 앱과 위젯 확장이 같이 씀.
struct UsageActivityAttributes: ActivityAttributes {
    struct SlotState: Codable, Hashable {
        var slot: IslandSlot
        var window: LimitWindow
    }

    struct ContentState: Codable, Hashable {
        /// 다이나믹 아일랜드 왼쪽.
        var leading: SlotState
        /// 다이나믹 아일랜드 오른쪽.
        var trailing: SlotState
        var updatedAt: Date
        /// 표시 값. 없으면 사용률.
        var mode: IslandValueMode?
        /// true면 왼쪽만 보여 줌 (무료). 없으면 양쪽.
        var single: Bool?
    }
}
