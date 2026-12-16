import SwiftUI

@main
struct TokenIslandApp: App {
    @StateObject private var model = AppModel.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        UsageNotifications.showWhileAppIsOpen()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .task { model.startAutoRefresh() }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                // 앱이 앞에 있는 동안 1분마다 갱신하고 기록함.
                model.startAutoRefresh()
            case .background:
                model.stopAutoRefresh()
                // 앱을 닫아도 사용량을 갱신해 알림이 제때 오고 기록이 남게 함.
                BackgroundRefresh.schedule()
            default:
                break
            }
        }
        .backgroundTask(.appRefresh(BackgroundRefresh.identifier)) {
            await BackgroundRefresh.run()
        }
    }
}
