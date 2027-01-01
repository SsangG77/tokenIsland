import AppIntents
import SwiftUI
import TokenIslandKit
import WidgetKit

struct UsageEntry: TimelineEntry {
    let date: Date
    let snapshots: [UsageSnapshot]
    /// Pro 사용 중. 무료면 중형 위젯 3번째 칸을 잠금으로 보여 줌.
    var isPro = true
}

/// 앱이 App Group에 저장한 마지막 사용량을 읽음. 값이 오래됐으면 위젯이 직접 조회함(`WidgetFetch`).
struct UsageTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> UsageEntry {
        UsageEntry(date: Date(), snapshots: Provider.sampleSet.map { UsageSnapshot.sample($0) }, isPro: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (UsageEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : current())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<UsageEntry>) -> Void) {
        Task {
            // 앱을 닫아 둔 동안에도 새 값과 사용 기록이 남게 위젯이 직접 조회함.
            await WidgetFetch.runIfNeeded()
            let now = Date()
            let next = now.addingTimeInterval(15 * 60)
            let store = SharedStore.make()
            let snapshots = store.snapshots()
            // 초기화 시각마다 항목을 하나씩 더 둠. 다음 조회 전이라도 그 시각에 0%로 바뀜.
            let dates = [now] + snapshots.upcomingResets(after: now, within: WidgetReset.horizon)
            let entries = dates.map { UsageEntry(date: $0, snapshots: snapshots.resolved(at: $0), isPro: store.isPro) }
            completion(Timeline(entries: entries, policy: .after(next)))
        }
    }

    private func current() -> UsageEntry {
        let store = SharedStore.make()
        let now = Date()
        return UsageEntry(date: now, snapshots: store.snapshots().resolved(at: now), isPro: store.isPro)
    }
}

/// 위젯이 초기화 시각 항목을 미리 만들어 두는 기간.
/// iOS가 15분 뒤 새로 고침을 미룰 수 있어 넉넉히 둠.
enum WidgetReset {
    static let horizon: TimeInterval = 24 * 3600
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
                // 위젯은 칸이 작아서 글자 크기는 한 단계까지만 키움.
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
                .containerBackground(for: .widget) { WidgetBackdrop() }
        }
        .configurationDisplayName("AI 사용량")
        .description("연결한 서비스의 한도 사용률")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

/// 비교 위젯에서 고르는 한도 종류. 서비스마다 이름이 달라서 묶어서 부름.
enum LimitChoice: String, AppEnum {
    case session, weekly, model

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "한도 종류"
    static var caseDisplayRepresentations: [LimitChoice: DisplayRepresentation] = [
        .session: "기본 한도 (5시간 등)",
        .weekly: "주간 한도",
        .model: "모델 한도 (Fable 등)",
    ]

    var kind: LimitKind {
        switch self {
        case .session: .session
        case .weekly: .weekly
        case .model: .model
        }
    }
}

/// 비교 위젯 칸에 숫자로 보여 줄 값. 막대는 언제나 사용률.
enum DisplayChoice: String, AppEnum {
    case usage, remaining, both

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "표시 값"
    static var caseDisplayRepresentations: [DisplayChoice: DisplayRepresentation] = [
        .usage: "사용률",
        .remaining: "남은 시간",
        .both: "사용률과 남은 시간",
    ]

    var showsRemaining: Bool { self != .usage }
}

/// 비교 위젯 설정. 칸마다 AI(계정), 한도 종류, 표시 값을 고름.
struct CompareWidgetIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "보여 줄 사용량"
    static var description = IntentDescription("위젯 두 칸에 표시할 AI, 한도, 표시 값 선택")

    /// 비워 두면 첫 번째로 연결한 AI.
    @Parameter(title: "첫 번째 AI")
    var firstAccount: AccountChoice?

    /// 비워 두면 기본 한도.
    @Parameter(title: "첫 번째 한도")
    var firstLimit: LimitChoice?

    /// 비워 두면 사용률.
    @Parameter(title: "첫 번째 표시 값")
    var firstDisplay: DisplayChoice?

    /// 비워 두면 두 번째로 연결한 AI. AI가 1개면 그 AI.
    @Parameter(title: "두 번째 AI")
    var secondAccount: AccountChoice?

    /// 비워 두면 기본 한도. 첫 번째 칸과 겹치면 주간 한도.
    @Parameter(title: "두 번째 한도")
    var secondLimit: LimitChoice?

    /// 비워 두면 사용률.
    @Parameter(title: "두 번째 표시 값")
    var secondDisplay: DisplayChoice?

    init() {}

    /// 남은 시간을 보여 주는 칸이 있는지.
    var showsRemaining: Bool {
        firstDisplay?.showsRemaining == true || secondDisplay?.showsRemaining == true
    }

    /// AI와 한도를 고르지 않았는지. 그러면 예전처럼 자동으로 채움.
    var isUnset: Bool {
        firstAccount == nil && firstLimit == nil && secondAccount == nil && secondLimit == nil
    }
}

