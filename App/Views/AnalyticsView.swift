import SwiftUI
import TokenIslandKit

/// 사용 분석: 현재 세션 추이와 예측, 사용 기록, 활동 히트맵, 월 인사이트.
struct AnalyticsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var provider = Provider.claude
    @State private var period = DebugLaunch.period.flatMap(HistoryPeriod.init(rawValue:)) ?? .day
    @State private var loginProvider: Provider?
    @State private var isShowingPro = false
    /// 서비스별로 고른 계정 ID. 고르지 않았으면 첫 계정.
    @State private var selectedAccounts: [Provider: String] = [:]

    /// 고른 서비스의 계정들.
    private var accounts: [Account] { model.accounts(for: provider) }

    /// 지금 보는 계정.
    private var account: Account? {
        selectedAccounts[provider].flatMap { accounts.find($0) } ?? accounts.first
    }

    private var snapshot: UsageSnapshot? {
        account.flatMap { model.snapshot(account: $0) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                ProviderTabs(providers: Provider.shown, selection: $provider)
                // 서비스 탭 아래에서 계정을 고름. 계정이 2개 이상일 때만 보임.
                if accounts.count > 1, let account {
                    AccountTabs(accounts: accounts, tint: provider.tint, selection: account.id) { id in
                        selectedAccounts[provider] = id
                    }
                }
                if model.isDemo(provider) {
                    NoticeBanner(text: String(localized: "개발자 모드: 더미 기록"))
                } else if !model.isConnected(provider) {
                    NoticeBanner(text: String(localized: "흐린 화면은 예시 기록. 로그인 시 실제 기록 자동 누적"))
                }
                content
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
        .background(Theme.background.ignoresSafeArea())
        .tabBarBottomInset()
        .sheet(item: $loginProvider) { provider in
            ProviderLoginSheet(provider: provider)
        }
        .sheet(isPresented: $isShowingPro) {
            ProView()
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text("분석")
                .scaledFont(28, .black)
                .foregroundStyle(Theme.text)
            Spacer()
            if model.hasData(provider), let plan = snapshot?.plan {
                Text(plan)
                    .scaledFont(12, .heavy)
                    .foregroundStyle(Theme.onAccent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .brutalPanel(fill: provider.tint, radius: 4, shadow: 0, border: 2)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        let history = account.map { model.history(account: $0) } ?? []
        // 기록을 읽은 뒤의 시각. 먼저 잡으면 방금 만든 마지막 기록이 구간 밖으로 빠져 선 끝이 짧아짐.
        let now = Date()
        if !model.hasData(provider) {
            let target = provider
            let sample = UsageAnalytics.sampleHistory(target, now: now)
            VStack(alignment: .leading, spacing: 16) {
                CurrentSessionSection(snapshot: .sample(target, now: now), history: sample, now: now)
                HistorySection(provider: target, history: sample, period: $period, now: now)
                ActivitySection(provider: target, history: sample, now: now)
            }
            .loginLock(alignment: .top, topPadding: 110) {
                // 무료 연결 수를 넘으면 바로 페이월을 띄움.
                if model.canAddAccount(target) {
                    loginProvider = target
                } else {
                    isShowingPro = true
                }
            }
        } else if let snapshot, history.count >= 2 {
            // 시뮬레이터 화면 확인 때는 사용 기록이 첫 화면에 오도록 세션 카드를 뺌.
            if DebugLaunch.period == nil {
                CurrentSessionSection(snapshot: snapshot, history: history, now: now)
            }
            // 무료는 3일 넘는 기록을 흐리게 보여 주고 Pro 버튼을 겹침.
            HistorySection(provider: provider, snapshot: snapshot, history: UsageAnalytics.filled(history, snapshot: snapshot, now: now), period: $period, now: now, onPro: { isShowingPro = true })
            ActivitySection(provider: provider, history: history, now: now)
                .proLock(!model.isPro, title: String(localized: "Pro로 22주 활동 보기")) { isShowingPro = true }
            InsightsSection(provider: provider, history: history, now: now, compare: compareRows)
                .proLock(!model.isPro, title: String(localized: "Pro로 월 인사이트 보기")) { isShowingPro = true }
        } else {
            NoticeBanner(text: String(localized: "기록 누적 중. 앱 사용 중 1분마다, 앱을 닫아 둔 동안은 위젯과 백그라운드 갱신 때 저장"))
        }
    }

    /// 계정 비교. 기록이 있는 계정의 두 번째 한도 평균.
    private var compareRows: [CompareItem] {
        model.displayAccounts.compactMap { item in
            guard model.snapshot(account: item) != nil,
                  let average = UsageAnalytics.insights(model.history(account: item)).averageWeekly else { return nil }
            return CompareItem(id: item.id, provider: item.provider, name: model.label(item), average: average)
        }
    }
}

struct CompareItem: Identifiable {
    let id: String
    let provider: Provider
    /// 화면에 쓰는 이름. 계정이 여러 개인 서비스는 계정 이름이 붙음.
    let name: String
    let average: Double
}

/// 서비스 탭 아래의 계정 선택 줄.
private struct AccountTabs: View {
    let accounts: [Account]
    let tint: Color
    let selection: String
    let onSelect: (String) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(accounts) { account in
                    let isOn = account.id == selection
                    Button {
                        onSelect(account.id)
                    } label: {
                        Text(account.name)
                            .scaledFont(13, .heavy)
                            .foregroundStyle(isOn ? Theme.onAccent : Theme.ink)
                            .lineLimit(1)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 36)
                            .brutalPanel(fill: isOn ? tint : Theme.card, radius: 4, shadow: isOn ? 2 : 0, border: 2)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("계정 \(account.name)")
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .padding(.trailing, 4)
            .padding(.bottom, 3)
        }
    }
}

enum HistoryPeriod: String, CaseIterable, Identifiable {
    case halfDay = "12h"
    case day = "24h"
    case threeDays = "3d"
    case week = "7d"
    case twoWeeks = "14d"
    case month = "30d"
    case quarter = "90d"

    var id: String { rawValue }

    /// 무료에서 볼 수 있는 기간. 3일까지.
    var isFree: Bool {
        switch self {
        case .halfDay, .day, .threeDays: true
        default: false
        }
    }

    var length: TimeInterval {
        switch self {
        case .halfDay: 12 * 3600
        case .day: 24 * 3600
        case .threeDays: 3 * 86_400
        case .week: 7 * 86_400
        case .twoWeeks: 14 * 86_400
        case .month: 30 * 86_400
        case .quarter: 90 * 86_400
        }
    }

    /// x축 눈금 간격. 12h는 4시간, 24h는 6시간, 3d와 7d는 1일.
    var axisStep: AxisStep {
        switch self {
        case .halfDay: .hours(4)
        case .day: .hours(6)
        case .threeDays, .week: .days(1)
        case .twoWeeks: .days(2)
        case .month: .days(5)
        case .quarter: .days(15)
        }
    }

    /// 주간 초기화를 표시하는 기간. 12h와 24h는 세션 초기화.
    var showsWeekly: Bool {
        switch self {
        case .halfDay, .day: false
        default: true
        }
    }

    /// 막대 수. 한 칸 길이가 눈금 간격을 나눈 값이 되게 맞춤.
    var bucketCount: Int {
        switch self {
        case .halfDay, .day, .threeDays: 24
        case .week, .twoWeeks: 28
        case .month, .quarter: 30
        }
    }
}

/// 분석 화면의 묶음 카드.
private struct SectionCard<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            content
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .brutalPanel()
    }
}

