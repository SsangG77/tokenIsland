import SwiftUI
import TokenIslandKit

/// 개발 시뮬레이터 빌드 전용 (`-debugLockCard YES`). 잠금화면 Live Activity 카드를
/// 실제 잠금화면 폭(408pt)으로 세 가지 상태를 띄움: Pro 양쪽, 무료(오른쪽 자물쇠), 한도 임박 줄.
struct DebugLockCardGallery: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x2F7D74), Color(hex: 0x1D3F8F)], startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
            VStack(spacing: 18) {
                card(Self.state(left: 0.72, right: 0.41, single: false))
                card(Self.state(left: 0.72, right: 0.41, single: true))
                card(Self.state(left: 0.93, right: 0.41, single: false))
            }
        }
    }

    private func card(_ state: UsageActivityAttributes.ContentState) -> some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return LockScreenCard(state: state)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .containerShape(shape)
            .clipShape(shape)
            .frame(width: 408)
    }

    private static func state(left: Double, right: Double, single: Bool) -> UsageActivityAttributes.ContentState {
        let now = Date()
        func slot(_ kind: LimitKind, _ fraction: Double, _ resetIn: TimeInterval) -> UsageActivityAttributes.SlotState {
            UsageActivityAttributes.SlotState(
                slot: IslandSlot(provider: .claude, kind: kind),
                window: LimitWindow(usedFraction: fraction, resetsAt: now.addingTimeInterval(resetIn)),
                accountName: String(localized: "개인"),
                accountNumber: 1,
                customName: String(localized: "개인")
            )
        }
        return UsageActivityAttributes.ContentState(
            leading: slot(.session, left, 71 * 60 + 30),
            trailing: slot(.weekly, right, 2 * 86_400 + 600),
            updatedAt: now,
            single: single
        )
    }
}
