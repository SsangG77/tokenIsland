import SwiftUI
import TokenIslandKit

/// 서비스 상세: 대표 한도 원형 표시, 두 번째 한도, 최근 7일 최고치.
struct DetailView: View {
    @EnvironmentObject private var model: AppModel
    let provider: Provider
    /// 보여 줄 계정. nil이면 서비스의 첫 계정.
    var accountID: String? = nil

    private var account: Account? {
        let accounts = model.accounts(for: provider)
        return accountID.flatMap { accounts.find($0) } ?? accounts.first
    }

    private var snapshot: UsageSnapshot? {
        account.flatMap { model.snapshot(account: $0) } ?? (accountID == nil ? model.snapshot(for: provider) : nil)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let snapshot {
                    Text(subtitle(snapshot))
                        .scaledFont(12, .medium)
                        .foregroundStyle(Theme.text3)
                    SessionCard(snapshot: snapshot)
                    if snapshot.weekly != nil || snapshot.model != nil || !(snapshot.extras ?? []).isEmpty {
                        WeeklyCard(snapshot: snapshot)
                    }
                    RecentDaysCard(provider: provider, peaks: recentPeaks)
                    Button {
                        Task { await model.toggleLiveActivity() }
                    } label: {
                        Label(
                            model.isLiveActivityRunning ? String(localized: "Live Activity 종료") : String(localized: "Live Activity 시작"),
                            systemImage: "capsule"
                        )
                    }
                    .buttonStyle(PrimaryButtonStyle())
                } else {
                    NoticeBanner(text: String(localized: "사용량 미수신. 설정 탭에서 서비스 연결"))
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(Theme.background.ignoresSafeArea())
        .tabBarBottomInset()
        .navigationTitle(snapshot?.displayName ?? provider.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.background, for: .navigationBar)
    }

    private func subtitle(_ snapshot: UsageSnapshot) -> String {
        let plan = snapshot.plan ?? String(localized: "플랜 정보 미확인")
        if model.isShowingSampleData { return String(localized: "\(plan), 예시 값") }
        if let account, model.isDemo(account) { return String(localized: "\(plan), 더미 값") }
        let count = model.accounts(for: provider).count
        let name = account?.name ?? ""
        return count > 1 ? String(localized: "\(plan), 계정 \(count)개 중 \(name)") : String(localized: "\(plan), 계정 1개")
    }

    /// 오늘까지 7일의 날짜와 대표 한도 최고치.
    private var recentPeaks: [DayPeak] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let history = account.map { model.history(account: $0) } ?? model.history(for: provider)
        let peaks = UsageAnalytics.dailyPeaks(history, calendar: calendar)
        var result: [DayPeak] = []
        for offset in stride(from: 6, through: 0, by: -1) {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { continue }
            result.append(DayPeak(day: day, peak: peaks[day], isToday: offset == 0))
        }
        return result
    }
}

struct DayPeak: Identifiable {
    let day: Date
    let peak: Double?
    let isToday: Bool

    var id: Date { day }
}

private struct SessionCard: View {
    let snapshot: UsageSnapshot

    var body: some View {
        Card(radius: 24, padding: 20) {
            HStack(spacing: 20) {
                ZStack {
                    RingGauge(fraction: snapshot.session?.usedFraction ?? 0, tint: snapshot.provider.tint, lineWidth: 12)
                    VStack(spacing: 2) {
                        Text(UsageText.percent(snapshot.session))
                            .scaledFont(32, .black)
                            .foregroundStyle(Theme.text)
                        Text(snapshot.title(.session))
                            .scaledFont(11, .medium)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .foregroundStyle(Theme.text3)
                    }
                }
                .frame(width: 132, height: 132)

                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("초기화까지")
                            .scaledFont(12, .medium)
                            .foregroundStyle(Theme.text3)
                        countdown
                            .scaledFont(22, .black)
                            .foregroundStyle(Theme.text)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("예상 한도 도달")
                            .scaledFont(12, .medium)
                            .foregroundStyle(Theme.text3)
                        forecast
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    @ViewBuilder
    private var countdown: some View {
        let now = Date()
        if let reset = snapshot.session?.resetsAt, reset > now {
            HourMinuteCountdown(reset: reset, now: now)
                .monospacedDigit()
        } else {
            Text("-")
        }
    }

    @ViewBuilder
    private var forecast: some View {
        let now = Date()
        if let hit = UsageText.limitHitDate(snapshot, now: now) {
            let minutes = max(1, Int(hit.timeIntervalSince(now) / 60))
            Text("\(UsageText.duration(minutes: minutes)) 뒤 (\(hit.formatted(date: .omitted, time: .shortened)))")
                .scaledFont(16, .heavy)
                .foregroundStyle(Theme.warn)
        } else {
            Text("초기화 전 도달 가능성 희박")
                .scaledFont(16, .heavy)
                .foregroundStyle(Theme.good)
        }
    }
}

private struct WeeklyCard: View {
    let snapshot: UsageSnapshot

    var body: some View {
        Card {
            VStack(spacing: 14) {
                if let weekly = snapshot.weekly {
                    row(title: snapshot.title(.weekly), window: weekly, tint: snapshot.provider.tint)
                }
                if let modelWindow = snapshot.model {
                    row(title: snapshot.title(.model), window: modelWindow, tint: Theme.modelLine)
                }
                ForEach(snapshot.extras ?? [], id: \.name) { extra in
                    row(title: extra.name, window: extra.window, tint: snapshot.provider.tint.opacity(0.75))
                }
            }
        }
    }

    private func row(title: String, window: LimitWindow?, tint: Color) -> some View {
        VStack(spacing: 6) {
            HStack {
                Text(title)
                    .foregroundStyle(Theme.text)
                Spacer()
                Text("\(UsageText.percent(window)), \(UsageText.resetLong(window?.resetsAt))")
                    .foregroundStyle(Theme.text2)
            }
            .scaledFont(13, .medium)
            UsageBar(fraction: window?.usedFraction ?? 0, tint: tint, height: 16)
        }
    }
}

private struct RecentDaysCard: View {
    let provider: Provider
    let peaks: [DayPeak]

    private let barHeight: CGFloat = 86

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Text("최근 7일 최고치")
                    .scaledFont(15, .heavy)
                    .foregroundStyle(Theme.text)
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(peaks) { item in
                        VStack(spacing: 6) {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(color(item))
                                .frame(height: max(3, barHeight * CGFloat(item.peak ?? 0)))
                            Text(label(item))
                                .scaledFont(11, .medium)
                                .foregroundStyle(Theme.text3)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: barHeight + 22, alignment: .bottom)
            }
        }
    }

    private func color(_ item: DayPeak) -> Color {
        guard let peak = item.peak else { return Theme.track }
        if peak >= 0.995 { return Theme.danger }
        return item.isToday ? provider.tint : Theme.pastBar
    }

    private func label(_ item: DayPeak) -> String {
        if item.isToday { return String(localized: "오늘") }
        // 기기 언어의 짧은 요일 이름. 한국어 "월", 영어 "Mon".
        let symbols = Calendar.current.shortStandaloneWeekdaySymbols
        let weekday = Calendar.current.component(.weekday, from: item.day)
        return symbols[(weekday - 1) % 7]
    }
}
