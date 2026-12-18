import ActivityKit
import SwiftUI
import TokenIslandKit
import WidgetKit

struct UsageLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: UsageActivityAttributes.self) { context in
            LockScreenCard(state: context.state)
                // 잠금화면 카드는 글자 크기를 한 단계까지만 키움.
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
                .activityBackgroundTint(Theme.background)
                .activitySystemActionForegroundColor(Theme.text)
        } dynamicIsland: { context in
            DynamicIsland {
                // 꾹 눌러 펼친 화면: AI 3칸을 원형 그래프로 (상진 2026-12-17).
                // 무료는 왼쪽 칸만 값, 가운데와 오른쪽은 자물쇠.
                DynamicIslandExpandedRegion(.bottom) {
                    ExpandedRings(state: context.state)
                        .dynamicTypeSize(.large)
                }
            } compactLeading: {
                CompactSlot(state: context.state.leading, fallback: context.state.mode ?? .percent, badgeFirst: true)
                    // 다이나믹 아일랜드는 시스템이 정한 좁은 영역이라 글자 크기를 고정함.
                    .dynamicTypeSize(.large)
            } compactTrailing: {
                if context.state.single == true {
                    LockedCompactSlot()
                        .dynamicTypeSize(.large)
                } else {
                    CompactSlot(state: context.state.trailing, fallback: context.state.mode ?? .percent, badgeFirst: false)
                        .dynamicTypeSize(.large)
                }
            } minimal: {
                MinimalSlot(state: urgentSlot(context.state))
            }
        }
    }
}

/// 사용률이 높은 쪽. 다른 Live Activity와 같이 뜰 때 이 쪽만 보여 줌.
private func urgentSlot(_ state: UsageActivityAttributes.ContentState) -> UsageActivityAttributes.SlotState {
    if state.single == true { return state.leading }
    return state.leading.usedFraction >= state.trailing.usedFraction ? state.leading : state.trailing
}

private let warningLevel = 0.9

private struct CompactSlot: View {
    let state: UsageActivityAttributes.SlotState
    /// 쪽별 선택이 없을 때 쓰는 값.
    let fallback: IslandValueMode
    /// 왼쪽이면 true. 로고와 계정 번호를 바깥(왼쪽 끝)에 둠.
    let badgeFirst: Bool

    private var mode: IslandValueMode { state.slot.mode ?? fallback }
    private var isWarning: Bool { state.usedFraction >= warningLevel }
    /// 사용량이 없으면 흐린 색으로 "--"를 보여 줌.
    private var color: Color {
        if state.window == nil { return Color.white.opacity(0.5) }
        return isWarning ? Theme.warn : state.slot.provider.tint
    }

    var body: some View {
        // 값(시간/%)이 먼저. 자리가 모자라면 로고를 빼고 색으로만 구분함.
        ViewThatFits(in: .horizontal) {
            row(showIcon: true)
            row(showIcon: false)
        }
    }

    /// 바깥 끝부터: 계정 번호, 로고, 값. 오른쪽은 거꾸로.
    private func row(showIcon: Bool) -> some View {
        HStack(spacing: 4) {
            if badgeFirst {
                number
                if showIcon { icon }
                value
            } else {
                value
                if showIcon { icon }
                number
            }
        }
    }

    @ViewBuilder
    private var number: some View {
        if let accountNumber = state.accountNumber {
            AccountNumber(number: accountNumber, tint: color)
        }
    }

    @ViewBuilder
    private var icon: some View {
        if isWarning {
            Image(systemName: "exclamationmark.triangle.fill")
                .scaledFont(12, .bold)
                .foregroundStyle(Theme.warn)
        } else {
            ProviderBadge(provider: state.slot.provider, size: 16)
        }
    }

    private var value: some View {
        SlotValue(state: state, mode: mode)
            .scaledFont(13, .heavy)
            .foregroundStyle(color)
            .lineLimit(1)
            .fixedSize()
            .layoutPriority(1)
    }
}

/// 같은 서비스의 다른 계정 번호. ①, ② 처럼 보여 줌.
private struct AccountNumber: View {
    let number: Int
    let tint: Color

