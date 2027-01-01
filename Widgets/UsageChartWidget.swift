import AppIntents
import Charts
import SwiftUI
import TokenIslandKit
import WidgetKit

/// 위젯에서 고르는 AI. 화면에 보이는 서비스(`Provider.shown`)와 같음.
enum ProviderChoice: String, AppEnum {
    case claude, gemini, codex, grok, cursor

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "AI"
    static var caseDisplayRepresentations: [ProviderChoice: DisplayRepresentation] = [
        .claude: "Claude",
        .gemini: "Gemini",
        .codex: "Codex",
        .grok: "Grok",
        .cursor: "Cursor",
    ]

    var provider: Provider {
        switch self {
        case .claude: .claude
        case .gemini: .gemini
        case .codex: .chatgpt
        case .grok: .grok
        case .cursor: .cursor
        }
    }
}

/// 위젯에서 고르는 계정. 같은 AI에 계정이 여러 개일 때 씀.
struct AccountChoice: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "계정"
    static var defaultQuery = AccountChoiceQuery()

    var id: String
    /// 화면에 쓰는 이름. 예: "Claude (회사)".
    var title: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)")
    }
}

/// 앱이 App Group에 저장한 계정 목록을 읽음.
struct AccountChoiceQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [AccountChoice] {
        all().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [AccountChoice] {
        all()
    }

    private func all() -> [AccountChoice] {
        let accounts = SharedStore.make().accounts()
        return accounts.map { AccountChoice(id: $0.id, title: accounts.label($0)) }
    }
}

struct ChartWidgetIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "AI 선택"
    static var description = IntentDescription("그래프로 볼 AI 선택")

    /// 비워 두면 첫 번째로 연결한 AI.
    @Parameter(title: "AI")
    var choice: ProviderChoice?

    /// 고르면 AI 선택보다 먼저 씀. 비워 두면 고른 AI의 첫 계정.
    @Parameter(title: "계정")
    var account: AccountChoice?

    init() {}
}

struct ChartEntry: TimelineEntry {
    let date: Date
    /// 고른 AI. 아무것도 연결하지 않았으면 nil.
    let provider: Provider?
    let snapshot: UsageSnapshot?
    /// 최근 24시간 기록.
    let samples: [UsageSample]
    /// 무료는 최근 6시간만 보이고 앞쪽은 잠금.
    var isPro = true
}

struct ChartTimelineProvider: AppIntentTimelineProvider {
    /// 그래프로 보여 줄 기간.
    static let span: TimeInterval = 24 * 3600
    /// 무료에서 보이는 최근 기간.
    static let freeSpan: TimeInterval = 6 * 3600

    func placeholder(in context: Context) -> ChartEntry {
        Self.sample(.claude)
    }

    func snapshot(for configuration: ChartWidgetIntent, in context: Context) async -> ChartEntry {
        context.isPreview ? Self.sample(configuration.choice?.provider ?? .claude) : entry(for: configuration)
    }

    func timeline(for configuration: ChartWidgetIntent, in context: Context) async -> Timeline<ChartEntry> {
        await WidgetFetch.runIfNeeded()
        let now = Date()
        let resets = SharedStore.make().snapshots().upcomingResets(after: now, within: WidgetReset.horizon)
        // 초기화 시각마다 항목을 하나씩 더 둠. 다음 조회 전이라도 그 시각에 0%로 바뀜.
        let entries = ([now] + resets).map { entry(for: configuration, at: $0) }
        return Timeline(entries: entries, policy: .after(now.addingTimeInterval(15 * 60)))
    }

    private func entry(for configuration: ChartWidgetIntent, at now: Date = Date()) -> ChartEntry {
        let store = SharedStore.make()
        let snapshots = store.snapshots()
        // 고른 계정이 있으면 그 계정, 없거나 지워졌으면 고른 AI의 첫 계정.
        let picked = configuration.account.flatMap { choice in snapshots.first { $0.account == choice.id } }
        let provider = picked?.provider ?? configuration.choice?.provider ?? snapshots.first?.provider
        guard let provider else {
            return ChartEntry(date: now, provider: nil, snapshot: nil, samples: [])
        }
        let snapshot = picked ?? snapshots.first { $0.provider == provider }
        let accountID = snapshot?.account ?? Account.primaryID(provider)
        var samples = store.history(account: accountID, since: now.addingTimeInterval(-Self.span))
        // 개발자 모드의 더미 값은 기록이 없어서 예시 기록을 씀.
        if samples.isEmpty, store.isDeveloperMode {
            samples = UsageAnalytics.sampleHistory(provider, now: now, days: 1)
        }
        // 앱을 닫아 둔 동안 빈 기록을 지금 세션 시작점과 최신 값으로 메움.
        samples = UsageAnalytics.filled(samples, snapshot: snapshot, now: now)
        return ChartEntry(
            date: now,
            provider: provider,
            // 기록은 받은 값 그대로, 숫자는 초기화가 지났으면 0%로 보여 줌.
            snapshot: snapshot?.resolved(at: now),
            samples: samples,
            isPro: store.isPro
        )
    }

