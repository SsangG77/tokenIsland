import ActivityKit
import Foundation
import TokenIslandKit

/// Live Activity 데이터. 앱과 위젯 확장이 같이 씀.
struct UsageActivityAttributes: ActivityAttributes {
    struct SlotState: Codable, Hashable {
        var slot: IslandSlot
        /// 사용량 값. 아직 사용량이 없으면 nil이고 빈 상태로 보여 줌.
        var window: LimitWindow?
        /// 계정 이름. 같은 서비스에 계정이 여러 개일 때만 있음.
        var accountName: String?
        /// 계정 번호(1부터). 같은 서비스에 계정이 여러 개일 때만 있음.
        /// AI 아이콘 오른쪽 아래에 보여 줌.
        var accountNumber: Int?
        /// 사용자가 정한 계정 이름. AI 아이콘 옆에 씀.
        var customName: String?
        /// 계정 판별용 ID. 화면에는 쓰지 않음.
        var accountID: String?

        /// 서비스 이름과 계정 이름. 예: "Claude (회사)".
        var title: String {
            guard let name = accountName, !name.isEmpty else { return slot.provider.displayName }
            return "\(slot.provider.displayName) (\(name))"
        }

        /// AI 아이콘 옆에 쓰는 이름. 계정 이름만 쓰고, 이름이 없을 때만 AI 이름.
        var iconSideName: String { customName ?? slot.provider.displayName }

        /// 값이 없으면 0으로 봄. 경고, 자동 시작 비교에 씀.
        var usedFraction: Double { window?.usedFraction ?? 0 }

        /// 사용 속도(여유, 적정, 초과). 값이 없으면 nil.
        func pace(now: Date = Date()) -> UsagePace? {
            window.map { UsagePace.of(window: $0, provider: slot.provider, kind: slot.kind, now: now) }
        }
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
        /// 꾹 눌러 펼쳤을 때 보일 3칸(왼쪽, 가운데, 오른쪽). 무료는 첫 칸만 값이 있음.
        /// 예전 상태에는 없음. 없으면 접힌 양쪽으로 펼친 화면을 그림.
        var expanded: [SlotState]?
    }
}

extension UsageActivityAttributes.SlotState {
    /// 초기화 시각이 지났으면 사용률 0으로 본 값.
    func resolved(at now: Date) -> Self {
        var copy = self
        copy.window = window?.resolved(at: now)
        return copy
    }
}

extension UsageActivityAttributes.ContentState {
    /// 그리는 시점에 초기화가 지난 쪽을 0으로 바꾼 값.
    /// 앱이 꺼져 있어도 초기화 시각(staleDate)에 시스템이 다시 그리므로, 그때 재충전이 바로 보임.
    /// - Parameter isStale: 시스템이 staleDate가 지났다고 알린 상태. staleDate는 가장 가까운 초기화 시각이므로,
    ///   다시 그리는 시각이 조금 이르거나 시계가 어긋나도 그 초기화는 지난 것으로 봄.
    func resolved(at now: Date, isStale: Bool) -> Self {
        guard isStale, let nearest = resetDates.min(), nearest > now else { return resolved(at: now) }
        return resolved(at: nearest)
    }

    /// 모든 칸의 초기화 시각.
    var resetDates: [Date] {
        ([leading, trailing] + (expanded ?? [])).compactMap { $0.window?.resetsAt }
    }

    func resolved(at now: Date) -> Self {
        var copy = self
        copy.leading = leading.resolved(at: now)
        copy.trailing = trailing.resolved(at: now)
        copy.expanded = expanded?.map { $0.resolved(at: now) }
        return copy
    }
}