    var body: some View {
        Text(Self.circled(number))
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(tint)
            .fixedSize()
            .accessibilityLabel("계정 \(number)")
    }

    /// 1~20은 동그라미 숫자 문자, 그 이상은 그냥 숫자.
    static func circled(_ number: Int) -> String {
        guard (1...20).contains(number), let scalar = UnicodeScalar(0x2460 + number - 1) else { return "\(number)" }
        return String(Character(scalar))
    }
}

/// 사용률 또는 초기화까지 남은 시간.
private struct SlotValue: View {
    let state: UsageActivityAttributes.SlotState
    let mode: IslandValueMode

    var body: some View {
        let now = Date()
        if let window = state.window {
            value(window, now: now)
        } else {
            Text("--")
        }
    }

    @ViewBuilder
    private func value(_ window: LimitWindow, now: Date) -> some View {
        if mode == .remaining, let reset = window.resetsAt {
            if state.slot.kind == .session, reset > now {
                // 카운트다운은 너비가 정해지지 않아 잘리거나 넓게 퍼짐.
                // 같은 자릿수 자리표시 글자로 너비를 맞춤 (예: 4:59:59 → "0:00:00").
                Text(Self.placeholder(until: reset, now: now))
                    .monospacedDigit()
                    .hidden()
                    .overlay(alignment: .center) {
                        Text(timerInterval: now...reset, countsDown: true)
                            .monospacedDigit()
                            .multilineTextAlignment(.center)
                    }
            } else {
                Text(UsageText.resetShort(reset, now: now))
            }
        } else {
            Text("\(window.usedPercent)%")
        }
    }

    /// 카운트다운 최대 자릿수와 같은 자리표시 글자.
    static func placeholder(until reset: Date, now: Date) -> String {
        let seconds = reset.timeIntervalSince(now)
        if seconds >= 36_000 { return "00:00:00" }
        if seconds >= 3_600 { return "0:00:00" }
        if seconds >= 600 { return "00:00" }
        return "0:00"
    }
}

/// 무료 다이나믹 아일랜드 오른쪽. 값 대신 자물쇠만 보여 줌.
private struct LockedCompactSlot: View {
    var body: some View {
        Image(systemName: "lock.fill")
            .scaledFont(13, .black)
            .foregroundStyle(Theme.accent)
            .accessibilityLabel("오른쪽, Pro 필요")
    }
}

private struct MinimalSlot: View {
    let state: UsageActivityAttributes.SlotState

    var body: some View {
        RingGauge(
            fraction: state.usedFraction,
            tint: state.usedFraction >= warningLevel ? Theme.warn : state.slot.provider.tint,
            lineWidth: 3.5,
            track: state.slot.provider.tint.opacity(0.25)
        )
        .frame(width: 24, height: 24)
    }
}

/// 펼친 화면 3칸. 예전 상태(3칸 정보 없음)는 접힌 양쪽으로 채움.
private struct ExpandedRings: View {
    let state: UsageActivityAttributes.ContentState

    private var slots: [UsageActivityAttributes.SlotState] {
        state.expanded ?? [state.leading, state.trailing]
    }

    var body: some View {
        IslandRingRow(count: slots.count) { index in
            let slot = slots[index]
            if state.single == true, index > 0 {
                // 무료의 잠긴 칸. 누르면 Pro 화면.
                Link(destination: WidgetLink.pro) {
                    IslandRingCell(provider: slot.slot.provider, tag: "", fraction: nil, isLocked: true)
                }
            } else {
                IslandRingCell(provider: slot.slot.provider, tag: tag(slot), fraction: slot.window?.usedFraction)
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 4)
    }

    /// 한도 이름. 같은 AI 계정이 여럿이면 계정 이름도 붙임.
    private func tag(_ slot: UsageActivityAttributes.SlotState) -> String {
        let kind = slot.slot.provider.tag(slot.slot.kind)
        guard let name = slot.accountName, !name.isEmpty else { return kind }
        return "\(name) \(kind)"
    }
}