    static func sample(_ provider: Provider) -> ChartEntry {
        let now = Date()
        return ChartEntry(
            date: now,
            provider: provider,
            snapshot: .sample(provider, now: now),
            samples: UsageAnalytics.sampleHistory(provider, now: now, days: 1)
        )
    }
}

/// 대형 위젯. 고른 AI의 최근 24시간 사용량 그래프.
struct UsageChartWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "UsageChartWidget", intent: ChartWidgetIntent.self, provider: ChartTimelineProvider()) { entry in
            UsageChartView(entry: entry)
                // 위젯은 칸이 작아서 글자 크기는 한 단계까지만 키움.
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
                .containerBackground(for: .widget) { WidgetBackdrop() }
        }
        .configurationDisplayName("AI 사용량 그래프")
        .description("고른 AI의 최근 24시간 사용량")
        .supportedFamilies([.systemLarge])
    }
}

private struct UsageChartView: View {
    let entry: ChartEntry

    var body: some View {
        if let provider = entry.provider, let snapshot = entry.snapshot {
            content(provider: provider, snapshot: snapshot)
        } else {
            VStack(spacing: 6) {
                if let provider = entry.provider {
                    ProviderBadge(provider: provider, size: 28)
                }
                Text(entry.provider.map { String(localized: "앱에서 \($0.displayName) 연결") } ?? String(localized: "앱에서 서비스 연결"))
                    .scaledFont(13, .heavy)
                    .foregroundStyle(Theme.text3)
            }
        }
    }

