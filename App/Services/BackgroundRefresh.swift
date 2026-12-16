import BackgroundTasks
import Foundation

/// 앱을 닫아 둔 동안의 사용량 갱신. 알림(임계값, 예측)이 앱을 열 때가 아니라 한도에 닿은 무렵에 오게 함.
/// 실행 시각은 iOS가 정함. 요청한 간격보다 늦을 수 있고, 저전력 모드이거나 앱을 강제 종료했으면 돌지 않음.
enum BackgroundRefresh {
    /// Info.plist의 BGTaskSchedulerPermittedIdentifiers와 같아야 함.
    static let identifier = "com.ssangg77.tokenisland.refresh"
    /// iOS에 요청하는 최소 간격. 실제 실행은 iOS가 정해 이보다 늦음. 짧게 요청해도 불이익은 없어 5분으로 둠.
    static let interval: TimeInterval = 5 * 60

    /// 다음 갱신을 예약함. 앱이 뒤로 갈 때와 갱신이 돌 때마다 호출함. 같은 ID의 이전 예약은 바뀜.
    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: interval)
        try? BGTaskScheduler.shared.submit(request)
    }

    /// iOS가 깨웠을 때 실행함. 다음 예약을 먼저 걸어, 조회가 시간 안에 끝나지 않아도 이어지게 함.
    @MainActor
    static func run() async {
        schedule()
        await AppModel.shared.refresh(inBackground: true)
    }
}
