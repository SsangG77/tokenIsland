import GoogleMobileAds
import SwiftUI

/// 무료 사용자에게 탭바 바로 위에 보이는 배너 광고 (320x50). Pro에서는 그리지 않음.
struct AdBanner: View {
    var body: some View {
        BannerContainer()
            .frame(width: AdSizeBanner.size.width, height: AdSizeBanner.size.height)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(Theme.tabBar)
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(Theme.ink)
                    .frame(height: Brutal.border)
            }
            .accessibilityLabel("광고")
    }
}

private struct BannerContainer: UIViewRepresentable {
    func makeUIView(context: Context) -> BannerView {
        let banner = BannerView(adSize: AdSizeBanner)
        banner.adUnitID = AdsConfig.bannerUnitID
        banner.load(Request())
        return banner
    }

    func updateUIView(_ uiView: BannerView, context: Context) {}
}
