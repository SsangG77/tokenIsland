import SwiftUI
import UIKit

struct RootView: View {
    init() {
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor(Theme.tabBar)
        appearance.shadowColor = UIColor(Theme.cardBorder)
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
    }
}