/// 비교 위젯 한 칸에 보여 줄 값.
struct CompareSlot: Identifiable {
    let snapshot: UsageSnapshot
    let kind: LimitKind
    var display: DisplayChoice = .usage
    /// 무료에서 기본 한도가 아닌 한도. 값 대신 자물쇠.
    let isLocked: Bool

    var id: String { "\(snapshot.account)-\(kind.rawValue)-\(display.rawValue)" }
    var window: LimitWindow? { snapshot.window(kind) }
}

struct CompareEntry: TimelineEntry {
    let date: Date
    let slots: [CompareSlot]
    /// 마지막으로 값을 받은 시각.
    let updatedAt: Date?
}

struct CompareTimelineProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> CompareEntry {
        Self.sample()
    }

    func snapshot(for configuration: CompareWidgetIntent, in context: Context) async -> CompareEntry {
        context.isPreview ? Self.sample() : entry(for: configuration)
    }

    func timeline(for configuration: CompareWidgetIntent, in context: Context) async -> Timeline<CompareEntry> {
        await WidgetFetch.runIfNeeded()
        let now = Date()
        let store = SharedStore.make()
        let snapshots = store.snapshots()
        // 초기화 시각마다 항목을 하나씩 더 둠. 다음 조회 전이라도 그 시각에 0%로 바뀜.
        // 남은 시간을 보여 주면 분마다 줄어들게 항목을 더 둠.
        let dates = WidgetTimeline.dates(
            from: now,
            resets: snapshots.upcomingResets(after: now, within: WidgetReset.horizon),
            countsDown: configuration.showsRemaining
        )
        let entries = dates.map { Self.entry(for: configuration, snapshots: snapshots, isPro: store.isPro, at: $0) }
        return Timeline(entries: entries, policy: .after(now.addingTimeInterval(15 * 60)))
    }

    private func entry(for configuration: CompareWidgetIntent) -> CompareEntry {
        let store = SharedStore.make()
        return Self.entry(for: configuration, snapshots: store.snapshots(), isPro: store.isPro, at: Date())
    }

    private static func entry(for configuration: CompareWidgetIntent, snapshots: [UsageSnapshot], isPro: Bool, at now: Date) -> CompareEntry {
        let resolved = snapshots.resolved(at: now)
        let slots = Self.slots(
            snapshots: resolved,
            first: (configuration.firstAccount?.id, configuration.firstLimit?.kind, configuration.firstDisplay ?? .usage),
            second: (configuration.secondAccount?.id, configuration.secondLimit?.kind, configuration.secondDisplay ?? .usage),
            isUnset: configuration.isUnset,
            isPro: isPro
        )
        return CompareEntry(date: now, slots: slots, updatedAt: resolved.map { $0.fetchedAt }.max())
    }

    /// 설정과 저장된 사용량으로 보여 줄 칸을 정함.
    static func slots(
        snapshots: [UsageSnapshot],
        first: (account: String?, kind: LimitKind?, display: DisplayChoice),
        second: (account: String?, kind: LimitKind?, display: DisplayChoice),
        isUnset: Bool,
        isPro: Bool
    ) -> [CompareSlot] {
        guard let head = snapshots.first else { return [] }
        func slot(_ snapshot: UsageSnapshot, _ kind: LimitKind, _ display: DisplayChoice) -> CompareSlot {
            CompareSlot(snapshot: snapshot, kind: kind, display: display, isLocked: !isPro && kind != .session)
        }
        // 설정 전이고 AI가 1개면 그 AI의 한도를 모두 보여 줌.
        if isUnset, snapshots.count == 1 {
            return LimitKind.allCases.filter { $0 == .session || head.window($0) != nil }
                .map { slot(head, $0, $0 == .session ? first.display : second.display) }
        }
        /// 고른 계정이 없거나 지워졌으면 기본 계정.
        func pick(_ account: String?, fallback: UsageSnapshot) -> UsageSnapshot {
            account.flatMap { id in snapshots.first { $0.account == id } } ?? fallback
        }
        /// 그 서비스에 없는 한도를 골랐으면 기본 한도.
        func valid(_ kind: LimitKind?, _ snapshot: UsageSnapshot) -> LimitKind? {
            guard let kind else { return nil }
            return snapshot.window(kind) != nil ? kind : .session
        }
        let firstSnapshot = pick(first.account, fallback: head)
        let firstKind = valid(first.kind, firstSnapshot) ?? .session
        let secondSnapshot = pick(second.account, fallback: snapshots.count > 1 ? snapshots[1] : head)
        var secondKind = valid(second.kind, secondSnapshot) ?? .session
        // 두 칸이 똑같으면 두 번째 칸은 다른 한도로 바꿈. 없으면 한 칸만.
        // 같은 한도를 직접 고르고 표시 값만 다르게 했으면 그대로 둠.
        let isSameLimit = secondSnapshot.account == firstSnapshot.account && secondKind == firstKind
        if isSameLimit, second.kind == nil || second.display == first.display {
            let other = LimitKind.allCases.first { $0 != firstKind && secondSnapshot.window($0) != nil }
            guard let other else { return [slot(firstSnapshot, firstKind, first.display)] }
            secondKind = other
        }
        return [slot(firstSnapshot, firstKind, first.display), slot(secondSnapshot, secondKind, second.display)]
    }

    static func sample() -> CompareEntry {
        let now = Date()
        let slots = Provider.sampleSet.prefix(2).map {
            CompareSlot(snapshot: .sample($0, now: now), kind: .session, isLocked: false)
        }
        return CompareEntry(date: now, slots: slots, updatedAt: now)
    }
}

