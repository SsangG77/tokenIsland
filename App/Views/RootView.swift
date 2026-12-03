import SwiftUI
import UIKit

struct RootView: View {
    /// 위젯의 Pro 칸을 누르면 열림 (tokenisland://pro).
    @State private var isShowingPro = false

    init() {
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor(Theme.tabBar)
        appearance.shadowColor = UIColor(Theme.cardBorder)
        let normal = appearance.stackedLayoutAppearance.normal
        normal.iconColor = UIColor(Theme.text4)
        normal.titleTextAttributes = [.foregroundColor: UIColor(Theme.text4), .font: UIFont.systemFont(ofSize: 10, weight: .heavy)]
        let selected = appearance.stackedLayoutAppearance.selected
        selected.iconColor = UIColor(Theme.ink)
        selected.titleTextAttributes = [.foregroundColor: UIColor(Theme.ink), .font: UIFont.systemFont(ofSize: 10, weight: .black)]
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
    }

    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("사용량", systemImage: "chart.bar.fill") }
            AnalyticsView()
                .tabItem { Label("분석", systemImage: "clock") }
            IslandSettingsView()
                .tabItem { Label("아일랜드", systemImage: "capsule") }
            SettingsView()
                .tabItem { Label("설정", systemImage: "gearshape") }
        }
        .tint(Theme.text)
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