private struct SectionHeading: View {
    let title: String
    var detail: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .scaledFont(18, .black)
                .foregroundStyle(Theme.text)
            Spacer()
            if let detail {
                Text(detail)
                    .scaledFont(12, .medium)
                    .foregroundStyle(Theme.text3)
            }
        }
    }
}

private struct LegendItem: View {
    let color: Color
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 10, height: 10)
            Text(text)
        }
        .scaledFont(12, .medium)
        .foregroundStyle(Theme.text2)
    }
}

/// 차트 그리기 영역. 왼쪽에 % 눈금, 아래에 시간 눈금.
private struct PlotArea {
    let rect: CGRect

    init(size: CGSize, bottom: CGFloat = 22) {
        rect = CGRect(x: 34, y: 8, width: max(1, size.width - 42), height: max(1, size.height - 8 - bottom))
    }

    func x(_ fraction: Double) -> CGFloat {
        rect.minX + rect.width * CGFloat(min(max(fraction, 0), 1))
    }

    func y(_ fraction: Double) -> CGFloat {
        rect.maxY - rect.height * CGFloat(min(max(fraction, 0), 1))
    }

    func point(_ x: Double, _ y: Double) -> CGPoint {
        CGPoint(x: self.x(x), y: self.y(y))
    }

    /// 눈금선, 90% 경고선, % 글자.
    func drawGrid(_ context: inout GraphicsContext) {
        for step in 0...4 {
            let level = Double(step) / 4
            var line = Path()
            line.move(to: CGPoint(x: rect.minX, y: y(level)))
            line.addLine(to: CGPoint(x: rect.maxX, y: y(level)))
            context.stroke(line, with: .color(Theme.grid), lineWidth: 1)
            context.draw(
                Text("\(step * 25)%").font(.system(size: 10, weight: .medium)).foregroundColor(Theme.text4),
                at: CGPoint(x: rect.minX - 6, y: y(level)),
                anchor: .trailing
            )
        }
        var limit = Path()
        limit.move(to: CGPoint(x: rect.minX, y: y(0.9)))
        limit.addLine(to: CGPoint(x: rect.maxX, y: y(0.9)))
        context.stroke(limit, with: .color(Theme.danger), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
    }

    func line(_ points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        for point in points.dropFirst() {
            path.addLine(to: point)
        }
        return path
    }

    /// 값을 초기화 지점에서 끊어 구간별 점 묶음으로 바꿈. 초기화 전후를 선으로 잇지 않기 위함.
    func segments(_ values: [(x: Double, value: Double)]) -> [[CGPoint]] {
        UsageAnalytics.segments(values) { $0.value }.map { $0.map { point($0.x, $0.value) } }
    }

    /// 구간마다 꺾은선을 따로 그림. 초기화 뒤 새 구간에 점이 아직 하나뿐이면 점으로 표시.
    /// 초기화 전에 점 하나만 남은 구간은 그리지 않음(이전 구간의 끝 값이라 혼자 떠 보임).
    /// 기록이 점 하나뿐이어도 점으로 표시.
    func stroke(_ context: inout GraphicsContext, _ segments: [[CGPoint]], color: Color, style: StrokeStyle) {
        for (index, points) in segments.enumerated() {
            if points.count == 1, index == segments.count - 1, index > 0 || segments.count == 1, let only = points.first {
                let radius = max(2, style.lineWidth)
                context.fill(Path(ellipseIn: CGRect(x: only.x - radius, y: only.y - radius, width: radius * 2, height: radius * 2)), with: .color(color))
            }
            context.stroke(line(points), with: .color(color), style: style)
        }
    }
}

/// 추가 한도(세션, 주간, 모델 외에 서비스가 주는 한도)의 범례. 없으면 아무것도 안 보임.
private struct ExtraLegend: View {
    let names: [String]