    private func content(provider: Provider, snapshot: UsageSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                ProviderBadge(provider: provider, size: 24)
                    .accountNumberBadge(snapshot.accountNumber, iconSize: 24)
                FittingText([snapshot.iconSideName], size: 16, weight: .black)
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(UsageText.updatedAt(snapshot.fetchedAt, now: entry.date))
                    .scaledFont(11, .medium)
                    .foregroundStyle(Theme.text3)
                    .valueText()
            }
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                LimitFigure(title: snapshot.title(.session), window: snapshot.session, now: entry.date, large: true)
                if snapshot.weekly != nil {
                    LimitFigure(title: snapshot.title(.weekly), window: snapshot.weekly, now: entry.date, large: false)
                }
                if snapshot.model != nil {
                    LimitFigure(title: snapshot.title(.model), window: snapshot.model, now: entry.date, large: false)
                }
            }
            chart(tint: provider.tint, hasWeekly: snapshot.weekly != nil, hasModel: snapshot.model != nil)
                .overlay(alignment: .leading) {
                    if !entry.isPro {
                        FreeLockOverlay()
                    }
                }
                .padding(10)
                .brutalPanel(fill: Theme.card, shadow: 3)
            HStack(spacing: 12) {
                Legend(color: provider.tint, text: snapshot.tag(.session))
                if snapshot.weekly != nil {
                    Legend(color: Theme.ink, text: snapshot.tag(.weekly), dashed: true)
                }
                if snapshot.model != nil {
                    Legend(color: Theme.modelLine, text: snapshot.tag(.model))
                }
                Spacer()
                Text(entry.isPro ? String(localized: "최근 24시간") : String(localized: "최근 6시간"))
                    .scaledFont(11, .medium)
                    .foregroundStyle(Theme.text3)
            }
        }
    }

    /// 무료는 최근 6시간만 그림.
    private var visibleSamples: [UsageSample] {
        guard !entry.isPro else { return entry.samples }
        let start = entry.date.addingTimeInterval(-ChartTimelineProvider.freeSpan)
        return entry.samples.filter { $0.date >= start }
    }

    private func chart(tint: Color, hasWeekly: Bool, hasModel: Bool) -> some View {
        // 초기화 지점에서 선을 끊어 구간마다 따로 그림. 구간이 다르면 series 값이 달라 서로 이어지지 않음.
        let samples = visibleSamples
        let sessions = Array(UsageAnalytics.segments(samples) { $0.session }.enumerated())
        let weeklies = hasWeekly ? Array(UsageAnalytics.segments(samples) { $0.weekly }.enumerated()) : []
        let models = hasModel ? Array(UsageAnalytics.segments(samples) { $0.model }.enumerated()) : []
        return Chart {
            ForEach(sessions, id: \.offset) { item in
                ForEach(item.element, id: \.date) { sample in
                    AreaMark(x: .value(String(localized: "시각"), sample.date), y: .value(String(localized: "사용률"), (sample.session ?? 0) * 100), series: .value(String(localized: "구간"), "session-\(item.offset)"), stacking: .unstacked)
                        .foregroundStyle(tint.opacity(0.35))
                        .interpolationMethod(.stepEnd)
                    LineMark(x: .value(String(localized: "시각"), sample.date), y: .value(String(localized: "사용률"), (sample.session ?? 0) * 100), series: .value(String(localized: "한도"), "session-\(item.offset)"))
                        .foregroundStyle(tint)
                        .lineStyle(StrokeStyle(lineWidth: 2.5))
                        .interpolationMethod(.stepEnd)
                }
            }
            ForEach(weeklies, id: \.offset) { item in
                ForEach(item.element, id: \.date) { sample in
                    LineMark(x: .value(String(localized: "시각"), sample.date), y: .value(String(localized: "사용률"), (sample.weekly ?? 0) * 100), series: .value(String(localized: "한도"), "weekly-\(item.offset)"))
                        .foregroundStyle(Theme.ink)
                        .lineStyle(StrokeStyle(lineWidth: 2, dash: [4, 3]))
                }
            }
            ForEach(models, id: \.offset) { item in
                ForEach(item.element, id: \.date) { sample in
                    LineMark(x: .value(String(localized: "시각"), sample.date), y: .value(String(localized: "사용률"), (sample.model ?? 0) * 100), series: .value(String(localized: "한도"), "model-\(item.offset)"))
                        .foregroundStyle(Theme.modelLine)
                        .lineStyle(StrokeStyle(lineWidth: 2))
                }
            }
        }
        .chartYScale(domain: 0...100)
        .chartXScale(domain: entry.date.addingTimeInterval(-ChartTimelineProvider.span)...entry.date)
        .chartYAxis {
            AxisMarks(position: .leading, values: [0, 50, 100]) { value in
                AxisGridLine().foregroundStyle(Theme.grid)
                AxisValueLabel {
                    if let percent = value.as(Int.self) {
                        Text("\(percent)%").scaledFont(9, .bold).foregroundStyle(Theme.text3)
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: .hour, count: 6)) { _ in
                AxisGridLine().foregroundStyle(Theme.grid)
                AxisValueLabel(format: .dateTime.hour(), centered: false)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Theme.text3)
            }
        }
        .overlay {
            if visibleSamples.count < 2 && entry.isPro {
                Text("기록 누적 시 그래프 표시")
                    .scaledFont(12, .heavy)
                    .foregroundStyle(Theme.text3)
            }
        }
    }
}

/// 무료 그래프의 앞쪽 18시간을 덮는 잠금. 누르면 앱의 Pro 화면.
private struct FreeLockOverlay: View {
    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width * CGFloat(1 - ChartTimelineProvider.freeSpan / ChartTimelineProvider.span)
            Link(destination: WidgetLink.pro) {
                ZStack {
                    Rectangle()
                        .fill(Theme.card.opacity(0.88))
                    VStack(spacing: 6) {
                        Image(systemName: "lock.fill")
                            .scaledFont(18, .black)
                            .foregroundStyle(Theme.ink)
                        Text("Pro로 24시간 보기")
                            .scaledFont(11, .black)
                            .foregroundStyle(Theme.onAccent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .brutalPanel(fill: Theme.accent, radius: 4, shadow: 0, border: 2)
                    }
                }
                .frame(width: width, height: proxy.size.height)
            }
        }
    }
}

private struct LimitFigure: View {
    let title: String
    let window: LimitWindow?
    let now: Date
    let large: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .scaledFont(11, .heavy)
                .foregroundStyle(Theme.text3)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(UsageText.percent(window))
                .scaledFont(large ? 30 : 20, .black)
                .foregroundStyle(Theme.ink)
                .valueText()
            Text(UsageText.resetLong(window?.resetsAt, now: now))
                .scaledFont(10, .bold)
                .foregroundStyle(Theme.text3)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }
}

private struct Legend: View {
    let color: Color
    let text: String
    var dashed = false

    var body: some View {
        HStack(spacing: 4) {
            Rectangle()
                .fill(color)
                .frame(width: 14, height: dashed ? 2 : 4)
            Text(text)
                .scaledFont(11, .heavy)
                .foregroundStyle(Theme.ink)
        }
    }
}
