import AppTrackingTransparency
import Combine
import GoogleMobileAds
import SwiftUI
import UserMessagingPlatform

/// AdMob 값. 앱 ID는 Info.plist의 GADApplicationIdentifier에 있음 (project.yml도 같이).
/// 개발 빌드와 TestFlight 빌드는 Google 공개 테스트 단위, App Store 빌드만 실제 단위.
/// 실제 광고를 개발 중에 누르면 계정이 정지될 수 있고, 스토어에 없는 앱은 실제 광고가 거의 오지 않아 자리 확인이 안 되기 때문.
enum AdsConfig {
    /// 테스트 단위를 쓰는 빌드인지.
    static var usesTestUnits: Bool {
        #if DEBUG
        return true
        #else
        return BuildChannel.isTestFlight
        #endif
    }

    /// Google 공개 네이티브 테스트 단위.
    private static let testNativeUnitID = "ca-app-pub-3940256099942544/3986624511"

    /// 사용량 화면 카드 사이 ("Usage Native").
    static var usageNativeUnitID: String {
        usesTestUnits ? testNativeUnitID : "ca-app-pub-3545555975398754/9495700615"
    }

    /// 아일랜드 화면 미리보기 아래 ("Island Native").
    static var islandNativeUnitID: String {
        usesTestUnits ? testNativeUnitID : "ca-app-pub-3545555975398754/1617210590"
    }
}

/// 광고 준비 단계. 광고 칸을 미리 잡아 둘지 정할 때 씀.
enum AdsStage: Equatable {
    /// 아직 준비를 시작하지 않음 (Pro이거나 앱이 앞에 오기 전).
    case idle
    case preparing
    /// 동의 정보를 못 받아 광고를 요청할 수 없음.
    case consentUnavailable(String)
    case ready
}

/// 무료 사용자에게 보여 줄 광고 준비. 동의(UMP), 추적 허용(ATT) 요청, SDK 시작 순서로 한 번만 함.
/// Pro 사용자에게는 부르지 않으므로 SDK도 시작하지 않고 동의 창도 뜨지 않음.
@MainActor
final class AdsController: NSObject, ObservableObject, NativeAdLoaderDelegate {
    /// SDK가 시작돼 광고를 요청해도 되는지.
    @Published private(set) var isReady = false
    /// 자리마다 받아 둔 네이티브 광고. 못 받은 자리는 비어 있고 카드도 그리지 않음.
    @Published private(set) var nativeAds: [AdPlacement: NativeAd] = [:]
    /// 준비 단계.
    @Published private(set) var stage: AdsStage = .idle
    /// 자리마다 마지막으로 광고를 못 받은 이유.
    @Published private(set) var loadErrors: [AdPlacement: String] = [:]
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
        stage = .preparing
        defer { isPreparing = false }

        let consentError = await gatherConsent()
        if ATTrackingManager.trackingAuthorizationStatus == .notDetermined {
            _ = await ATTrackingManager.requestTrackingAuthorization()
        }
        // 동의 정보를 못 받았으면 (네트워크 오류 등) 광고를 요청하지 않음. 다음 실행 때 다시 시도함.
        guard ConsentInformation.shared.canRequestAds else {
            stage = .consentUnavailable(consentError ?? String(localized: "동의 상태 미확정"))
            return
        }
        _ = await MobileAds.shared.start()
        isReady = true
        stage = .ready
        loadNativeAds()
    }

    /// 광고가 없는 자리마다 한 개씩 요청함.
    private func loadNativeAds() {
        for placement in AdPlacement.allCases where nativeAds[placement] == nil && loaders[placement] == nil {
            let loader = AdLoader(adUnitID: placement.unitID, rootViewController: nil, adTypes: [.native], options: nil)
            loader.delegate = self
            loaders[placement] = loader
            loadErrors[placement] = nil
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
            let code = (error as NSError).code
            self.loadErrors[placement] = String(localized: "\(error.localizedDescription) (코드 \(code))")
        }
    }

    /// 유럽 등 동의가 필요한 지역이면 Google 동의 창을 띄움. 그 밖의 지역에서는 아무것도 뜨지 않음.
    /// 실패하면 이유를 돌려줌.
    private func gatherConsent() async -> String? {
        let error: Error? = await withCheckedContinuation { continuation in
            ConsentInformation.shared.requestConsentInfoUpdate(with: RequestParameters()) { error in
                continuation.resume(returning: error)
            }
        }
        if let error { return error.localizedDescription }
        do {
            try await ConsentForm.loadAndPresentIfRequired(from: nil)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    /// 이 자리가 요청 중인지.
    func isLoading(_ placement: AdPlacement) -> Bool { loaders[placement] != nil }
}
