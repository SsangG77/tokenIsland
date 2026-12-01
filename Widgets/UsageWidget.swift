import SwiftUI
import TokenIslandKit
import WidgetKit

struct UsageEntry: TimelineEntry {
    let date: Date
    let snapshots: [UsageSnapshot]
}

/// 앱이 App Group에 저장한 마지막 사용량을 읽음. 위젯은 직접 조회하지 않음.
struct UsageTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> UsageEntry {
        UsageEntry(date: Date(), snapshots: Provider.sampleSet.map { UsageSnapshot.sample($0) })
    }

    func getSnapshot(in context: Context, completion: @escaping (UsageEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : current())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<UsageEntry>) -> Void) {
        let next = Date().addingTimeInterval(15 * 60)
        completion(Timeline(entries: [current()], policy: .after(next)))
    }

    private func current() -> UsageEntry {
        UsageEntry(date: Date(), snapshots: SharedStore.make().snapshots())
    }
}

/// 위젯 바탕. 밝은 바탕에 굵은 검정 테두리.
private struct WidgetBackdrop: View {
    var body: some View {
        ZStack {
            Theme.background
            ContainerRelativeShape()
                .strokeBorder(Theme.ink, lineWidth: 5)
        }
    }
}

/// 사용량 위젯. 소형(서비스 1개), 중형(전체), 대형(한도 2종, 예측), 잠금화면.
struct UsageWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "UsageWidget", provider: UsageTimelineProvider()) { entry in
            UsageWidgetView(entry: entry)
                .containerBackground(for: .widget) { WidgetBackdrop() }
        }
        .configurationDisplayName("AI 사용량")
        .description("연결한 서비스의 한도 사용률")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular])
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
            case .systemLarge:
                LargeListView(entry: entry)
            case .accessoryCircular:
                CircularView(snapshot: entry.snapshots[0])
            case .accessoryRectangular:
                RectangularView(snapshot: entry.snapshots[0], now: entry.date)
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

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ForEach(entry.snapshots.prefix(3), id: \.provider) { snapshot in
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
        }
    }
}

private struct LargeListView: View {
    let entry: UsageEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("AI 사용량")
                    .font(.system(size: 16, weight: .black))
                    .foregroundStyle(Theme.text)
                Spacer()
                Text(UsageText.updated(latest, now: entry.date))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.text3)
            }
            ForEach(entry.snapshots.prefix(3), id: \.provider) { snapshot in
                VStack(spacing: 6) {
                    HStack {
                        Text(snapshot.provider.displayName)
                            .font(.system(size: 13, weight: .heavy))
                            .foregroundStyle(Theme.ink)
                        Spacer()
                        Text(UsageText.percent(snapshot.session))
                            .font(.system(size: 13, weight: .heavy))
                            .foregroundStyle(Theme.text)
                        Text(UsageText.resetShort(snapshot.session?.resetsAt, now: entry.date))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Theme.text3)
                    }
                    UsageBar(fraction: snapshot.session?.usedFraction ?? 0, tint: snapshot.provider.tint, height: 12)
                    HStack {
                        Text(UsageText.secondary(snapshot))
                        Spacer()
                        if let reset = snapshot.weekly?.resetsAt {
                            Text(UsageText.resetShort(reset, now: entry.date) + " 후")
                        }
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.text3)
                }
            }
            Spacer(minLength: 0)
            if let warning {
                Text(warning)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .brutalPanel(fill: Theme.warnBackground, shadow: 0, border: 2)
            }
        }
    }

    private var latest: Date {
        entry.snapshots.map { $0.fetchedAt }.max() ?? entry.date
    }

    private var warning: String? {
        for snapshot in entry.snapshots {
            if let text = UsageText.forecastWarning(snapshot, now: entry.date) {
                return "\(snapshot.provider.displayName): \(text)"
            }
        }
        return nil
    }
}

private struct CircularView: View {
    let snapshot: UsageSnapshot

    var body: some View {
        Gauge(value: snapshot.session?.usedFraction ?? 0) {
            ProviderLogo(provider: snapshot.provider, size: 11)
        } currentValueLabel: {
            Text("\(snapshot.session?.usedPercent ?? 0)")
        }
        .gaugeStyle(.accessoryCircular)
    }
}

private struct RectangularView: View {
    let snapshot: UsageSnapshot
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("다음 초기화")
                .font(.system(size: 11, weight: .heavy))
            Text("\(snapshot.provider.displayName) \(UsageText.resetShort(snapshot.session?.resetsAt, now: now))")
                .font(.system(size: 15, weight: .black))
            Text("\(snapshot.provider.tag(.session)) \(UsageText.percent(snapshot.session)), \(UsageText.secondary(snapshot))")
                .font(.system(size: 11, weight: .medium))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
            CompareRow(id: "session", title: only.provider.title(.session), tint: only.provider.tint, window: only.session),
        ]
        if only.weekly != nil {
            result.append(CompareRow(id: "weekly", title: only.provider.title(.weekly), tint: only.provider.tint, window: only.weekly))
        }
        return result
    }
}
