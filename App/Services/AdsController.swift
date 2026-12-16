import AppTrackingTransparency
import Combine
import GoogleMobileAds
import SwiftUI
import UserMessagingPlatform

/// AdMob 값. 앱 ID는 Info.plist의 GADApplicationIdentifier에 있음 (project.yml도 같이).
/// 개발 빌드는 Google 공개 테스트 단위, 배포 빌드는 실제 단위. 실제 광고를 개발 중에 누르면 계정이 정지될 수 있어 나눔.
enum AdsConfig {
    #if DEBUG
    /// Google 공개 네이티브 테스트 단위.
    static let usageNativeUnitID = "ca-app-pub-3940256099942544/3986624511"
    static let islandNativeUnitID = "ca-app-pub-3940256099942544/3986624511"
    #else
    /// 사용량 화면 카드 사이 ("Usage Native").
    static let usageNativeUnitID = "ca-app-pub-3545555975398754/9495700615"
    /// 아일랜드 화면 미리보기 아래 ("Island Native").
    static let islandNativeUnitID = "ca-app-pub-3545555975398754/1617210590"
    #endif
}

/// 무료 사용자에게 보여 줄 광고 준비. 동의(UMP), 추적 허용(ATT) 요청, SDK 시작 순서로 한 번만 함.
/// Pro 사용자에게는 부르지 않으므로 SDK도 시작하지 않고 동의 창도 뜨지 않음.
@MainActor
final class AdsController: NSObject, ObservableObject, NativeAdLoaderDelegate {
    /// SDK가 시작돼 광고를 요청해도 되는지.
    @Published private(set) var isReady = false
    /// 자리마다 받아 둔 네이티브 광고. 못 받은 자리는 비어 있고 카드도 그리지 않음.
    @Published private(set) var nativeAds: [AdPlacement: NativeAd] = [:]
    private var isPreparing = false
    /// 요청 중인 자리.
    private var loaders: [AdPlacement: AdLoader] = [:]

    func prepare() async {
        // 이미 준비됐으면 못 받은 자리만 다시 요청함 (앱이 앞으로 올 때마다 불림).
        if isReady { loadNativeAds() }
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
        loadNativeAds()
    }

    /// 광고가 없는 자리마다 한 개씩 요청함.
    private func loadNativeAds() {
        for placement in AdPlacement.allCases where nativeAds[placement] == nil && loaders[placement] == nil {
            let loader = AdLoader(adUnitID: placement.unitID, rootViewController: nil, adTypes: [.native], options: nil)
            loader.delegate = self
            loaders[placement] = loader
            loader.load(Request())
        }
    }

    nonisolated func adLoader(_ adLoader: AdLoader, didReceive nativeAd: NativeAd) {
        Task { @MainActor in
            guard let placement = self.loaders.first(where: { $0.value === adLoader })?.key else { return }
            self.nativeAds[placement] = nativeAd
            self.loaders[placement] = nil
        }
    }

    nonisolated func adLoader(_ adLoader: AdLoader, didFailToReceiveAdWithError error: Error) {
        Task { @MainActor in
            guard let placement = self.loaders.first(where: { $0.value === adLoader })?.key else { return }
            self.loaders[placement] = nil
        }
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
