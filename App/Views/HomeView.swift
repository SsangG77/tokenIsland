import SwiftUI
import TokenIslandKit

/// 홈: 연결된 서비스의 한도 사용률.
struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var loginProvider: Provider?
    @State private var isShowingPro = false

    /// 값을 보여 줄 서비스. 로그인한 서비스와 개발자 모드의 더미 서비스.
    private var liveSnapshots: [UsageSnapshot] {
        model.snapshots.filter { model.hasData($0.provider) }
    }

    /// 로그인 전 서비스. 예시 값을 흐리게 보여 줌.
    private var lockedProviders: [Provider] {
        Provider.shown.filter { !model.hasData($0) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    header
                    if model.isShowingSampleData {
                        NoticeBanner(text: "흐린 카드는 예시 값임. 로그인하면 실제 사용량이 나옴.")
                    }
                    if Provider.shown.contains(where: { model.isDemo($0) }) {
                        NoticeBanner(text: "개발자 모드: 로그인하지 않은 AI는 더미 값임.")
                    }
                    ForEach(model.errorMessages, id: \.self) { message in
                        WarnBanner(text: message)
                    }
                    ForEach(liveSnapshots, id: \.provider) { snapshot in
                        NavigationLink(value: snapshot.provider) {
                            ServiceCard(snapshot: snapshot)
                        }
                        .buttonStyle(.plain)
                    }
                    ForEach(lockedProviders) { provider in
                        ServiceCard(snapshot: .sample(provider))
                            .loginLock {
                                // 무료 연결 수를 넘으면 바로 페이월을 띄움.
                                if model.canConnect(provider) {
                                    loginProvider = provider
                                } else {
                                    isShowingPro = true
                                }
                            }
                            .accessibilityLabel("\(provider.displayName) 로그인")
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
            .background(Theme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Provider.self) { provider in
                DetailView(provider: provider)
            }
            .sheet(item: $loginProvider) { provider in
                ProviderLoginSheet(provider: provider)
            }
            .sheet(isPresented: $isShowingPro) {
                ProView()
            }
            .refreshable { await model.refresh() }
            .task { await model.refresh() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    Task { await model.refresh() }
                }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                Text("사용량")
                    .font(.system(size: 30, weight: .black))
                    .foregroundStyle(Theme.text)
                TimelineView(.periodic(from: Date(), by: 30)) { context in
                    Text(summary(now: context.date))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.text3)
                }
            }
            Spacer()
            Button {
                Task { await model.refresh() }
            } label: {
                ZStack {
                    Color.clear.brutalPanel(fill: Theme.accent, shadow: 3)
                    if model.isRefreshing {
                        ProgressView().tint(Theme.text)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(Theme.text)
                    }
                }
                .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("새로고침")
        }
        .padding(.bottom, 4)
    }

    private func summary(now: Date) -> String {
        if model.isShowingSampleData { return "연결된 서비스 없음" }
        let count = "\(liveSnapshots.count)개 서비스"
        guard let latest = liveSnapshots.map({ $0.fetchedAt }).max() else { return count }
        return "\(count), \(UsageText.updated(latest, now: now))"
    }
}

private struct ServiceCard: View {
    let snapshot: UsageSnapshot

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    ProviderBadge(provider: snapshot.provider, size: 32)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(snapshot.provider.displayName)
                            .font(.system(size: 16, weight: .heavy))
                            .foregroundStyle(Theme.text)
                        if let plan = snapshot.plan {
                            Text(plan)
                                .font(.system(size: 11, weight: .heavy))
                                .foregroundStyle(Theme.ink)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .brutalPanel(fill: snapshot.provider.tint, radius: 4, shadow: 0, border: 2)
                        }
                    }
                    Spacer()
                    Text(UsageText.percent(snapshot.session))
                        .font(.system(size: 24, weight: .black))
                        .foregroundStyle(Theme.ink)
                }

                VStack(spacing: 6) {
                    HStack {
                        Text(snapshot.title(.session))
                        Spacer()
                        Text(UsageText.resetLong(snapshot.session?.resetsAt))
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.text2)
                    UsageBar(fraction: snapshot.session?.usedFraction ?? 0, tint: snapshot.provider.tint, height: 16)
                }

                if let weekly = snapshot.weekly {
                    VStack(spacing: 6) {
                        HStack {
                            Text("\(snapshot.title(.weekly)) \(UsageText.percent(weekly))")
                            Spacer()
                            Text(UsageText.resetLong(weekly.resetsAt))
                        }
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.text2)
                        UsageBar(fraction: weekly.usedFraction, tint: Theme.ink, height: 12)
                    }
                }

                ForEach(snapshot.extras ?? [], id: \.name) { extra in
                    VStack(spacing: 6) {
                        HStack {
                            Text("\(extra.name) \(UsageText.percent(extra.window))")
                            Spacer()
                            Text(UsageText.resetLong(extra.window.resetsAt))
                        }
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.text2)
                        UsageBar(fraction: extra.window.usedFraction, tint: Theme.ink, height: 12)
                    }
                }

                if let warning = UsageText.forecastWarning(snapshot) {
                    WarnBanner(text: warning)
                }
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