    var body: some View {
        if !names.isEmpty {
            // 이름이 길 수 있어 한 줄에 2개씩 둠.
            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], alignment: .leading, spacing: 6) {
                ForEach(Array(names.enumerated()), id: \.element) { index, name in
                    LegendItem(color: Theme.extraLine(index), text: name)
                        .lineLimit(1)
                }
            }
        }
    }

    /// 그래프에 그릴 추가 한도 이름. 지금 값에 있는 것 먼저, 그다음 기록에만 있는 것. 최대 4개.
    static func names(snapshot: UsageSnapshot?, history: [UsageSample]) -> [String] {
        var names = (snapshot?.extras ?? []).map(\.name)
        for name in UsageAnalytics.extraNames(history) where !names.contains(name) {
            names.append(name)
        }
        var seen = Set<String>()
        return Array(names.filter { seen.insert($0).inserted }.prefix(4))
    }
}

// MARK: 현재 세션

private struct CurrentSessionSection: View {
    let snapshot: UsageSnapshot
    let history: [UsageSample]
    let now: Date

    var body: some View {
        SectionCard {
            SectionHeading(title: snapshot.title(.session), detail: resetText)
            Canvas { context, size in
                draw(&context, size: size)
            }
            .frame(height: 200)
            .accessibilityLabel("현재 세션, 주간, 추가 한도 사용률 추이, 재설정까지 예측 포함")
            HStack(spacing: 16) {
                LegendItem(color: snapshot.provider.tint, text: snapshot.tag(.session))
                if snapshot.provider.kinds.contains(.weekly) {
                    LegendItem(color: Theme.weeklyLine, text: snapshot.tag(.weekly))
                }
                if snapshot.model != nil {
                    LegendItem(color: Theme.modelLine, text: snapshot.tag(.model))
                }
                LegendItem(color: Theme.text4, text: String(localized: "점선은 예측"))
            }
            ExtraLegend(names: extraNames)
            WarnBanner(text: forecastText)
        }
    }

    private var windowLength: TimeInterval { snapshot.length(.session) }

    /// 서비스가 주는 추가 한도 이름. 지금 값에 있는 것 먼저, 그다음 기록에 있는 것.
    private var extraNames: [String] {
        ExtraLegend.names(snapshot: snapshot, history: history)
    }

    /// 세션 창의 끝. 초기화 시각을 모르면 지금부터 1시간 뒤로 둠.
    private var windowEnd: Date {
        if let reset = snapshot.session?.resetsAt, reset > now { return reset }
        return now.addingTimeInterval(3600)
    }

    private var windowStart: Date { windowEnd.addingTimeInterval(-windowLength) }

    /// 서비스가 준 초기화 시각이 있음. 없으면 창 위치가 추정값.
    private var hasKnownReset: Bool {
        guard let reset = snapshot.session?.resetsAt else { return false }
        return reset > now
    }

    private var resetText: String {
        guard let reset = snapshot.session?.resetsAt, reset > now else { return String(localized: "재설정 시각 미확인") }
        return String(localized: "재설정 \(reset.formatted(date: .omitted, time: .shortened))")
    }

