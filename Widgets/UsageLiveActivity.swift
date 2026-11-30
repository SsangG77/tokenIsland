import ActivityKit
import SwiftUI
import TokenIslandKit
import WidgetKit

struct UsageLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: UsageActivityAttributes.self) { context in
            // 잠금화면 카드
            HStack(spacing: 16) {
                SlotDetail(state: context.state.leading)
                SlotDetail(state: context.state.trailing)
            }
            .padding()
            .activityBackgroundTint(.black.opacity(0.8))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { SlotDetail(state: context.state.leading) }
                DynamicIslandExpandedRegion(.trailing) { SlotDetail(state: context.state.trailing) }
            } compactLeading: {
                SlotCompact(state: context.state.leading, badgeFirst: true)
            } compactTrailing: {
                SlotCompact(state: context.state.trailing, badgeFirst: false)
            } minimal: {
                // 다른 Live Activity와 같이 뜰 때는 사용률이 높은 쪽 하나만 표시.
                let s = [context.state.leading, context.state.trailing].max { $0.window.usedFraction < $1.window.usedFraction }!
                Gauge(value: s.window.usedFraction) { EmptyView() }
                    .gaugeStyle(.accessoryCircularCapacity)
                    .tint(s.slot.provider.tint)
            }
        }
    }
}

private struct SlotCompact: View {
    let state: UsageActivityAttributes.SlotState
    let badgeFirst: Bool

    var body: some View {
        HStack(spacing: 4) {
            if badgeFirst { badge }
            Text(state.slot.kind.shortTag).font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary)
            Text("\(state.window.usedPercent)%").font(.system(size: 13, weight: .heavy)).foregroundStyle(state.slot.provider.tint)
            if !badgeFirst { badge }
        }
    }

    private var badge: some View {
        Text(state.slot.provider.initial)
            .font(.system(size: 10, weight: .heavy))
            .foregroundStyle(.black)
            .frame(width: 16, height: 16)
            .background(state.slot.provider.tint, in: RoundedRectangle(cornerRadius: 5))
    }
}

private struct SlotDetail: View {
    let state: UsageActivityAttributes.SlotState

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(state.slot.provider.displayName) \(state.slot.kind.shortTag)")
                .font(.caption.bold())
                .foregroundStyle(state.slot.provider.tint)
            Text("\(state.window.usedPercent)%").font(.title2.bold())
            ProgressView(value: state.window.usedFraction).tint(state.slot.provider.tint)
            if let reset = state.window.resetsAt {
                Text(reset, style: .timer).font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}
