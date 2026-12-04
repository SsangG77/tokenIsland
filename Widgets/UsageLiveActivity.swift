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
                DynamicIslandExpandedRegion(.leading) {
                    ExpandedSlot(state: context.state.leading)
                        .dynamicTypeSize(.large)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if context.state.single == true {
                        // 무료는 오른쪽을 잠금으로 보여 줌. 누르면 Pro 화면.
                        Link(destination: WidgetLink.pro) {
                            LockedExpandedSlot()
                        }
                        .dynamicTypeSize(.large)
                    } else {
                        ExpandedSlot(state: context.state.trailing)
                            .dynamicTypeSize(.large)
                    }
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
    let badgeFirst: Bool

    private var mode: IslandValueMode { state.slot.mode ?? fallback }
    private var isWarning: Bool { state.usedFraction >= warningLevel }
    /// 사용량이 없으면 흐린 색으로 "--"를 보여 줌.
    private var color: Color {
        if state.window == nil { return Color.white.opacity(0.5) }
        return isWarning ? Theme.warn : state.slot.provider.tint
    }

    var body: some View {
        HStack(spacing: 4) {
            // 로고와 값 1개만 보여 줌.
            if badgeFirst {
                icon
                value
            } else {
                value
                icon
            }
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
                .overlay(alignment: .bottomTrailing) {
                    // 같은 서비스에 계정이 여러 개면 이름 첫 글자를 붙임.
                    if let initial = state.accountInitial {
                        AccountMark(text: initial, tint: state.slot.provider.tint)
                            .offset(x: 5, y: 4)
                    }
                }
                .padding(.trailing, state.accountInitial == nil ? 0 : 4)
        }
    }

    private var value: some View {
        SlotValue(state: state, mode: mode)
            .scaledFont(13, .heavy)
            .foregroundStyle(color)
    }
}

/// 계정 이름 한 글자 표시. 로고 모서리에 겹침.
private struct AccountMark: View {
    let text: String
    let tint: Color

    var body: some View {
        Text(text)
            .font(.system(size: 8, weight: .black))
            .foregroundStyle(Color.black)
            .frame(width: 11, height: 11)
            .background(tint, in: Circle())
            .overlay(Circle().strokeBorder(Color.black, lineWidth: 1))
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
                Text(timerInterval: now...reset, countsDown: true)
                    .monospacedDigit()
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 52)
            } else {
                Text(UsageText.resetShort(reset, now: now))
            }
        } else {
            Text("\(window.usedPercent)%")
        }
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

/// 무료 다이나믹 아일랜드를 펼쳤을 때의 오른쪽.
private struct LockedExpandedSlot: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("오른쪽 표시")
                .scaledFont(12, .bold)
                .foregroundStyle(Color.white.opacity(0.7))
                .lineLimit(1)
            Image(systemName: "lock.fill")
                .scaledFont(26, .black)
                .foregroundStyle(Theme.accent)
            Text("Pro에서 사용")
                .scaledFont(11, .bold)
                .foregroundStyle(Color.white.opacity(0.7))
                .lineLimit(1)
        }
        .padding(.horizontal, 6)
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

private struct ExpandedSlot: View {
    let state: UsageActivityAttributes.SlotState

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("\(state.title) \(state.slot.provider.tag(state.slot.kind))")
                .scaledFont(12, .bold)
                .foregroundStyle(state.slot.provider.tint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(state.window.map { "\($0.usedPercent)%" } ?? "--")
                .scaledFont(28, .heavy)
                .foregroundStyle(state.window == nil ? Color.white.opacity(0.5) : Color.white)
            // 다이나믹 아일랜드는 바탕이 검정이라 밝은 색을 씀.
            UsageBar(fraction: state.usedFraction, tint: state.slot.provider.tint, height: 8, track: Color.white.opacity(0.25))
            Text(state.window.map { "초기화 \(UsageText.resetShort($0.resetsAt))" } ?? "사용량 없음")
                .scaledFont(11, .bold)
                .foregroundStyle(Color.white.opacity(0.7))
                .lineLimit(1)
        }
        .padding(.horizontal, 6)
    }
}

/// 잠금화면 카드. 시스템이 그리는 바깥 틀 자체를 브루탈 판으로 씀 (안쪽 박스 없음).
private struct LockScreenCard: View {
    let state: UsageActivityAttributes.ContentState

    private let line: CGFloat = 3

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("AI 사용량")
                    .scaledFont(14, .black)
                    .foregroundStyle(Theme.onAccent)
                Spacer()
                (Text(state.updatedAt, style: .time) + Text(" 갱신"))
                    .scaledFont(11)
                    .foregroundStyle(Theme.onAccent.opacity(0.7))
            }
            .padding(.horizontal, 14)
            .frame(height: 34)
            .background(Theme.accent)
            Rectangle().fill(Theme.ink).frame(height: line)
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
                    .scaledFont(12, .heavy)
                    .foregroundStyle(Theme.onAccent)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(Theme.warnBackground)
            }
        }
        .background(Theme.background)
        // 바깥 틀 모양을 따라 굵은 검정 테두리.
        .overlay(ContainerRelativeShape().strokeBorder(Theme.ink, lineWidth: 3.5))
    }

    private var warning: String? {
        let slot = urgentSlot(state)
        guard let window = slot.window, window.usedFraction >= warningLevel else { return nil }
        return "\(slot.title) \(slot.slot.provider.tag(slot.slot.kind)): 한도 임박 (\(window.usedPercent)%)"
    }
}

private struct LockScreenSlot: View {
    let state: UsageActivityAttributes.SlotState

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                ProviderBadge(provider: state.slot.provider, size: 18)
                Text("\(state.title) \(state.slot.provider.tag(state.slot.kind))")
                    .scaledFont(13, .heavy)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Text(state.window.map { "\($0.usedPercent)%" } ?? "--")
                .scaledFont(26, .black)
                .foregroundStyle(state.window == nil ? Theme.text4 : Theme.ink)
            UsageBar(fraction: state.usedFraction, tint: state.slot.provider.tint, height: 9)
            Text(state.window.map { UsageText.resetLong($0.resetsAt) } ?? "사용량 없음")
                .scaledFont(11, .bold)
                .foregroundStyle(Theme.text3)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 14)
    }
}

/// 무료 잠금화면 카드의 오른쪽. 값 대신 자물쇠와 Pro 표시.
private struct LockedLockScreenSlot: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "lock.fill")
                .scaledFont(22, .black)
                .foregroundStyle(Theme.ink)
            Text("Pro")
                .scaledFont(11, .black)
                .foregroundStyle(Theme.onAccent)
                .padding(.horizontal, 8)
                .padding(.vertical, 1)
                .brutalPanel(fill: Theme.accent, radius: 4, shadow: 0, border: 2)
            Text("오른쪽 표시")
                .scaledFont(11, .bold)
                .foregroundStyle(Theme.text3)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("오른쪽, Pro 필요")
    }
}
