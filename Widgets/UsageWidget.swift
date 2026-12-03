import SwiftUI
import TokenIslandKit
import WidgetKit

struct UsageEntry: TimelineEntry {
    let date: Date
    let snapshots: [UsageSnapshot]
    /// Pro 사용 중. 무료면 중형 위젯 3번째 칸을 잠금으로 보여 줌.
    var isPro = true
}

/// 앱이 App Group에 저장한 마지막 사용량을 읽음. 위젯은 직접 조회하지 않음.
struct UsageTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> UsageEntry {
        UsageEntry(date: Date(), snapshots: Provider.sampleSet.map { UsageSnapshot.sample($0) }, isPro: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (UsageEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : current())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<UsageEntry>) -> Void) {
        let next = Date().addingTimeInterval(15 * 60)
        completion(Timeline(entries: [current()], policy: .after(next)))
    }

    private func current() -> UsageEntry {
        let store = SharedStore.make()
        return UsageEntry(date: Date(), snapshots: store.snapshots(), isPro: store.isPro)
    }
}

/// 위젯 바탕. 밝은 바탕에 굵은 검정 테두리.
struct WidgetBackdrop: View {
    var body: some View {
        ZStack {
            Theme.background
            ContainerRelativeShape()
                .strokeBorder(Theme.ink, lineWidth: 5)
        }
    }
}

/// 사용량 위젯. 소형(서비스 1개), 중형(3칸, 무료는 3번째 칸 잠금), 잠금화면 게이지.
/// 대형은 고른 AI의 그래프 위젯(`UsageChartWidget`)이 맡음.
struct UsageWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "UsageWidget", provider: UsageTimelineProvider()) { entry in
            UsageWidgetView(entry: entry)
                .containerBackground(for: .widget) { WidgetBackdrop() }
        }
        .configurationDisplayName("AI 사용량")
        .description("연결한 서비스의 한도 사용률")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

/// 소형 비교 위젯. 두 값을 막대로 나란히 보여 줌.
struct CompareWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CompareWidget", provider: UsageTimelineProvider()) { entry in
            CompareWidgetView(entry: entry)
                .containerBackground(for: .widget) { WidgetBackdrop() }
        }
        .configurationDisplayName("두 AI 비교")
        .description("두 서비스의 대표 한도 사용률. 서비스가 1개면 그 서비스의 한도")
        .supportedFamilies([.systemSmall])
    }
}

private struct UsageWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: UsageEntry

    var body: some View {
        if entry.snapshots.isEmpty {
            EmptyWidgetView()
        } else {
            switch family {
            case .systemMedium:
                MediumRingsView(entry: entry)
            case .accessoryCircular:
                CircularView(snapshot: entry.snapshots[0])
            case .accessoryRectangular:
                RectangularView(snapshot: entry.snapshots[0], now: entry.date, isPro: entry.isPro)
            default:
                SmallRingView(snapshot: entry.snapshots[0], now: entry.date)
            }
        }
    }
}

private struct EmptyWidgetView: View {
    var body: some View {
        Text("앱에서 서비스 연결")
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(Theme.text3)
            .multilineTextAlignment(.center)
    }
}

private struct SmallRingView: View {
    let snapshot: UsageSnapshot
    let now: Date

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text(snapshot.provider.displayName)
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text(UsageText.resetShort(snapshot.session?.resetsAt, now: now))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.text3)
            }
            ZStack {
                RingGauge(fraction: snapshot.session?.usedFraction ?? 0, tint: snapshot.provider.tint, lineWidth: 10)
                Text(UsageText.percent(snapshot.session))
                    .font(.system(size: 22, weight: .black))
                    .foregroundStyle(Theme.text)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Text(UsageText.secondary(snapshot))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.text3)
                .lineLimit(1)
        }
    }
}

private struct MediumRingsView: View {
    let entry: UsageEntry

    /// 무료는 2칸만 값을 보여 주고 3번째 칸은 Pro 잠금.
    private var shown: [UsageSnapshot] {
        Array(entry.snapshots.prefix(entry.isPro ? 3 : 2))
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ForEach(shown, id: \.provider) { snapshot in
                VStack(spacing: 6) {
                    ZStack {
                        RingGauge(fraction: snapshot.session?.usedFraction ?? 0, tint: snapshot.provider.tint, lineWidth: 8)
                        Text(UsageText.percent(snapshot.session))
                            .font(.system(size: 17, weight: .black))
                            .foregroundStyle(Theme.text)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(width: 76, height: 76)
                    Text(snapshot.provider.displayName)
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(Theme.ink)
                    Text(UsageText.resetShort(snapshot.session?.resetsAt, now: entry.date))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.text3)
                }
                .frame(maxWidth: .infinity)
            }
            if !entry.isPro {
                Link(destination: WidgetLink.pro) {
                    LockedSlot()
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

/// 무료 중형 위젯의 3번째 칸. 누르면 앱의 Pro 화면이 열림.
private struct LockedSlot: View {
    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                RingGauge(fraction: 0, tint: Theme.track, lineWidth: 8)
                Image(systemName: "lock.fill")
                    .font(.system(size: 20, weight: .black))
                    .foregroundStyle(Theme.ink)
            }
            .frame(width: 76, height: 76)
            Text("Pro")
                .font(.system(size: 11, weight: .black))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 8)
                .padding(.vertical, 1)
                .brutalPanel(fill: Theme.accent, radius: 4, shadow: 0, border: 2)
            Text("AI 더 보기")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.text3)
        }
    }
}

