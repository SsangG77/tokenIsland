# 광고 (AdMob)

무료 사용자에게만 탭바 위에 배너(320x50)를 보여 줌. Pro(구매, 개발자 모드)는 광고, 동의 창, SDK 시작이 모두 없음.

코드는 `App/Services/AdsController.swift`, `App/Views/AdBanner.swift`, 붙이는 곳은 `App/Views/RootView.swift`.

## 동작 순서

무료 사용자가 앱을 앞에 띄우면 한 번만 실행함.

1. Google 동의 창 (UMP). 유럽 등 동의가 필요한 지역에서만 뜸.
2. 추적 허용 창 (ATT). 처음 한 번만 뜸. 거절해도 광고는 맞춤 없이 나옴.
3. Google Mobile Ads SDK 시작 후 배너 표시.

동의 정보를 못 받으면 광고를 요청하지 않고 다음 실행 때 다시 시도함.

## 출시 전에 바꿀 것

지금은 Google이 공개한 테스트 ID라 테스트 광고만 나옴. 테스트 ID로는 수익이 없고, 실제 ID로 개발 중에 광고를 누르면 계정이 정지될 수 있음.

| 값 | 위치 | 지금 값 (테스트) |
|---|---|---|
| AdMob 앱 ID | `project.yml`과 `App/Info.plist`의 `GADApplicationIdentifier` | `ca-app-pub-3940256099942544~1458002511` |
| 배너 광고 단위 ID | `AdsConfig.bannerUnitID` | `ca-app-pub-3940256099942544/2435281174` |

- AdMob 계정에서 iOS 앱을 등록하고 배너 광고 단위를 만든 뒤 위 두 값을 바꿈.
- AdMob > 개인정보 보호 및 메시지에서 유럽 규정(GDPR) 메시지를 만들어야 1번 동의 창이 뜸.
- 앱이 스토어에 올라간 뒤 AdMob에서 앱을 스토어와 연결하고 `app-ads.txt`를 올림.

## App Store Connect 개인정보 라벨

광고가 들어간 빌드를 심사에 내기 전에 고쳐야 함. Google 안내: https://developers.google.com/admob/ios/privacy/data-disclosure

| 데이터 | 용도 | 사용자와 연결 | 추적에 사용 |
|---|---|---|---|
| 대략적 위치 (IP 주소 기반) | 제3자 광고, 분석 | 아니오 | 예 |
| 기기 ID (광고 식별자) | 제3자 광고, 분석 | 아니오 | 예 |
| 광고 데이터, 제품 상호작용 | 제3자 광고, 분석 | 아니오 | 예 |
| 진단 (충돌, 성능) | 분석 | 아니오 | 아니오 |

- "이 앱이 추적에 데이터를 사용합니까"는 예로 바꿈.
- 개인정보 처리방침에도 Google AdMob 사용과 수집 항목을 추가함.
- `SKAdNetworkItems` 목록은 Google 안내(https://developers.google.com/admob/ios/quick-start)에서 가져옴. SDK를 올릴 때 다시 확인함.

## 패키지

Swift Package `swift-package-manager-google-mobile-ads` 13.x. Xcode Cloud는 패키지 버전을 스스로 정하지 않으므로 `TokenIsland.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`를 같이 커밋함.
