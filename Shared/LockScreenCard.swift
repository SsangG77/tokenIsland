import SwiftUI
import TokenIslandKit

// 잠금화면 Live Activity 카드. 위젯 확장과 앱이 같이 씀.
// 앱은 개발 시뮬레이터 빌드에서만 `-debugLockCard YES`로 이 카드를 띄워 캡처함 (기기 잠금 없이 확인).

/// 사용률이 높은 쪽. 경고 줄에 씀.
private func lockUrgentSlot(_ state: UsageActivityAttributes.ContentState) -> UsageActivityAttributes.SlotState {
    if state.single == true { return state.leading }
    return state.leading.usedFraction >= state.trailing.usedFraction ? state.leading : state.trailing
}

/// 이 사용률부터 "한도 임박" 줄을 보여 줌.
private let lockWarningLevel = 0.9

/// 잠금화면 카드 여백.
private enum LockLayout {
    /// 바깥 검정 테두리 두께. 테두리가 안쪽으로 그려지므로 여백은 이 안쪽부터 셈.
    static let border: CGFloat = 3.5
    /// 좌우 여백. Apple HIG 잠금화면 Live Activity 표준 여백 14pt.
    static let margin: CGFloat = 14
    /// 위아래 여백. 160pt 높이 제한 안에 들게 좌우보다 조금 좁힘.
    static let verticalMargin: CGFloat = 12
}

/// 잠금화면 카드. 시스템이 그리는 바깥 틀 자체를 브루탈 판으로 씀 (안쪽 박스 없음).
/// 잠금화면 Live Activity는 높이가 160pt를 넘으면 위아래가 잘림.
/// 경고 줄까지 넣고 글자를 한 단계 키워도 그 안에 들어오게 높이를 잡음 (기본 약 120pt, 경고 줄 포함 약 147pt).
struct LockScreenCard: View {
    let state: UsageActivityAttributes.ContentState

    private let line: CGFloat = 3

    var body: some View {
        // 위쪽 노란 제목 줄 없이 두 칸만 둠 (상진 2026-12-15, 시안 C).
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                LockScreenSlot(state: state.leading)
                Rectangle().fill(Theme.ink).frame(width: line)
                if state.single == true {
                    LockedLockScreenSlot()
                } else {
                    LockScreenSlot(state: state.trailing)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            if let warning {
                Rectangle().fill(Theme.ink).frame(height: line)
                Text(warning)
                    .scaledFont(11, .heavy)
                    .foregroundStyle(Theme.onAccent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, LockLayout.margin)
                    .padding(.vertical, 5)
                    // 모양을 직접 정해 둠. 안 정하면 위쪽 모서리까지 둥글게 깎여 양 끝에 바탕색이 보임.
                    .background { Rectangle().fill(Theme.warnBackground) }
            }
        }
        // 안쪽 내용(경고 줄 배경 포함)을 바깥 틀과 같은 중심의 둥근 모양으로 자름 (HIG 동심 모서리).
        .background(Theme.background)
        .clipShape(ContainerRelativeShape())
        // 테두리 밑에 내용이 깔리지 않게 테두리 두께만큼 안으로 들임.
        .padding(LockLayout.border)
        .background(Theme.background)
        // 바깥 틀 모양을 따라 굵은 검정 테두리.
        .overlay(ContainerRelativeShape().strokeBorder(Theme.ink, lineWidth: LockLayout.border))
    }

    private var warning: String? {
        let slot = lockUrgentSlot(state)
        guard let window = slot.window, window.usedFraction >= lockWarningLevel else { return nil }
        return String(localized: "\(slot.title) \(slot.slot.provider.tag(slot.slot.kind)): 한도 임박 (\(window.usedPercent)%)")
    }
}

private struct LockScreenSlot: View {
    let state: UsageActivityAttributes.SlotState

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                ProviderBadge(provider: state.slot.provider, size: 18)
                FittingText(titles, size: 13, weight: .heavy)
                    .foregroundStyle(Theme.ink)
            }
            // 사용률을 크게 보여 줌.
            Text(state.window.map { "\($0.usedPercent)%" } ?? "--")
                .scaledFont(30, .black)
                .foregroundStyle(state.window == nil ? Theme.text4 : Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            UsageBar(fraction: state.usedFraction, tint: state.slot.provider.tint, height: 10)
            Text(resetText)
                .scaledFont(11, .bold)
                .foregroundStyle(Theme.text3)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, LockLayout.margin)
        .padding(.vertical, LockLayout.verticalMargin)
    }

    /// 제목. AI는 앞의 아이콘으로 구분됨. 예: "5시간 세션", 계정이 여러 개면 "회사 5h".
    private var titles: [String] {
        let tag = state.slot.provider.tag(state.slot.kind)
        guard let name = state.accountName, !name.isEmpty else {
            return [state.slot.provider.title(state.slot.kind), tag]
        }
        return ["\(name) \(tag)"]
    }

    /// 예: "1시간 11분 후 초기화". 시각을 모르면 "초기화 시각 미확인".
    private var resetText: String {
        guard let window = state.window else { return String(localized: "사용량 미확인") }
        return UsageText.resetLong(window.resetsAt)
    }
}

/// 무료 잠금화면 카드의 오른쪽. 값 대신 자물쇠와 Pro 표시.
private struct LockedLockScreenSlot: View {
    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: "lock.fill")
                .scaledFont(18, .black)
                .foregroundStyle(Theme.ink)
            Text("Pro")
                .scaledFont(10, .black)
                .foregroundStyle(Theme.onAccent)
                .padding(.horizontal, 8)
                .padding(.vertical, 1)
                .brutalPanel(fill: Theme.accent, radius: 4, shadow: 0, border: 2)
            Text("오른쪽 표시")
                .scaledFont(10, .bold)
                .foregroundStyle(Theme.text3)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, LockLayout.margin)
        .padding(.vertical, LockLayout.verticalMargin)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("오른쪽, Pro 필요")
    }
}
