# TokenIsland

Claude, ChatGPT, Gemini 구독 한도를 다이나믹 아일랜드, Live Activity, 잠금화면, 위젯에서 보여 주는 iOS 앱.

## 구조

| 경로 | 내용 |
| --- | --- |
| `App/` | SwiftUI 앱. 홈 화면, Live Activity 시작 |
| `Widgets/` | 위젯 확장. Live Activity, 다이나믹 아일랜드 |
| `Shared/` | 앱과 위젯 확장이 같이 쓰는 코드 |
| `Packages/TokenIslandKit/` | 모델, 한도 도달 예측, 조회기 프로토콜 |
| `docs/data-sources.md` | 서비스별 구독 한도 조회 경로 조사 |
| `project.yml` | XcodeGen 설정 |

## 빌드

1. 레포 루트에 `Secrets.xcconfig` 파일을 만들고 `DEVELOPMENT_TEAM = 내 Team ID` 입력 (레포에 안 올라감. Xcode 화면에서 Team을 고르면 프로젝트 파일에 적히니 여기서만 설정)
2. `open TokenIsland.xcodeproj`
3. 다이나믹 아일랜드가 있는 기기 또는 시뮬레이터에서 실행

`project.yml`을 고쳤을 때만 `xcodegen generate` 후 `TokenIsland.xcodeproj`도 같이 커밋. 소스 파일 추가는 자동 반영.

테스트: `cd Packages/TokenIslandKit && swift test`

## 현재 상태

- 사용량은 가짜 데이터(`MockUsageProvider`)
- Live Activity는 왼쪽 Claude 세션, 오른쪽 Claude 주간으로 고정
- 실제 조회, 설정 화면, 홈 위젯, 서버 푸시는 미구현
