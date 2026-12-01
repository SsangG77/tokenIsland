import ActivityKit
import SwiftUI
import TokenIslandKit
import WidgetKit

struct UsageLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: UsageActivityAttributes.self) { context in
            LockScreenCard(state: context.state)
                .activityBackgroundTint(Color(hex: 0x14141A).opacity(0.82))
                .activitySystemActionForegroundColor(Theme.text)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    ExpandedSlot(state: context.state.leading)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    ExpandedSlot(state: context.state.trailing)
                }
            } compactLeading: {
                CompactSlot(state: context.state.leading, mode: context.state.mode ?? .percent, badgeFirst: true)
            } compactTrailing: {
                CompactSlot(state: context.state.trailing, mode: context.state.mode ?? .percent, badgeFirst: false)
            } minimal: {
                MinimalSlot(state: urgentSlot(context.state))
            }
        }
    }
}

/// 사용률이 높은 쪽. 다른 Live Activity와 같이 뜰 때 이 쪽만 보여 줌.
private func urgentSlot(_ state: UsageActivityAttributes.ContentState) -> UsageActivityAttributes.SlotState {
    state.leading.window.usedFraction >= state.trailing.window.usedFraction ? state.leading : state.trailing
}

private let warningLevel = 0.9

private struct CompactSlot: View {
    let state: UsageActivityAttributes.SlotState
    let mode: IslandValueMode
    let badgeFirst: Bool

    private var isWarning: Bool { state.window.usedFraction >= warningLevel }
    private var color: Color { isWarning ? Theme.warn : state.slot.provider.tint }

    var body: some View {
        HStack(spacing: 4) {
            if badgeFirst {
                icon
                tag
                value
            } else {
                value
                tag
                icon
            }
        }
    }

    @ViewBuilder
    private var icon: some View {
        if isWarning {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Theme.warn)
        } else {
            ProviderBadge(provider: state.slot.provider, size: 16)
        }
    }

    private var tag: some View {
        Text(state.slot.provider.tag(state.slot.kind))
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(Theme.text2)
    }

    private var value: some View {
        SlotValue(state: state, mode: mode)
            .font(.system(size: 13, weight: .heavy))
            .foregroundStyle(color)
    }
}

/// 사용률 또는 초기화까지 남은 시간.
private struct SlotValue: View {
    let state: UsageActivityAttributes.SlotState
    let mode: IslandValueMode

    var body: some View {
        let now = Date()
        if mode == .remaining, let reset = state.window.resetsAt {
            if state.slot.kind == .session, reset > now {
                Text(timerInterval: now...reset, countsDown: true)
                    .monospacedDigit()
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 52)
            } else {
                Text(UsageText.resetShort(reset, now: now))
            }
        } else {
            Text("\(state.window.usedPercent)%")
        }
    }
}

private struct MinimalSlot: View {
    let state: UsageActivityAttributes.SlotState

    var body: some View {
        RingGauge(
            fraction: state.window.usedFraction,
            tint: state.window.usedFraction >= warningLevel ? Theme.warn : state.slot.provider.tint,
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
            Text("\(state.slot.provider.displayName) \(state.slot.provider.tag(state.slot.kind))")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(state.slot.provider.tint)
                .lineLimit(1)
            Text("\(state.window.usedPercent)%")
                .font(.system(size: 28, weight: .heavy))
                .foregroundStyle(Color.white)
            UsageBar(fraction: state.window.usedFraction, tint: state.slot.provider.tint, height: 8)
            Text("초기화 \(UsageText.resetShort(state.window.resetsAt))")
                .font(.system(size: 11))
                .foregroundStyle(Theme.text3)
                .lineLimit(1)
        }
        .padding(.horizontal, 6)
    }
}

private struct LockScreenCard: View {
    let state: UsageActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("AI 사용량")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.text2)
                Spacer()
                (Text(state.updatedAt, style: .time) + Text(" 갱신"))
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.text4)
            }
            HStack(alignment: .top, spacing: 14) {
                LockScreenSlot(state: state.leading)
                LockScreenSlot(state: state.trailing)
            }
            if let warning {
                Text(warning)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.warn)
            }
        }
        .padding(16)
    }

    private var warning: String? {
        let slot = urgentSlot(state)
        guard slot.window.usedFraction >= warningLevel else { return nil }
        return "\(slot.slot.provider.displayName) \(slot.slot.provider.tag(slot.slot.kind)): 한도 임박 (\(slot.window.usedPercent)%)"
    }
}

private struct LockScreenSlot: View {
    let state: UsageActivityAttributes.SlotState

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                ProviderBadge(provider: state.slot.provider, size: 18)
                Text("\(state.slot.provider.displayName) \(state.slot.provider.tag(state.slot.kind))")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
            }
            Text("\(state.window.usedPercent)%")
                .font(.system(size: 26, weight: .heavy))
                .foregroundStyle(state.slot.provider.tint)
            UsageBar(fraction: state.window.usedFraction, tint: state.slot.provider.tint, height: 9)
            Text(UsageText.resetLong(state.window.resetsAt))
                .font(.system(size: 11))
                .foregroundStyle(Theme.text3)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
