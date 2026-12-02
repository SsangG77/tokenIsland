# Pro 결제

StoreKit 2를 씀. 코드는 `App/Services/PurchaseStore.swift`, 화면은 `App/Views/ProView.swift`.

## 상품

App Store Connect에 아래 제품 ID로 등록해야 앱에 가격이 보임.

| 이름 | 제품 ID | 종류 | 가격 (미국) |
|---|---|---|---|
| 월간 | `com.ssangg77.tokenisland.pro.monthly` | 자동 갱신 구독, 1개월 | $2.99 |
| 연간 | `com.ssangg77.tokenisland.pro.yearly` | 자동 갱신 구독, 1년 | $26.99 |
| 평생 이용 | `com.ssangg77.tokenisland.pro.lifetime` | 비소모성 | $59.99 |

- 월간과 연간은 구독 그룹 `TokenIsland Pro` 하나에 넣음. 순서는 연간이 위.
- 무료 체험은 없음.

## 동작

- `AppModel.isPro` = 유효한 구매 또는 구독이 있음, 또는 개발자 모드.
- 앱을 켤 때와 `Transaction.updates`가 올 때 `Transaction.currentEntitlements`로 다시 확인함.
- 마지막 확인 값은 UserDefaults `pro.entitled.v1`에 둠. 켠 직후 화면이 무료로 깜빡이지 않게 하는 용도임.
- 상품이 등록되지 않았으면 페이월 버튼이 "가격을 불러오지 못함"으로 꺼져 있음.

## 출시 전에 필요한 것

- 개인정보 처리방침 주소 (App Store Connect 앱 정보, 페이월 링크). 아직 없음.
- 유료 앱 계약, 세금, 은행 정보 (App Store Connect > 비즈니스).
- 구독마다 심사용 스크린샷과 현지화 이름.