    private var projectedSession: Double? {
        guard let session = snapshot.session else { return nil }
        return Forecast.projectedFraction(window: session, windowLength: windowLength, now: now)
    }

    private var forecastText: String {
        guard let projected = projectedSession else { return String(localized: "예측에 필요한 초기화 시각 미확인") }
        let percent = Int((projected * 100).rounded())
        if projected >= 1 {
            return UsageText.forecastWarning(snapshot, now: now) ?? String(localized: "현재 속도 기준 재설정 전 한도 도달 예상")
        }
        return String(localized: "현재 속도 기준 재설정 전 \(percent)% 예상, 한도 여유 충분")
    }

    private func position(_ date: Date) -> Double {
        date.timeIntervalSince(windowStart) / windowLength
    }

    private func draw(_ context: inout GraphicsContext, size: CGSize) {
        let plot = PlotArea(size: size)
        plot.drawGrid(&context)

        let nowX = position(now)
        let tint = snapshot.provider.tint

        /// 창 시작점, 기록, 지금 값을 이어 초기화 지점에서 끊은 구간.
        /// 앱을 닫아 둔 동안 기록이 없어도 세션 시작부터 지금까지 선이 보이게 시작점을 넣음.
        func segments(_ value: (UsageSample) -> Double?, current: Double?, start: UsageAnalytics.WindowStart = .lastBefore) -> [[CGPoint]] {
            let values = UsageAnalytics.windowPoints(history, from: windowStart, to: now, start: start, current: current, value: value)
                .map { (x: position($0.date), value: $0.value) }
            return plot.segments(values)
        }
        // 세션은 창 시작에 0에서 출발. 초기화 시각을 모르면 창 시작도 추정이라 시작점을 넣지 않음.
        let sessionStart: UsageAnalytics.WindowStart = hasKnownReset ? .zero : .none
        let sessionSegments = segments({ $0.session }, current: snapshot.session?.usedFraction, start: sessionStart)
        let weeklySegments = segments({ $0.weekly }, current: snapshot.weekly?.usedFraction)
        let modelSegments = segments({ $0.model }, current: snapshot.model?.usedFraction)

        for points in sessionSegments {
            guard let first = points.first, let last = points.last, points.count > 1 else { continue }
            var area = plot.line(points)
            area.addLine(to: CGPoint(x: last.x, y: plot.rect.maxY))
            area.addLine(to: CGPoint(x: first.x, y: plot.rect.maxY))
            area.closeSubpath()
            context.fill(area, with: .color(tint.opacity(0.16)))
        }
        plot.stroke(&context, sessionSegments, color: tint, style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))
        plot.stroke(&context, weeklySegments, color: Theme.weeklyLine, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
        plot.stroke(&context, modelSegments, color: Theme.modelLine, style: StrokeStyle(lineWidth: 2, lineJoin: .round))

        // 추가 한도. 이름마다 선 하나.
        for (index, name) in extraNames.enumerated() {
            let extraSegments = segments({ $0.extras?[name] }, current: snapshot.extras?.first(where: { $0.name == name })?.window.usedFraction)
            if extraSegments.count == 1, extraSegments[0].count == 1, let only = extraSegments[0].first {
                // 기록이 아직 한 점뿐이면 점으로 표시.
                context.fill(Path(ellipseIn: CGRect(x: only.x - 3, y: only.y - 3, width: 6, height: 6)), with: .color(Theme.extraLine(index)))
            }
            plot.stroke(&context, extraSegments, color: Theme.extraLine(index), style: StrokeStyle(lineWidth: 1.8, lineJoin: .round))
        }

        // 지금부터 재설정까지의 예측. 점선.
        if let current = snapshot.session?.usedFraction, let projected = projectedSession {
            let forecast = plot.line([plot.point(nowX, current), plot.point(1, min(projected, 1))])
            context.stroke(forecast, with: .color(tint), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
        }
        if let weekly = snapshot.weekly,
           let projected = Forecast.projectedFraction(window: weekly, windowLength: snapshot.length(.weekly), now: now) {
            // 세션 창이 끝날 때의 주간 사용률.
            let weeklyRate = (projected - weekly.usedFraction) / max(1, weekly.resetsAt?.timeIntervalSince(now) ?? 1)
            let atReset = weekly.usedFraction + weeklyRate * windowEnd.timeIntervalSince(now)
            let forecast = plot.line([plot.point(nowX, weekly.usedFraction), plot.point(1, min(max(atReset, 0), 1))])
            context.stroke(forecast, with: .color(Theme.weeklyLine), style: StrokeStyle(lineWidth: 1.6, dash: [5, 4]))
        }

        var nowLine = Path()
        nowLine.move(to: CGPoint(x: plot.x(nowX), y: plot.rect.minY))
        nowLine.addLine(to: CGPoint(x: plot.x(nowX), y: plot.rect.maxY))
        context.stroke(nowLine, with: .color(Theme.ink), lineWidth: 1)

        var resetLine = Path()
        resetLine.move(to: CGPoint(x: plot.rect.maxX, y: plot.rect.minY))
        resetLine.addLine(to: CGPoint(x: plot.rect.maxX, y: plot.rect.maxY))
        context.stroke(resetLine, with: .color(tint), style: StrokeStyle(lineWidth: 1.4, dash: [3, 3]))

        let labelY = plot.rect.maxY + 12
        context.draw(
            Text(windowStart.formatted(date: .omitted, time: .shortened)).font(.system(size: 10, weight: .medium)).foregroundColor(Theme.text4),
            at: CGPoint(x: plot.rect.minX, y: labelY), anchor: .leading
        )
        if nowX > 0.25 && nowX < 0.8 {
            context.draw(
                Text("지금").font(.system(size: 10, weight: .medium)).foregroundColor(Theme.text),
                at: CGPoint(x: plot.x(nowX), y: labelY), anchor: .center
            )
        }
        context.draw(
            Text("재설정").font(.system(size: 10, weight: .medium)).foregroundColor(tint),
            at: CGPoint(x: plot.rect.maxX, y: labelY), anchor: .trailing
        )
    }
}

// MARK: 사용 기록

private struct ResetMark: Identifiable {
    let id: Int
    /// 그래프 안 가로 위치(0~1).
    let x: Double
    let isWeekly: Bool
}

private struct HistorySection: View {
    let provider: Provider
    /// 지금 값. 추가 한도 이름을 정할 때 씀.
    var snapshot: UsageSnapshot? = nil
    let history: [UsageSample]
    @Binding var period: HistoryPeriod
    let now: Date
    /// 잠긴 기간의 Pro 버튼을 눌렀을 때.
    var onPro: () -> Void = {}
    @EnvironmentObject private var model: AppModel

