import SwiftUI
import TokenIslandKit

/// 홈: 연결된 서비스의 한도 사용률.
struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var loginProvider: Provider?
    @State private var isShowingPro = false

    /// 값을 보여 줄 계정. 로그인한 계정과 개발자 모드의 더미 계정.
    /// 같은 서비스의 계정은 서비스 순서대로 이어서 나옴. 추가 계정은 있을 때만 카드가 생김.
    private var liveSnapshots: [UsageSnapshot] {
        model.snapshots.filter { model.hasData($0.provider) }
    }

    /// 로그인 전 서비스. 예시 값을 흐리게 보여 줌.
    private var lockedProviders: [Provider] {
        Provider.shown.filter { !model.hasData($0) }
    }

    /// 두 번째 광고를 이 순서의 카드 바로 뒤에 둠 (0부터 셈).
    /// 첫 광고가 목록 맨 위(1번째 자리)라 2번째 카드 뒤가 목록의 4번째 자리가 됨 (상진 2026-12-14).
    private let secondAdAfterIndex = 1

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    header
                    if model.isShowingSampleData {
                        NoticeBanner(text: String(localized: "흐린 카드는 예시 값. 로그인 시 실제 사용량 표시"))
                    }
                    if Provider.shown.contains(where: { model.isDemo($0) }) {
                        NoticeBanner(text: String(localized: "개발자 모드: 로그인하지 않은 AI는 더미 값"))
                    }
                    ForEach(model.errorMessages, id: \.self) { message in
                        WarnBanner(text: message)
                    }
                    // 광고 1: 카드 목록 1번째 자리.
                    NativeAdCard(placement: .usage)
                    ForEach(Array(liveSnapshots.enumerated()), id: \.element.account) { index, snapshot in
                        NavigationLink(value: AccountRoute(id: snapshot.account, provider: snapshot.provider)) {
                            ServiceCard(snapshot: snapshot)
                        }
                        .buttonStyle(.plain)
                        if index == secondAdAfterIndex {
                            NativeAdCard(placement: .usageSecond)
                        }
                    }
                    ForEach(Array(lockedProviders.enumerated()), id: \.element) { index, provider in
                        ServiceCard(snapshot: .sample(provider))
                            .loginLock {
                                // 무료 연결 수를 넘으면 바로 페이월을 띄움.
                                if model.canAddAccount(provider) {
                                    loginProvider = provider
                                } else {
                                    isShowingPro = true
                                }
                            }
                            .accessibilityLabel("\(provider.displayName) 로그인")
                        if liveSnapshots.count + index == secondAdAfterIndex {
                            NativeAdCard(placement: .usageSecond)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
            .background(Theme.background.ignoresSafeArea())
            .tabBarBottomInset()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: AccountRoute.self) { route in
                DetailView(provider: route.provider, accountID: route.id)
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
                    .scaledFont(30, .black)
                    .foregroundStyle(Theme.text)
                TimelineView(.periodic(from: Date(), by: 30)) { context in
                    Text(summary(now: context.date))
                        .scaledFont(13, .medium)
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
                        ProgressView().tint(Theme.onAccent)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .scaledFont(17, .bold)
                            .foregroundStyle(Theme.onAccent)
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
        if model.isShowingSampleData { return String(localized: "연결된 서비스 0개") }
        let services = Set(liveSnapshots.map(\.provider)).count
        let count = services == liveSnapshots.count ? String(localized: "\(services)개 서비스") : String(localized: "\(services)개 서비스, 계정 \(liveSnapshots.count)개")
        guard let latest = liveSnapshots.map({ $0.fetchedAt }).max() else { return count }
        let updated = UsageText.updated(latest, now: now)
        return String(localized: "\(count), \(updated)")
    }
}

/// 상세 화면으로 갈 계정.
struct AccountRoute: Hashable {
    let id: String
    let provider: Provider
}

private struct ServiceCard: View {
    let snapshot: UsageSnapshot

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    ProviderBadge(provider: snapshot.provider, size: 32)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(snapshot.displayName)
                            .scaledFont(16, .heavy)
                            .foregroundStyle(Theme.text)
                            .fixedSize(horizontal: false, vertical: true)
                        if let plan = snapshot.plan {
                            Text(plan)
                                .scaledFont(11, .heavy)
                                .foregroundStyle(Theme.onAccent)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .brutalPanel(fill: snapshot.provider.tint, radius: 4, shadow: 0, border: 2)
                        }
                    }
                    Spacer()
                    Text(UsageText.percent(snapshot.session))
                        .scaledFont(24, .black)
                        .foregroundStyle(Theme.ink)
                        .valueText()
                }

                VStack(spacing: 6) {
                    HStack {
                        Text(snapshot.title(.session))
                        Spacer()
                        Text(UsageText.resetLong(snapshot.session?.resetsAt))
                    }
                    .scaledFont(12, .medium)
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
                        .scaledFont(12, .medium)
                        .foregroundStyle(Theme.text2)
                        UsageBar(fraction: weekly.usedFraction, tint: Theme.ink, height: 12)
                    }
                }

                if let modelWindow = snapshot.model {
                    VStack(spacing: 6) {
                        HStack {
                            Text("\(snapshot.title(.model)) \(UsageText.percent(modelWindow))")
                            Spacer()
                            Text(UsageText.resetLong(modelWindow.resetsAt))
                        }
                        .scaledFont(12, .medium)
                        .foregroundStyle(Theme.text2)
                        UsageBar(fraction: modelWindow.usedFraction, tint: Theme.modelLine, height: 12)
                    }
                }

                ForEach(snapshot.extras ?? [], id: \.name) { extra in
                    VStack(spacing: 6) {
                        HStack {
                            Text("\(extra.name) \(UsageText.percent(extra.window))")
                            Spacer()
                            Text(UsageText.resetLong(extra.window.resetsAt))
                        }
                        .scaledFont(12, .medium)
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
