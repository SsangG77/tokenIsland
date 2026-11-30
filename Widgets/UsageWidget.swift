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
        UsageEntry(date: Date(), snapshots: [.sample(.claude), .sample(.chatgpt)])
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

struct UsageWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "UsageWidget", provider: UsageTimelineProvider()) { entry in
            UsageWidgetView(entry: entry)
                .containerBackground(.black, for: .widget)
        }
        .configurationDisplayName("AI 사용량")
        .description("연결한 서비스의 세션, 주간 한도 사용률")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

private struct UsageWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: UsageEntry

    var body: some View {
        if let first = entry.snapshots.first {
            switch family {
            case .accessoryCircular: CircularView(snapshot: first)
            case .accessoryRectangular: RectangularView(snapshot: first)
            case .systemMedium:
                HStack(spacing: 14) {
                    ForEach(entry.snapshots.prefix(2), id: \.provider) { ProviderBlock(snapshot: $0) }
                }
            default: ProviderBlock(snapshot: first)
            }
        } else {
            Text("앱에서 서비스 연결")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }
}

private struct ProviderBlock: View {
    let snapshot: UsageSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(snapshot.provider.displayName)
                .font(.caption.bold())
                .foregroundStyle(snapshot.provider.tint)
            Text(percent(snapshot.session))
                .font(.system(size: 30, weight: .heavy))
                .foregroundStyle(.white)
                .minimumScaleFactor(0.6)
            bar(snapshot.session, tint: snapshot.provider.tint)
            if let reset = snapshot.session?.resetsAt, reset > Date() {
                Text(reset, style: .relative)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Text("주간 \(percent(snapshot.weekly))")
                .font(.caption2)
                .foregroundStyle(.secondary)
            bar(snapshot.weekly, tint: .gray)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func bar(_ window: LimitWindow?, tint: Color) -> some View {
        ProgressView(value: window?.usedFraction ?? 0).tint(tint)
    }
}

private struct CircularView: View {
    let snapshot: UsageSnapshot

    var body: some View {
        Gauge(value: snapshot.session?.usedFraction ?? 0) {
            Text(snapshot.provider.initial)
        } currentValueLabel: {
            Text("\(snapshot.session?.usedPercent ?? 0)")
        }
        .gaugeStyle(.accessoryCircular)
    }
}

private struct RectangularView: View {
    let snapshot: UsageSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(snapshot.provider.displayName).font(.headline)
            Text("세션 \(percent(snapshot.session)), 주간 \(percent(snapshot.weekly))").font(.caption)
            ProgressView(value: snapshot.session?.usedFraction ?? 0)
        }
    }
}

private func percent(_ window: LimitWindow?) -> String {
    window.map { "\($0.usedPercent)%" } ?? "-"
}
