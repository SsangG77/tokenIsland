# iCloud 동기화

같은 Apple 계정의 기기끼리 계정 목록과 설정을 맞춤. iCloud 키-값 저장소(`NSUbiquitousKeyValueStore`)를 씀.

## 올리는 값

| 키 | 내용 |
| --- | --- |
| `accounts.v1` | 계정 ID, 서비스, 이름. 지운 계정 ID |
| `island.config.v1` | 다이나믹 아일랜드 양쪽 구성 |
| `alerts.settings.v1` | 알림 기준, 종류별 켬/끔(임계값, 초기화, 예측), 알림을 끈 서비스 |
| `island.autoStart.v1` | 한도 70%에서 Live Activity 자동 시작 |

## 올리지 않는 값

- 로그인 쿠키, 토큰, API 키 (기기 Keychain에만 둠)
- 사용량 값과 사용 기록
- Pro 구매 상태 (StoreKit이 기기마다 확인), 개발자 모드
- 위젯 편집 값, Live Activity 켬/끔

## 동작

- 다른 기기에서 연결한 계정은 설정 화면에 "다른 기기에서 연결함, 로그인 필요"로 나옴. 로그인하면 같은 ID와 이름으로 연결됨
- 계정 이름을 바꾸면 다른 기기에도 반영됨
- 연결을 해제하면 로그인하지 않은 다른 기기의 목록에서도 빠짐. 다른 기기에 로그인돼 있으면 그 기기의 로그인과 기록은 그대로 둠
- 무료 계정 수 제한(2개)은 기기에 로그인한 계정만 셈
- 설정은 마지막에 바꾼 값이 남음. 새 기기(계정 없음)의 기본값은 올리지 않음
- iCloud를 끈 기기에서는 기기에만 저장됨

## 코드

- 합치는 규칙: `Packages/TokenIslandKit/Sources/TokenIslandKit/AccountSync.swift` (테스트 `AccountSyncTests`)
- 저장소: `App/Services/CloudSettings.swift`
- 반영: `AppModel.applyCloud`, `AppModel.pushAccounts`
- 권한: `App/TokenIsland.entitlements`의 `com.apple.developer.ubiquity-kvstore-identifier`. App ID에 iCloud 기능이 켜져 있어야 함
