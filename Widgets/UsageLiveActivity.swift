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
            Text(state.window.map { "초기화 \(UsageText.resetShort($0.resetsAt))" } ?? "사용량 미확인")
                .scaledFont(11, .bold)
                .foregroundStyle(Color.white.opacity(0.7))
                .lineLimit(1)
        }
        .padding(.horizontal, 6)
    }
}

/// 잠금화면 카드. 시스템이 그리는 바깥 틀 자체를 브루탈 판으로 씀 (안쪽 박스 없음).
/// 잠금화면 Live Activity는 높이가 160pt를 넘으면 위아래가 잘림.
/// 경고 줄까지 넣고 글자를 한 단계 키워도 그 안에 들어오게 높이를 잡음 (기본 약 120pt, 경고 줄 포함 약 147pt).
private enum LockLayout {
    /// 바깥 검정 테두리 두께. 테두리가 안쪽으로 그려지므로 여백은 이 안쪽부터 셈.
    static let border: CGFloat = 3.5
    /// 좌우 여백. Apple HIG 잠금화면 Live Activity 표준 여백 14pt.
    static let margin: CGFloat = 14
    /// 위아래 여백. 160pt 높이 제한 안에 들게 좌우보다 조금 좁힘.
    static let verticalMargin: CGFloat = 12
}

private struct LockScreenCard: View {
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
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, LockLayout.margin)
                    .padding(.vertical, 5)
                    .background(Theme.warnBackground)
            }
        }
        // 테두리 밑에 내용이 깔리지 않게 테두리 두께만큼 안으로 들임.
        .padding(LockLayout.border)
        .background(Theme.background)
        // 바깥 틀 모양을 따라 굵은 검정 테두리.
        .overlay(ContainerRelativeShape().strokeBorder(Theme.ink, lineWidth: LockLayout.border))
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
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                ProviderBadge(provider: state.slot.provider, size: 18)
                Text("\(state.title) \(state.slot.provider.tag(state.slot.kind))")
                    .scaledFont(13, .heavy)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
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
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, LockLayout.margin)
        .padding(.vertical, LockLayout.verticalMargin)
    }

    /// 예: "1시간 11분 후 초기화". 시각을 모르면 "초기화 시각 미확인".
    private var resetText: String {
        guard let window = state.window else { return "사용량 미확인" }
        guard window.resetsAt != nil else { return UsageText.resetLeft(nil) }
        return "\(UsageText.resetLeft(window.resetsAt)) 초기화"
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
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, LockLayout.margin)
        .padding(.vertical, LockLayout.verticalMargin)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("오른쪽, Pro 필요")
    }
}
