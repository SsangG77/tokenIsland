import SwiftUI

struct RootView: View {
    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("사용량", systemImage: "chart.bar.fill") }
            IslandSettingsView()
                .tabItem { Label("아일랜드", systemImage: "capsule.fill") }
            SettingsView()
                .tabItem { Label("설정", systemImage: "gearshape.fill") }
        }
    }
}
