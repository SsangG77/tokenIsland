import SwiftUI

@main
struct TokenIslandApp: App {
    @StateObject private var model = AppModel()

    init() {
        UsageNotifications.showWhileAppIsOpen()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
        }
    }
}
