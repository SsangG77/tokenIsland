import AppTrackingTransparency
import Combine
import GoogleMobileAds
import SwiftUI
import UserMessagingPlatform

/// AdMob 값. 앱 ID는 Info.plist의 GADApplicationIdentifier에 있음 (project.yml도 같이).
enum AdsConfig {
    /// 배너 광고 단위 ID. 개발 빌드는 Google 공개 테스트 단위, 배포 빌드는 실제 단위 ("Free Banner").
    /// 실제 광고를 개발 중에 누르면 계정이 정지될 수 있어 나눔.
    #if DEBUG
    static let bannerUnitID = "ca-app-pub-3940256099942544/2435281174"
    #else
    static let bannerUnitID = "ca-app-pub-3545555975398754/6712403414"
    #endif
}

/// 무료 사용자에게 보여 줄 광고 준비. 동의(UMP), 추적 허용(ATT) 요청, SDK 시작 순서로 한 번만 함.
/// Pro 사용자에게는 부르지 않으므로 SDK도 시작하지 않고 동의 창도 뜨지 않음.
@MainActor
final class AdsController: ObservableObject {
    /// SDK가 시작돼 배너를 띄워도 되는지.
    @Published private(set) var isReady = false
    private var isPreparing = false

    func prepare() async {
        guard !isReady, !isPreparing else { return }
        // 추적 허용 창은 앱이 앞에 있을 때만 뜸. 아니면 다음에 앞으로 올 때 다시 시도함.
        guard UIApplication.shared.applicationState == .active else { return }
        isPreparing = true
        defer { isPreparing = false }

        await gatherConsent()
        if ATTrackingManager.trackingAuthorizationStatus == .notDetermined {
            _ = await ATTrackingManager.requestTrackingAuthorization()
        }
        // 동의 정보를 못 받았으면 (네트워크 오류 등) 광고를 요청하지 않음. 다음 실행 때 다시 시도함.
        guard ConsentInformation.shared.canRequestAds else { return }
        _ = await MobileAds.shared.start()
        isReady = true
    }

    /// 유럽 등 동의가 필요한 지역이면 Google 동의 창을 띄움. 그 밖의 지역에서는 아무것도 뜨지 않음.
    private func gatherConsent() async {
        let error: Error? = await withCheckedContinuation { continuation in
            ConsentInformation.shared.requestConsentInfoUpdate(with: RequestParameters()) { error in
                continuation.resume(returning: error)
            }
        }
        guard error == nil else { return }
        try? await ConsentForm.loadAndPresentIfRequired(from: nil)
    }
}
