# 광고 (AdMob)

무료 사용자에게만 네이티브 광고 카드를 두 곳에 보여 줌. Pro(구매, 개발자 모드)는 광고, 동의 창, SDK 시작이 모두 없음.

| 자리 | 위치 | 붙이는 곳 |
|---|---|---|
| 사용량 | 카드 목록 1번째 자리(맨 위)와 4번째 자리(2번째 AI 카드 뒤), 2장 | `App/Views/HomeView.swift` |
| 아일랜드 | 노란 미리보기 판 바로 아래 | `App/Views/IslandSettingsView.swift` |

코드는 `App/Services/AdsController.swift`(준비, 광고 받기), `App/Views/NativeAdCard.swift`(카드). 카드는 앱 카드와 같은 테두리와 그림자, "광고" 표시, 아이콘, 광고주, 제목, 설명, 행동 버튼으로 구성. 무료 사용자는 앱을 켠 순간부터 광고 칸 높이만큼 빈 카드를 잡아 두고, 광고가 오면 그 자리에 채움. 못 받아도 빈 카드를 유지해 화면이 밀리지 않음 (앱이 다시 앞으로 올 때 다시 요청). Pro는 칸 없음. 배너(탭바 위 320x50)는 2026-12-10에 뺌.

## 동작 순서

무료 사용자가 앱을 앞에 띄우면 한 번만 실행함.

1. Google 동의 창 (UMP). 유럽 등 동의가 필요한 지역에서만 뜸.
2. 추적 허용 창 (ATT). 처음 한 번만 뜸. 거절해도 광고는 맞춤 없이 나옴.
3. Google Mobile Ads SDK 시작 후 자리마다 네이티브 광고 한 개씩 요청.

동의 정보를 못 받으면 광고를 요청하지 않고 다음 실행 때 다시 시도함.

## AdMob ID

AdMob 계정에 iOS 앱 "Token Island"와 광고 단위를 만듦 (2026-12-10). 앱이 스토어에 없어 수동 등록 상태임.

| 값 | 위치 | 값 |
|---|---|---|
| AdMob 앱 ID | `project.yml`과 `App/Info.plist`의 `GADApplicationIdentifier` | `ca-app-pub-3545555975398754~1094787212` |
| 사용량 네이티브 "Usage Native" (배포 빌드) | `AdsConfig.usageNativeUnitID` | `ca-app-pub-3545555975398754/9495700615` |
| 아일랜드 네이티브 "Island Native" (배포 빌드) | `AdsConfig.islandNativeUnitID` | `ca-app-pub-3545555975398754/1617210590` |
| 개발 빌드 (`#if DEBUG`) | 위 두 값 | `ca-app-pub-3940256099942544/3986624511` (Google 공개 네이티브 테스트 단위) |

- 배너 단위 "Free Banner"(`ca-app-pub-3545555975398754/6712403414`)는 AdMob에 남아 있지만 앱에서 쓰지 않음.
- 개발 빌드는 테스트 광고만 나옴. TestFlight와 App Store 빌드는 실제 광고가 나오므로 직접 누르지 않음 (계정 정지 위험).

## TestFlight에서 확인하기

- TestFlight와 개발 빌드는 Google 테스트 단위를 씀 (`AdsConfig.usesTestUnits`). 스토어에 없는 앱은 실제 단위로 광고가 거의 오지 않아 자리 확인이 안 되기 때문. App Store 빌드만 실제 단위.
- 광고 칸 높이는 불러오는 중과 광고 도착 때 같음 (제목 2줄, 설명 2줄, 버튼이 다 있는 광고 높이). 받는 동안은 빈 카드로 자리를 잡고, Pro이거나 광고를 못 받으면 칸 없음. App Store, TestFlight, 개발 빌드 모두 화면 같음 (TestFlight, 개발 빌드는 Google 테스트 광고 단위만 다름). 상진 2026-12-17.
- 개발자 모드가 켜져 있으면 Pro라 광고가 나오지 않음.

## 출시 전에 남은 것

- AdMob에서 이 앱은 아직 "검토 필요", 광고 게재 제한 상태임. App Store 출시 뒤 AdMob에서 스토어를 연결해야 제한이 풀림.
- AdMob > 개인정보 보호 및 메시지에서 유럽 규정(GDPR) 메시지를 만들어야 1번 동의 창이 뜸.
- 앱이 스토어에 올라간 뒤 AdMob에서 앱을 스토어와 연결하고 `app-ads.txt`를 올림. 연결과 검토가 끝나기 전에는 광고 게재가 제한됨.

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
