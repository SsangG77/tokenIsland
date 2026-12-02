# 서비스 로고

- 위치: `Shared/LogoPaths.swift` (경로 값, 앱과 위젯 확장이 같이 씀). `LogoShape`가 SwiftUI 경로로 그림
- `Shared/Logos.xcassets`의 SVG는 원본 보관용임. 화면에서는 쓰지 않음 (0.3.8에서 Gemini, Codex가 깨져 보였음)
- 출처: `@lobehub/icons-static-svg` 1.107.0 (MIT), 단색 SVG
- 가공: 크기를 24x24로 고정하고 템플릿 이미지로 설정함. 색은 코드에서 칠함
- 경로 가공: 모든 경로를 절대 좌표의 M, L, C, Q, Z로 바꿈. 호(A) 명령과 붙여 쓴 호 플래그(`0 01-4.45`)는 Xcode에서 모양이 깨질 수 있어 3차 곡선으로 바꿈. 새 로고를 넣을 때도 같은 가공이 필요함
- 화면에 쓰는 로고: Claude, Gemini, Codex, Grok, Cursor (나머지 서비스는 0.3.2부터 숨김)
- 로고 없음: T3 Chat (출처에 없음). 글자 "T3"으로 표시함
- 각 로고의 상표권은 해당 회사에 있음. 서비스를 가리키는 용도로만 씀
