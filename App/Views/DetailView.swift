import SwiftUI
import TokenIslandKit

/// 서비스 상세: 대표 한도 원형 표시, 두 번째 한도, 최근 7일 최고치.
struct DetailView: View {
    @EnvironmentObject private var model: AppModel
    let provider: Provider

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let snapshot = model.snapshot(for: provider) {
                    Text(subtitle(snapshot))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.text3)
                    SessionCard(snapshot: snapshot)
                    if snapshot.weekly != nil || !(snapshot.extras ?? []).isEmpty {
                        WeeklyCard(snapshot: snapshot)
                    }
                    RecentDaysCard(provider: provider, peaks: recentPeaks)
                    Button {
                        Task { await model.toggleLiveActivity() }
                    } label: {
                        Label(
                            model.isLiveActivityRunning ? "Live Activity 종료" : "Live Activity 시작",
                            systemImage: "capsule"
                        )
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(!model.canStartLiveActivity && !model.isLiveActivityRunning)
                } else {
                    NoticeBanner(text: "아직 사용량이 없음. 설정 탭에서 서비스를 연결.")
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(provider.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.background, for: .navigationBar)
    }

    private func subtitle(_ snapshot: UsageSnapshot) -> String {
        let plan = snapshot.plan ?? "플랜 정보 없음"
        return model.isShowingSampleData ? "\(plan), 예시 값" : model.isDemo(provider) ? "\(plan), 더미 값" : "\(plan), 계정 1개"
    }

    /// 오늘까지 7일의 날짜와 대표 한도 최고치.
    private var recentPeaks: [DayPeak] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let peaks = UsageAnalytics.dailyPeaks(model.history(for: provider), calendar: calendar)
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
                            .font(.system(size: 32, weight: .black))
                            .foregroundStyle(Theme.text)
                        Text(snapshot.title(.session))
                            .font(.system(size: 11, weight: .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .foregroundStyle(Theme.text3)
                    }
                }
                .frame(width: 132, height: 132)

                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("초기화까지")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Theme.text3)
                        countdown
                            .font(.system(size: 22, weight: .black))
                            .foregroundStyle(Theme.text)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("예상 한도 도달")
                            .font(.system(size: 12, weight: .medium))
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
            Text(timerInterval: now...reset, countsDown: true)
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
                .font(.system(size: 16, weight: .heavy))
                .foregroundStyle(Theme.warn)
        } else {
            Text("초기화 전 도달 없음")
                .font(.system(size: 16, weight: .heavy))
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
            .font(.system(size: 13, weight: .medium))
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
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(Theme.text)
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(peaks) { item in
                        VStack(spacing: 6) {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(color(item))
                                .frame(height: max(3, barHeight * CGFloat(item.peak ?? 0)))
                            Text(label(item))
                                .font(.system(size: 11, weight: .medium))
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
        return item.isToday ? provider.tint : Color(hex: 0xB9B19A)
    }

    private func label(_ item: DayPeak) -> String {
        if item.isToday { return "오늘" }
        let symbols = ["일", "월", "화", "수", "목", "금", "토"]
        let weekday = Calendar.current.component(.weekday, from: item.day)
        return symbols[(weekday - 1) % 7]
    }
}
