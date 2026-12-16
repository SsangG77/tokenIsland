# TokenIsland

Claude, Gemini, Codex, Grok, Cursor 구독 한도를 다이나믹 아일랜드, Live Activity, 잠금화면, 위젯에서 보여 주는 iOS 앱.

## 구조

| 경로 | 내용 |
| --- | --- |
| `App/` | SwiftUI 앱. 사용량, 아일랜드 설정, 서비스 연결 |
| `Widgets/` | 위젯 확장. 홈/잠금화면 위젯, Live Activity, 다이나믹 아일랜드 |
| `Shared/` | 앱과 위젯 확장이 같이 쓰는 코드 |
| `Packages/TokenIslandKit/` | 모델, 한도 도달 예측, 응답 해석, 저장소 |
| `docs/data-sources.md` | 서비스별 구독 한도 조회 경로 조사 |
| `docs/ads.md` | 무료 사용자 광고(AdMob), 출시 전에 바꿀 값, 개인정보 라벨 |
| `project.yml` | XcodeGen 설정 |

## 빌드

1. 레포 루트에 `Secrets.xcconfig` 파일을 만들고 `DEVELOPMENT_TEAM = 내 Team ID` 입력 (레포에 안 올라감. Xcode 화면에서 Team을 고르면 프로젝트 파일에 적히니 여기서만 설정)
2. `open TokenIsland.xcodeproj`
3. 다이나믹 아일랜드가 있는 기기 또는 시뮬레이터에서 실행

`project.yml`을 고쳤을 때만 `xcodegen generate` 후 `TokenIsland.xcodeproj`도 같이 커밋. 소스 파일 추가는 자동 반영.

테스트: `cd Packages/TokenIslandKit && swift test`

## 현재 상태

- 화면: 시안 기준 4개 탭 (사용량, 분석, 아일랜드, 설정)과 서비스 상세, 알림, Pro 안내
- 화면에 보이는 서비스 5개: Claude, Gemini, Codex, Grok, Cursor (`Provider.shown`)
- 숨긴 서비스(코드만 유지): Perplexity, Copilot, ElevenLabs, Manus, T3 Chat
- 연결: 앱 안 로그인(WKWebView) 또는 쿠키 붙여넣기. ElevenLabs만 API 키 입력
- 서비스마다 한도 뜻이 다름 (5시간, 주간, 월 크레딧 등). `Provider.title`, `Provider.kinds` 참고
- 연결 전에는 예시 값과 예시 기록 표시
- 분석: 현재 세션 추이와 예측, 기간별 사용 기록(12h~90d), 활동 히트맵, 월 인사이트
- 다이나믹 아일랜드: 쪽마다 서비스와 한도 종류 선택, 표시 값(사용률, 남은 시간), 70% 자동 시작
- 위젯: 소형(서비스 1개), 소형 비교, 중형, 대형, 잠금화면(원형, 사각형)
- 알림: 대표 한도의 임계값 도달, 초기화, 한도 도달 예측(Pro, 30분 안에 소진될 때). 앱이 갱신할 때 확인하는 기기 알림이고, 앱이 열려 있어도 배너로 보임. 앱을 닫아 둔 동안에는 iOS 백그라운드 갱신(최소 5분 간격 요청, 실제 시각은 iOS가 정함)과 위젯 새로 고침 때 조회로 확인함
- 사용 기록: 앱이 켜져 있으면 1분마다 갱신하고 기록. 앱을 닫아 둔 동안은 위젯 새로 고침(약 15분, 값이 5분 넘게 오래됐을 때 조회)과 백그라운드 갱신 때 기록. 최근 2일은 1분 간격, 그보다 오래된 기록은 15분 간격(세션 최고치 유지)으로 솎음, 90일 보관
- 미구현: 서버 푸시, 백그라운드 갱신, 결제, 주간 리포트
- 미검증: 10개 서비스의 실제 응답 필드, Cloudflare 차단 여부, WKWebView 안 Google 로그인. 경로는 `docs/data-sources.md`

## 버전과 빌드 번호

- 버전은 `project.yml`의 `MARKETING_VERSION` (프로젝트 파일에도 같은 값)
- 빌드 번호는 Xcode Cloud가 실행 순서로 덮어씀. `CURRENT_PROJECT_VERSION`은 로컬 빌드에만 쓰임