/// 소형 비교 위젯. 두 값을 막대로 나란히 보여 줌. 위젯 편집에서 칸마다 AI와 한도를 고름.
struct CompareWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "CompareWidget", intent: CompareWidgetIntent.self, provider: CompareTimelineProvider()) { entry in
            CompareWidgetView(entry: entry)
                // 위젯은 칸이 작아서 글자 크기는 한 단계까지만 키움.
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
                .containerBackground(for: .widget) { WidgetBackdrop() }
        }
        .configurationDisplayName("두 AI 비교")
        .description("고른 두 사용량 나란히 표시. 위젯을 길게 눌러 AI, 한도, 표시 값 선택")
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
                CircularView(snapshot: entry.snapshots[0], now: entry.date)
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
            .scaledFont(12, .medium)
            .foregroundStyle(Theme.text3)
            .multilineTextAlignment(.center)
    }
}

private struct SmallRingView: View {
    let snapshot: UsageSnapshot
    let now: Date

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                ProviderBadge(provider: snapshot.provider, size: 16)
                    .accountNumberBadge(snapshot.accountNumber, iconSize: 16)
                FittingText([snapshot.iconSideName], size: 13, weight: .heavy)
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(UsageText.resetShort(snapshot.session?.resetsAt, now: now))
                    .scaledFont(11, .medium)
                    .foregroundStyle(Theme.text3)
                    .valueText()
            }
            ZStack {
                RingGauge(fraction: snapshot.session?.usedFraction ?? 0, tint: snapshot.paceColor(.session, now: now), lineWidth: 10)
                Text(UsageText.percent(snapshot.session))
                    .scaledFont(22, .black)
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack(spacing: 4) {
                Text(UsageText.secondary(snapshot))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                UpdatedClock(date: snapshot.fetchedAt, now: now)
            }
            .scaledFont(11, .medium)
            .foregroundStyle(Theme.text3)
        }
    }
}

/// 마지막 갱신 시각. 예: "↻ 15:41". 칸이 좁은 위젯용.
private struct UpdatedClock: View {
    let date: Date
    let now: Date

    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: "arrow.clockwise")
                .imageScale(.small)
            Text(UsageText.clock(date, now: now))
                .monospacedDigit()
        }
        .valueText()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(UsageText.updatedAt(date, now: now))
    }
}

private struct MediumRingsView: View {
    let entry: UsageEntry