/// 잠금화면 원형. 대표 한도 사용률을 둥글게 놓은 세로 네모 칸으로.
private struct CircularView: View {
    let snapshot: UsageSnapshot

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            SegmentRing(fraction: snapshot.session?.usedFraction ?? 0)
                .padding(3)
            VStack(spacing: 0) {
                Text("\(snapshot.session?.usedPercent ?? 0)")
                    .font(.system(size: 17, weight: .black))
                    .minimumScaleFactor(0.6)
                ProviderLogo(provider: snapshot.provider, size: 10)
            }
        }
    }
}

/// 원을 따라 놓은 세로 네모 칸. 앱의 칸 막대(`UsageBar`)를 둥글게 만든 모양.
private struct SegmentRing: View {
    let fraction: Double
    static let count = 24

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = min(size.width, size.height) / 2
            let length = radius * 0.24
            let width = max(2, radius * 2 * .pi / CGFloat(Self.count) * 0.5)
            let filled = UsageBar.filledCount(fraction: fraction, count: Self.count)
            for index in 0..<Self.count {
                let angle = Double(index) / Double(Self.count) * 2 * .pi
                var piece = context
                piece.translateBy(x: center.x, y: center.y)
                piece.rotate(by: .radians(angle))
                let rect = CGRect(x: -width / 2, y: -radius, width: width, height: length)
                piece.fill(Path(rect), with: .color(index < filled ? Color.primary : Color.primary.opacity(0.25)))
            }
        }
    }
}

/// 잠금화면 직사각형. 한도마다 세로 네모 칸 막대.
/// 무료는 대표 한도만 보여 주고, 두 번째 한도는 흐리게 잠금 표시.
private struct RectangularView: View {
    let snapshot: UsageSnapshot
    let now: Date
    let isPro: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Text(snapshot.provider.displayName)
                    .font(.system(size: 13, weight: .black))
                Spacer(minLength: 0)
                Text(UsageText.resetShort(snapshot.session?.resetsAt, now: now))
                    .font(.system(size: 11, weight: .medium))
            }
            LimitSegmentRow(tag: snapshot.tag(.session), window: snapshot.session, isLocked: false)
            if snapshot.weekly != nil {
                LimitSegmentRow(tag: snapshot.tag(.weekly), window: snapshot.weekly, isLocked: !isPro)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct LimitSegmentRow: View {
    let tag: String
    let window: LimitWindow?
    /// 무료의 두 번째 한도. 칸은 비워서 흐리게, 값 대신 자물쇠.
    let isLocked: Bool

    var body: some View {
        HStack(spacing: 4) {
            Text(tag)
                .font(.system(size: 10, weight: .heavy))
                .frame(width: 20, alignment: .leading)
            UsageBar(
                fraction: isLocked ? 0 : (window?.usedFraction ?? 0),
                tint: Color.primary,
                height: 9,
                track: Color.primary.opacity(0.25)
            )
            Group {
                if isLocked {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 9, weight: .black))
                } else {
                    Text(UsageText.percent(window))
                        .font(.system(size: 10, weight: .heavy))
                        .monospacedDigit()
                }
            }
            .frame(width: 30, alignment: .trailing)
        }
        .opacity(isLocked ? 0.55 : 1)
    }
}

private struct CompareRow: Identifiable {
    let id: String
    let title: String
    let tint: Color
    let window: LimitWindow?
}

private struct CompareWidgetView: View {
    let entry: UsageEntry

    var body: some View {
        if entry.snapshots.isEmpty {
            EmptyWidgetView()
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text(entry.snapshots.count > 1 ? "두 AI 비교" : entry.snapshots[0].provider.displayName)
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(Theme.text)
                ForEach(rows) { row in
                    VStack(spacing: 4) {
                        HStack {
                            Text(row.title)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Theme.ink)
                            Spacer()
                            Text(UsageText.percent(row.window))
                                .font(.system(size: 12, weight: .black))
                                .foregroundStyle(Theme.text)
                        }
                        UsageBar(fraction: row.window?.usedFraction ?? 0, tint: row.tint, height: 12)
                    }
                }
                Spacer(minLength: 0)
                Text(UsageText.updated(entry.snapshots.map { $0.fetchedAt }.max() ?? entry.date, now: entry.date))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.text3)
            }
        }
    }

    private var rows: [CompareRow] {
        if entry.snapshots.count > 1 {
            return entry.snapshots.prefix(2).map { snapshot in
                CompareRow(id: snapshot.provider.rawValue, title: snapshot.provider.displayName, tint: snapshot.provider.tint, window: snapshot.session)
            }
        }
        let only = entry.snapshots[0]
        var result = [
            CompareRow(id: "session", title: only.title(.session), tint: only.provider.tint, window: only.session),
        ]
        if only.weekly != nil {
            result.append(CompareRow(id: "weekly", title: only.title(.weekly), tint: only.provider.tint, window: only.weekly))
        }
        return result
    }
}
