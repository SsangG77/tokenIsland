import SwiftUI

/// 하단 탭.
enum RootTab: Hashable, CaseIterable, Identifiable {
    case usage, analytics, island, settings

    var id: Self { self }

    var title: String {
        switch self {
        case .usage: "사용량"
        case .analytics: "분석"
        case .island: "아일랜드"
        case .settings: "설정"
        }
    }

    var systemImage: String {
        switch self {
        case .usage: "chart.bar"
        case .analytics: "clock"
        case .island: "capsule"
        case .settings: "gearshape"
        }
    }
}

struct RootView: View {
    /// 위젯의 Pro 칸을 누르면 열림 (tokenisland://pro).
    @State private var isShowingPro = false
    @State private var selection: RootTab = .usage

    var body: some View {
        TabView(selection: $selection) {
            HomeView()
                .tag(RootTab.usage)
                .toolbar(.hidden, for: .tabBar)
            AnalyticsView()
                .tag(RootTab.analytics)
                .toolbar(.hidden, for: .tabBar)
            IslandSettingsView()
                .tag(RootTab.island)
                .toolbar(.hidden, for: .tabBar)
            SettingsView()
                .tag(RootTab.settings)
                .toolbar(.hidden, for: .tabBar)
        }
        .tint(Theme.text)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            BrutalTabBar(selection: $selection)
        }
        // 알림창 비밀번호 입력 때 키보드를 따라 탭바가 올라오지 않게 함.
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .onOpenURL { url in
            if url.scheme == WidgetLink.scheme, url.host == WidgetLink.proHost {
                isShowingPro = true
            }
        }
        .sheet(isPresented: $isShowingPro) {
            ProView()
        }
    }
}

/// 네오 브루탈리즘 하단 탭바. 위쪽 굵은 선, 고른 탭은 노란 칸 + 하드 섀도.
struct BrutalTabBar: View {
    @Binding var selection: RootTab

    var body: some View {
        HStack(spacing: 8) {
            ForEach(RootTab.allCases) { tab in
                BrutalTabButton(tab: tab, isOn: tab == selection) {
                    selection = tab
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 6)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .background(alignment: .top) {
            Theme.tabBar
                .ignoresSafeArea(edges: .bottom)
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(Theme.ink)
                        .frame(height: Brutal.border)
                }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

private struct BrutalTabButton: View {
    let tab: RootTab
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: tab.systemImage)
                    .symbolVariant(isOn ? .fill : .none)
                    .scaledFont(18, .black)
                    .frame(height: 22)
                Text(tab.title)
                    .scaledFont(11, isOn ? .black : .heavy)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(isOn ? Theme.onAccent : Theme.text3)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(BrutalTabButtonStyle(isOn: isOn))
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
        .accessibilityShowsLargeContentViewer {
            Label(tab.title, systemImage: tab.systemImage)
        }
    }
}

/// 고른 탭은 노란 칸에 그림자, 누르면 그림자 쪽으로 눌림.
private struct BrutalTabButtonStyle: ButtonStyle {
    let isOn: Bool

    @ViewBuilder
    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        if isOn {
            configuration.label
                .brutalPanel(fill: Theme.accent, shadow: pressed ? 0 : 3)
                .offset(x: pressed ? 3 : 0, y: pressed ? 3 : 0)
        } else {
            configuration.label
                .background {
                    if pressed {
                        RoundedRectangle(cornerRadius: Brutal.radius, style: .continuous)
                            .fill(Theme.inset)
                            .overlay(
                                RoundedRectangle(cornerRadius: Brutal.radius, style: .continuous)
                                    .strokeBorder(Theme.ink, lineWidth: Brutal.border)
                            )
                    }
                }
        }
    }
}