    /// 무료는 2칸만 값을 보여 주고 3번째 칸은 Pro 잠금.
    private var shown: [UsageSnapshot] {
        Array(entry.snapshots.prefix(entry.isPro ? 3 : 2))
    }

    /// 보이는 칸 중 가장 최근에 받은 시각.
    private var updatedAt: Date {
        shown.map(\.fetchedAt).max() ?? entry.date
    }

    var body: some View {
        VStack(spacing: 4) {
            rings
            HStack {
                Spacer(minLength: 0)
                Text(UsageText.updatedAt(updatedAt, now: entry.date))
                    .scaledFont(10, .medium)
                    .foregroundStyle(Theme.text3)
                    .valueText()
            }
        }
    }

    private var rings: some View {
        HStack(alignment: .top, spacing: 12) {
            ForEach(shown, id: \.account) { snapshot in
                VStack(spacing: 6) {
                    ZStack {
                        RingGauge(fraction: snapshot.session?.usedFraction ?? 0, tint: snapshot.paceColor(.session, now: entry.date), lineWidth: 8)
                        Text(UsageText.percent(snapshot.session))
                            .scaledFont(17, .black)
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(width: 68, height: 68)
                    HStack(spacing: 4) {
                        ProviderBadge(provider: snapshot.provider, size: 15)
                            .accountNumberBadge(snapshot.accountNumber, iconSize: 15)
                        FittingText([snapshot.iconSideName], size: 12, weight: .heavy)
                            .foregroundStyle(Theme.ink)
                    }
                    Text(UsageText.resetShort(snapshot.session?.resetsAt, now: entry.date))
                        .scaledFont(11, .medium)
                        .foregroundStyle(Theme.text3)
                        .valueText()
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
                    .scaledFont(20, .black)
                    .foregroundStyle(Theme.ink)
            }
            .frame(width: 68, height: 68)
            Text("Pro")
                .scaledFont(11, .black)
                .foregroundStyle(Theme.onAccent)
                .padding(.horizontal, 8)
                .padding(.vertical, 1)
                .brutalPanel(fill: Theme.accent, radius: 4, shadow: 0, border: 2)
            Text("AI 더 보기")
                .scaledFont(11, .medium)
                .foregroundStyle(Theme.text3)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
    }
}

/// 잠금화면 원형 게이지. 대표 한도 사용률.
private struct CircularView: View {
    let snapshot: UsageSnapshot
    let now: Date

    var body: some View {
        Gauge(value: snapshot.session?.usedFraction ?? 0) {
            ProviderLogo(provider: snapshot.provider, size: 11)
                .accountNumberBadge(snapshot.accountNumber, iconSize: 11)
        } currentValueLabel: {
            Text("\(snapshot.session?.usedPercent ?? 0)")
        }
        .gaugeStyle(.accessoryCircular)
        // 잠금화면에서는 한 가지 색으로 보임. 대기 모드 등 색이 보이는 곳에서만 속도 색.
        .tint(snapshot.paceColor(.session, now: now))
    }
}

/// 잠금화면 직사각형. 한도마다 세로 네모 칸 막대.
/// 무료는 대표 한도만 보여 주고, 두 번째 한도는 흐리게 잠금 표시.
private struct RectangularView: View {
    let snapshot: UsageSnapshot
    let now: Date
    let isPro: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: snapshot.model != nil ? 1 : 3) {
            HStack(spacing: 4) {
                ProviderLogo(provider: snapshot.provider, size: 12)
                    .accessibilityLabel(snapshot.provider.displayName)
                    .accountNumberBadge(snapshot.accountNumber, iconSize: 12)
                FittingText([snapshot.iconSideName], size: 13, weight: .black)
                    .frame(maxWidth: .infinity, alignment: .leading)
                UpdatedClock(date: snapshot.fetchedAt, now: now)
                    .scaledFont(10, .medium)
                    .opacity(0.7)
                Text(UsageText.resetShort(snapshot.session?.resetsAt, now: now))
                    .scaledFont(11, .medium)
                    .valueText()
            }
            LimitSegmentRow(tag: snapshot.tag(.session), window: snapshot.session, isLocked: false, tagWidth: tagWidth, pace: snapshot.pace(.session, now: now))
            if snapshot.weekly != nil {
                LimitSegmentRow(tag: snapshot.tag(.weekly), window: snapshot.weekly, isLocked: !isPro, tagWidth: tagWidth, pace: snapshot.pace(.weekly, now: now))
            }
            if snapshot.model != nil {
                LimitSegmentRow(tag: snapshot.tag(.model), window: snapshot.model, isLocked: !isPro, tagWidth: tagWidth, pace: snapshot.pace(.model, now: now))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 모델 이름(예: Fable) 줄이 있으면 이름 칸을 넓힘.
    private var tagWidth: CGFloat { snapshot.model != nil ? 30 : 20 }
}

private struct LimitSegmentRow: View {
    let tag: String
    let window: LimitWindow?
    /// 무료의 두 번째 한도. 칸은 비워서 흐리게, 값 대신 자물쇠.
    let isLocked: Bool
    var tagWidth: CGFloat = 20
    var pace: UsagePace?

    /// 잠금화면은 시스템이 한 가지 색으로 그려서 색이 보이지 않음.
    /// 대기 모드처럼 색이 보이는 곳에서만 속도 색을 씀.
    @Environment(\.widgetRenderingMode) private var renderingMode

    private var tint: Color {
        guard renderingMode == .fullColor, let pace else { return Color.primary }
        return pace.color
    }

    var body: some View {
        HStack(spacing: 4) {
            Text(tag)
                .scaledFont(10, .heavy)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: tagWidth, alignment: .leading)
            UsageBar(
                fraction: isLocked ? 0 : (window?.usedFraction ?? 0),
                tint: tint,
                height: 9,
                track: Color.primary.opacity(0.25)
            )
            Group {
                if isLocked {
                    Image(systemName: "lock.fill")
                        .scaledFont(9, .black)
                } else {
                    HStack(spacing: 1) {
                        // 색이 안 보이는 잠금화면에서도 초과를 알 수 있게 표시.
                        if pace == .over {
                            Image(systemName: "exclamationmark")
                                .scaledFont(9, .black)
                        }
                        Text(UsageText.percent(window))
                            .scaledFont(10, .heavy)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
            }
            .frame(width: 34, alignment: .trailing)
        }
        .opacity(isLocked ? 0.55 : 1)
    }
}

private struct CompareWidgetView: View {
    let entry: CompareEntry

    /// 두 칸이 같은 계정이면 제목에 아이콘과 이름, 칸에는 한도 이름을 씀.
    private var isSameAccount: Bool {
        Set(entry.slots.map { $0.snapshot.account }).count == 1
    }

    private var hasLocked: Bool { entry.slots.contains { $0.isLocked } }

    /// 이름, 한도, 값이 한 줄에 읽을 만한 크기로 못 들어가는 칸. 윗줄에 이름만, 아랫줄에 한도와 값을 둠.
    /// 두 값을 모두 보여 주거나 이름이 길 때. 소형 위젯 한 줄에서 이름 자리는 한글 5자 정도.
    private func isStacked(_ slot: CompareSlot) -> Bool {
        guard !isSameAccount else { return false }
        if slot.display == .both, !slot.isLocked { return true }
        return Self.widthInHangul(slot.snapshot.iconSideName) > 5
    }

    /// 한글 한 글자를 1로 본 대략의 너비. 영문, 숫자, 공백은 한글의 0.6.
    private static func widthInHangul(_ text: String) -> Double {
        text.reduce(0) { $0 + ($1.isASCII ? 0.6 : 1) }
    }

    private var hasStacked: Bool { entry.slots.contains(where: isStacked) }

    var body: some View {
        if entry.slots.isEmpty {
            EmptyWidgetView()
        } else {
            // 글자가 커서 높이가 모자라면 아래의 업데이트 시각부터 뺌. Pro 안내는 남김.
            ViewThatFits(in: .vertical) {
                content(showsFooter: true)
                content(showsFooter: hasLocked)
            }
            // 소형 위젯은 전체가 한 링크. 잠긴 칸이 있으면 Pro 화면을 엶.
            .widgetURL(hasLocked ? WidgetLink.pro : nil)
        }
    }

    private func content(showsFooter: Bool) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            // 두 줄로 쓰는 칸이 있으면 높이가 빠듯해 제목을 뺌.
            if !hasStacked {
                HStack(spacing: 4) {
                    if isSameAccount {
                        ProviderBadge(provider: entry.slots[0].snapshot.provider, size: 16)
                            .accountNumberBadge(entry.slots[0].snapshot.accountNumber, iconSize: 16)
                        FittingText([entry.slots[0].snapshot.iconSideName], size: 13, weight: .heavy)
                            .foregroundStyle(Theme.text)
                    } else {
                        FittingText([String(localized: "두 AI 비교")], size: 13, weight: .heavy)
                            .foregroundStyle(Theme.text)
                    }
                }
            }
            ForEach(entry.slots) { slot in
                VStack(spacing: 4) {
                    HStack(spacing: 4) {
                        if !isSameAccount {
                            ProviderBadge(provider: slot.snapshot.provider, size: 14)
                                .accountNumberBadge(slot.snapshot.accountNumber, iconSize: 14)
                        }
                        // 값이 먼저 자리를 차지하고, 이름은 남은 너비를 모두 씀.
                        // 빈 칸(Spacer)을 두면 이름과 너비를 나눠 가져서 글자가 잘림.
                        FittingText(titles(slot), size: 12, weight: .medium)
                            .foregroundStyle(Theme.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if !isStacked(slot) { value(slot) }
                    }
                    if isStacked(slot) {
                        HStack(spacing: 4) {
                            FittingText([slot.snapshot.tag(slot.kind)], size: 11, weight: .medium)
                                .foregroundStyle(Theme.text3)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            value(slot)
                        }
                    }
                    UsageBar(
                        fraction: slot.isLocked ? 0 : (slot.window?.usedFraction ?? 0),
                        tint: slot.snapshot.paceColor(slot.kind, now: entry.date),
                        // 무료에서 두 칸이 모두 두 줄이면 높이가 모자라 아래 Pro 안내가 작아짐. 막대를 줄여 자리를 만듦.
                        height: hasLocked && entry.slots.allSatisfy(isStacked) ? 8 : 12
                    )
                }
                .opacity(slot.isLocked ? 0.55 : 1)
            }
            Spacer(minLength: 0)
            if showsFooter {
                Text(hasLocked ? String(localized: "Pro에서 모든 한도 보기") : UsageText.updatedAt(entry.updatedAt ?? entry.date, now: entry.date))
                    .scaledFont(11, .medium)
                    .foregroundStyle(Theme.text3)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        }
    }

    /// 칸의 값. 무료에서 잠긴 칸은 자물쇠.
    @ViewBuilder
    private func value(_ slot: CompareSlot) -> some View {
        if slot.isLocked {
            Image(systemName: "lock.fill")
                .scaledFont(11, .black)
                .foregroundStyle(Theme.ink)
        } else {
            CompareValue(slot: slot, now: entry.date)
        }
    }

    /// 칸 이름. 계정이 서로 다르면 "회사 5h"(계정 이름이 없으면 "Claude 5h"),
    /// 두 줄로 쓰는 칸은 이름만("회사"), 같은 계정이면 한도 이름만 씀. 앞에서부터 자리에 맞는 것을 고름.
    private func titles(_ slot: CompareSlot) -> [String] {
        let tag = slot.snapshot.tag(slot.kind)
        if isStacked(slot) { return [slot.snapshot.iconSideName] }
        if !isSameAccount { return ["\(slot.snapshot.iconSideName) \(tag)"] }
        // 둘 다 보여 주는 칸이 있으면 자리가 좁음. 두 줄의 글자 크기가 어긋나지 않게 모두 짧은 이름("5h")을 씀.
        if entry.slots.contains(where: { $0.display == .both }) { return [tag] }
        return [slot.snapshot.title(slot.kind), tag]
    }
}

/// 비교 위젯 칸의 숫자. 고른 표시 값에 따라 사용률, 남은 시간, 둘 다.
private struct CompareValue: View {
    let slot: CompareSlot
    private var display: DisplayChoice { slot.display }
    let now: Date

    var body: some View {
        HStack(spacing: 5) {
            if display.showsRemaining {
                Text(UsageText.resetShort(slot.window?.resetsAt, now: now))
                    .scaledFont(display == .both ? 11 : 12, display == .both ? .medium : .black)
                    .foregroundStyle(display == .both ? Theme.text3 : Theme.text)
                    .accessibilityLabel(UsageText.resetLong(slot.window?.resetsAt, now: now))
            }
            if display != .remaining {
                Text(UsageText.percent(slot.window))
                    .scaledFont(12, .black)
                    .foregroundStyle(Theme.text)
            }
        }
        .monospacedDigit()
        .valueText()
    }
}