    private var bucketCount: Int { period.bucketCount }

    /// 아래 초기화 표시에 쓰는 한도. 막대는 항상 세션 최고치, 주간과 모델별은 선.
    /// 7d부터는 세션 초기화가 칸마다 있어 주간 초기화만 표시.
    private var resetMetric: LimitKind {
        period.showsWeekly && provider.kinds.contains(.weekly) ? .weekly : .session
    }

    /// 세션 창마다 블록 하나로 그릴 때 그 블록들. 창이 하루보다 길거나(Grok, Cursor),
    /// 창이 너무 많아 한 블록이 점처럼 얇아지는 기간(30d, 90d)은 nil이고 칸별 최고치로 그림.
    private func sessionBlocks(from start: Date) -> [UsageAnalytics.SessionBlock]? {
        let window = snapshot?.length(.session) ?? provider.length(.session)
        guard window > 0, window <= 86_400, period.length / window <= 70 else { return nil }
        let reset = snapshot?.session?.resetsAt.flatMap { $0 > now ? $0 : nil }
        return UsageAnalytics.sessionBlocks(
            history, from: start, to: now, window: window, currentStart: reset?.addingTimeInterval(-window)
        )
    }

    private var hasWeekly: Bool {
        provider.kinds.contains(.weekly) || history.contains(where: { $0.weekly != nil })
    }

    private var hasModel: Bool {
        snapshot?.model != nil || history.contains(where: { $0.model != nil })
    }

    var body: some View {
        let start = now.addingTimeInterval(-period.length)
        let buckets = UsageAnalytics.buckets(history, from: start, to: now, count: bucketCount)
        let ticks = UsageAnalytics.ticks(from: start, to: now, step: period.axisStep)
        let blocks = sessionBlocks(from: start)
        SectionCard {
            SectionHeading(title: String(localized: "사용 기록"))
            periodTabs
            if !model.isPro {
                Text("무료는 최근 3일까지 표시. 7d부터는 Pro에서 전체 확인")
                    .scaledFont(12, .medium)
                    .foregroundStyle(Theme.text3)
            }
            Canvas { context, size in
                draw(&context, size: size, buckets: buckets, blocks: blocks, ticks: ticks, start: start)
            }
            .frame(height: 194)
            .overlay(alignment: .bottom) {
                resetMarks(buckets, blocks: blocks, start: start)
            }
            .accessibilityLabel("\(period.rawValue) 사용 기록: 막대는 세션 최고치, 선은 주간, 모델별, 추가 한도 사용률, 아래 표시는 초기화 시점")
            .proLock(!model.isPro && !period.isFree, title: String(localized: "Pro로 \(period.rawValue) 기록 보기"), action: onPro)
            HStack(spacing: 14) {
                LegendItem(color: provider.tint, text: String(localized: "\(provider.tag(.session)) 최고치"))
                if hasWeekly {
                    LegendItem(color: Theme.weeklyLine, text: provider.tag(.weekly))
                }
                if hasModel {
                    LegendItem(color: Theme.modelLine, text: provider.tag(.model))
                }
                HStack(spacing: 6) {
                    Image(systemName: "arrow.counterclockwise")
                        .scaledFont(10, .heavy)
                    Text(resetMetric == .weekly ? provider.tag(.weekly) : String(localized: "초기화"))
                }
                .scaledFont(12, .medium)
                .foregroundStyle(Theme.text2)
            }
            ExtraLegend(names: extraNames)
        }
    }

    private var extraNames: [String] {
        ExtraLegend.names(snapshot: snapshot, history: history)
    }

    private var periodTabs: some View {
        HStack(spacing: 0) {
            ForEach(HistoryPeriod.allCases) { item in
                let isOn = item == period
                let isLocked = !model.isPro && !item.isFree
                Button {
                    period = item
                } label: {
                    Text(item.rawValue)
                        .scaledFont(13, isOn ? .heavy : .medium)
                        .foregroundStyle(isOn ? Theme.onAccent : Theme.text)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 36)
                        .background(isOn ? Theme.accent : Color.clear, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .strokeBorder(isOn ? Theme.ink : Color.clear, lineWidth: 2)
                        )
                }
                .buttonStyle(.plain)
                .opacity(isLocked ? 0.6 : 1)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(3)
        .brutalPanel(shadow: 0, border: 2)
    }

    /// 초기화가 있던 칸 아래에 표시를 둠.
    private func resetMarks(_ buckets: [UsageBucket], blocks: [UsageAnalytics.SessionBlock]?, start: Date) -> some View {
        let isWeekly = resetMetric == .weekly
        let marks: [ResetMark]
        if !isWeekly, let blocks {
            // 블록이 시작하는 자리에 맞춤.
            marks = blocks.filter(\.startsAtReset).enumerated().map { index, block in
                ResetMark(id: index, x: block.start.timeIntervalSince(start) / period.length, isWeekly: false)
            }
        } else {
            // 지금 그리는 한도의 초기화만 표시.
            marks = buckets.enumerated().compactMap { index, bucket in
                guard isWeekly ? bucket.weeklyReset : bucket.sessionReset else { return nil }
                return ResetMark(id: index, x: (Double(index) + 0.5) / Double(bucketCount), isWeekly: isWeekly)
            }
        }
        return GeometryReader { proxy in
            let plot = PlotArea(size: proxy.size, bottom: 0)
            ForEach(marks) { mark in
                Image(systemName: "arrow.counterclockwise")
                    .scaledFont(9, .heavy)
                    .foregroundStyle(mark.isWeekly ? Theme.weeklyLine : provider.tint)
                    .position(
                        x: plot.x(mark.x),
                        y: proxy.size.height / 2
                    )
            }
        }
        .frame(height: 18)
    }

    /// x축 눈금 글자. 시간 간격은 시각, 일 간격은 월/일.
    private func tickText(_ date: Date) -> String {
        switch period.axisStep {
        case .hours:
            return date.formatted(.dateTime.hour())
        case .days:
            let parts = Calendar.current.dateComponents([.month, .day], from: date)
            return "\(parts.month ?? 0)/\(parts.day ?? 0)"
        }
    }

    /// x축 눈금선과 글자. 초기화 표시 줄 위에 둠.
    private func drawTicks(_ context: inout GraphicsContext, plot: PlotArea, ticks: [Date], start: Date) {
        for tick in ticks {
            let x = plot.x(tick.timeIntervalSince(start) / period.length)
            var line = Path()
            line.move(to: CGPoint(x: x, y: plot.rect.minY))
            line.addLine(to: CGPoint(x: x, y: plot.rect.maxY + 4))
            context.stroke(line, with: .color(Theme.grid), lineWidth: 1)
            // 양 끝에서는 글자가 잘리지 않게 안쪽으로 붙임.
            let anchor: UnitPoint = x < plot.rect.minX + 16 ? .leading : (x > plot.rect.maxX - 16 ? .trailing : .center)
            context.draw(
                Text(tickText(tick)).font(.system(size: 10, weight: .medium)).foregroundColor(Theme.text4),
                at: CGPoint(x: x, y: plot.rect.maxY + 12),
                anchor: anchor
            )
        }
    }

    private func draw(_ context: inout GraphicsContext, size: CGSize, buckets: [UsageBucket], blocks: [UsageAnalytics.SessionBlock]?, ticks: [Date], start: Date) {
        // 아래 40: 눈금 글자 줄과 초기화 표시 줄.
        let plot = PlotArea(size: size, bottom: 40)
        plot.drawGrid(&context)
        drawTicks(&context, plot: plot, ticks: ticks, start: start)
        guard !buckets.isEmpty else { return }

        // 선이 잘 보이게 세션은 연한 블록으로 붙여 칠함. 90% 기준은 점선이 알려 줌.
        func fillBlock(from left: Double, to right: Double, peak: Double) {
            let x = plot.x(left)
            let top = plot.y(peak)
            let rect = CGRect(x: x, y: top, width: max(1, plot.x(right) - x), height: plot.rect.maxY - top)
            context.fill(Path(rect), with: .color(provider.tint.opacity(0.28)))
        }
        if let blocks {
            for block in blocks {
                let left = block.start.timeIntervalSince(start) / period.length
                fillBlock(from: left, to: block.end.timeIntervalSince(start) / period.length, peak: block.peak)
                // 세션 초기화 시점의 세로선. 아래 표시와 같은 자리.
                if resetMetric == .session, block.startsAtReset {
                    var line = Path()
                    line.move(to: CGPoint(x: plot.x(left), y: plot.rect.minY))
                    line.addLine(to: CGPoint(x: plot.x(left), y: plot.rect.maxY))
                    context.stroke(line, with: .color(provider.tint.opacity(0.35)), lineWidth: 1.5)
                }
            }
        } else {
            for (index, bucket) in buckets.enumerated() {
                guard let peak = bucket.sessionPeak, peak > 0 else { continue }
                fillBlock(from: Double(index) / Double(buckets.count), to: Double(index + 1) / Double(buckets.count), peak: peak)
            }
        }
        // 선은 칸 값이 아니라 기록 전부를 이음. 초기화 지점에서 끊고 새로 그림.
        func strokeLine(_ color: Color, width: CGFloat, value: (UsageSample) -> Double?) {
            let points = UsageAnalytics.linePoints(history, from: start, to: now, value: value)
                .map { (x: $0.date.timeIntervalSince(start) / period.length, value: $0.value) }
            plot.stroke(&context, plot.segments(points), color: color, style: StrokeStyle(lineWidth: width, lineJoin: .round))
        }
        for (extraIndex, name) in extraNames.enumerated() {
            strokeLine(Theme.extraLine(extraIndex), width: 1.8) { $0.extras?[name] }
        }
        strokeLine(Theme.weeklyLine, width: 2.2) { $0.weekly }
        strokeLine(Theme.modelLine, width: 2.2) { $0.model }
    }
}

// MARK: 활동 히트맵

private struct ActivitySection: View {
    let provider: Provider
    let history: [UsageSample]
    let now: Date

    private let weeks = 22

    var body: some View {
        let columns = heatmapColumns
        SectionCard {
            SectionHeading(title: String(localized: "활동"), detail: String(localized: "최근 \(weeks)주"))
            HStack(spacing: 3) {
                ForEach(columns.indices, id: \.self) { column in
                    VStack(spacing: 3) {
                        ForEach(columns[column].indices, id: \.self) { row in
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(color(columns[column][row]))
                                .frame(height: 12)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("최근 \(weeks)주 일별 사용량 히트맵")
            HStack(spacing: 4) {
                Text("적게")
                ForEach(0..<6, id: \.self) { level in
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(color(Double(level) / 5))
                        .frame(width: 12, height: 12)
                }
                Text("많이")
            }
            .scaledFont(11, .medium)
            .foregroundStyle(Theme.text3)
        }
    }

    /// 주 단위 열. 값은 그날 세션 최고치. 기록이 없거나 미래인 날은 nil.
    private var heatmapColumns: [[Double?]] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let peaks = UsageAnalytics.dailyPeaks(history, calendar: calendar)
        let weekday = calendar.component(.weekday, from: today)
        guard let weekStart = calendar.date(byAdding: .day, value: -(weekday - 1), to: today) else { return [] }
        var result: [[Double?]] = []
        for week in stride(from: weeks - 1, through: 0, by: -1) {
            var column: [Double?] = []
            for day in 0..<7 {
                let offset = -week * 7 + day
                if let date = calendar.date(byAdding: .day, value: offset, to: weekStart), date <= today {
                    column.append(peaks[date])
                } else {
                    column.append(nil)
                }
            }
            result.append(column)
        }
        return result
    }

    private func color(_ value: Double?) -> Color {
        guard let value, value > 0.02 else { return Theme.heatEmpty }
        let level = min(5, Int(value * 5) + 1)
        return provider.tint.opacity(0.18 + Double(level) * 0.16)
    }
}

// MARK: 인사이트

private struct StatItem: Identifiable {
    let label: String
    let value: String
    let detail: String
    let color: Color

    var id: String { label }
}

private struct InsightsSection: View {
    let provider: Provider
    let history: [UsageSample]
    let now: Date
    let compare: [CompareItem]

    var body: some View {
        let insights = UsageAnalytics.insights(monthSamples)
        SectionCard {
            SectionHeading(title: String(localized: "인사이트 (\(now.formatted(.dateTime.month(.wide))))"))

            InsightRow(
                icon: "bolt.circle",
                iconColor: Theme.danger,
                title: String(localized: "한도 도달"),
                line: String(localized: "한도에 \(insights.limitHits)번 도달"),
                lineColor: Theme.danger,
                detail: String(localized: "기록이 있는 날 \(insights.activeDays)일")
            )
            InsightRow(
                icon: "gauge.medium",
                iconColor: provider.tint,
                title: String(localized: "구독 가치"),
                line: valueText(insights),
                lineColor: Theme.text2,
                detail: String(localized: "주간 평균 \(percent(insights.averageWeekly)), 한도 도달 \(insights.limitHits)회")
            )

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                ForEach(stats(insights)) { stat in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(stat.label)
                            .scaledFont(12, .medium)
                            .foregroundStyle(Theme.text2)
                        Text(stat.value)
                            .scaledFont(28, .black)
                            .foregroundStyle(stat.color)
                        Text(stat.detail)
                            .scaledFont(11, .medium)
                            .foregroundStyle(Theme.text3)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .brutalPanel(fill: Theme.inset, shadow: 0, border: 2)
                }
            }

            if compare.count > 1 {
                VStack(alignment: .leading, spacing: 10) {
                    Text("구독 \(compare.count)개 비교")
                        .scaledFont(16, .black)
                        .foregroundStyle(Theme.text)
                    ForEach(compare) { item in
                        VStack(spacing: 4) {
                            HStack {
                                Text(item.name)
                                    .scaledFont(12, .heavy)
                                    .foregroundStyle(Theme.ink)
                                Spacer()
                                Text("\(item.provider.tag(.weekly)) 평균 \(percent(item.average))")
                                    .scaledFont(12, .medium)
                                    .foregroundStyle(Theme.text2)
                            }
                            UsageBar(fraction: item.average, tint: item.provider.tint, height: 12)
                        }
                    }
                    if let lowest = compare.min(by: { $0.average < $1.average }), lowest.average < 0.2 {
                        Text("\(lowest.name) 사용률 저조. 요금제 하향 검토 가능")
                            .scaledFont(12, .medium)
                            .foregroundStyle(Theme.text3)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .brutalPanel(fill: Theme.inset, shadow: 0, border: 2)
            }
        }
    }

    /// 이번 달 기록.
    private var monthSamples: [UsageSample] {
        let calendar = Calendar.current
        guard let start = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) else { return history }
        return history.filter { $0.date >= start }
    }

    private func percent(_ value: Double?) -> String {
        guard let value else { return "-" }
        return "\(Int((value * 100).rounded()))%"
    }

    private func valueText(_ insights: UsageInsights) -> String {
        guard let average = insights.averageWeekly else { return String(localized: "기록 추가 필요") }
        if average >= 0.4 { return String(localized: "요금제 충분히 활용 중") }
        if average >= 0.15 { return String(localized: "적정 활용") }
        return String(localized: "낮은 활용도. 하위 요금제로도 충분할 가능성")
    }

    private func stats(_ insights: UsageInsights) -> [StatItem] {
        var items = [
            StatItem(label: String(localized: "많이 쓴 날"), value: "\(insights.heavyDays)", detail: String(localized: "90% 이상인 날"), color: Theme.danger),
            StatItem(label: String(localized: "적게 쓴 날"), value: "\(insights.lightDays)", detail: String(localized: "25% 미만인 날"), color: Theme.good),
            StatItem(label: String(localized: "평균 \(provider.tag(.session))"), value: percent(insights.averageSession), detail: provider.title(.session), color: provider.tint),
            StatItem(label: String(localized: "평균 \(provider.tag(.weekly))"), value: percent(insights.averageWeekly), detail: provider.title(.weekly), color: provider.tint),
        ]
        if insights.averageModel != nil {
            items.append(StatItem(label: String(localized: "평균 \(provider.tag(.model))"), value: percent(insights.averageModel), detail: provider.title(.model), color: Theme.modelLine))
        }
        return items
    }
}

private struct InsightRow: View {
    let icon: String
    let iconColor: Color
    let title: String
    let line: String
    let lineColor: Color
    let detail: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .scaledFont(30, .medium)
                .foregroundStyle(iconColor)
                .frame(width: 36)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .scaledFont(16, .black)
                    .foregroundStyle(Theme.text)
                Text(line)
                    .scaledFont(13, .medium)
                    .foregroundStyle(lineColor)
                Text(detail)
                    .scaledFont(12, .medium)
                    .foregroundStyle(Theme.text3)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .brutalPanel(fill: Theme.inset, shadow: 0, border: 2)
    }
}
