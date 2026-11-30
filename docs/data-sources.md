# 구독 한도 조회 경로 (1단계 조사)

조사일: 2026-11-30. 문서 조사 결과이며 실제 계정으로 호출해 검증하지 않음.
세 서비스 모두 공개 문서가 없는 비공식 경로임. 서비스가 바꾸면 깨질 수 있음.

## 요약

| 서비스 | iPhone 단독 조회 | 방식 | 세션(5h) | 주간(7d) | 위험 |
| --- | --- | --- | --- | --- | --- |
| Claude | 가능성 높음 | 앱 안 웹 로그인 → `sessionKey` 쿠키 → JSON | `five_hour` | `seven_day` | Cloudflare 차단 |
| ChatGPT | 미확정 | 앱 안 웹 로그인 → 세션 토큰 → `wham/usage` | `rate_limit.primary_window` | `rate_limit.secondary_window` | 웹 세션 토큰으로 호출되는지 검증 필요 |
| Gemini | 가능성 있음 | 앱 안 웹 로그인 → 쿠키 → 내부 GraphQL | `GXU_FIVE_HOURLY` | `GXU_WEEKLY` | 쿼리 서명 변경, 쿠키 이름 미확인 |

## Claude

웹 세션 경로 (iPhone 단독 후보)

- 쿠키: `sessionKey` (값은 `sk-ant-` 로 시작), 도메인 `claude.ai`
- `GET https://claude.ai/api/organizations` → 조직 UUID
- `GET https://claude.ai/api/organizations/{orgId}/usage` → 세션, 주간, 모델별 주간
- `GET https://claude.ai/api/account` → 이메일, 플랜

OAuth 경로 (Claude Code 로그인 정보 필요, 데스크톱 전용)

- `GET https://api.anthropic.com/api/oauth/usage`
- 헤더: `Authorization: Bearer <token>`, `anthropic-beta: oauth-2025-04-20`
- `user:profile` 범위 필요
- 응답: `five_hour`, `seven_day`, `seven_day_sonnet`, `seven_day_opus`, `extra_usage`

미확인: 창 안의 사용률, 초기화 시각 필드 이름.

## ChatGPT

- `GET https://chatgpt.com/backend-api/wham/usage`, `Authorization: Bearer <token>`
- 응답: `rate_limit.primary_window` (세션), `rate_limit.secondary_window` (주간), `additional_rate_limits[]` (모델별)
- 출처 문서는 Codex CLI의 `~/.codex/auth.json` 토큰을 씀
- 대안: `https://chatgpt.com/codex/cloud/settings/analytics#usage` 화면을 숨은 웹뷰로 읽기. 화면 글자를 긁는 방식이라 깨지기 쉬움

미확인: chatgpt.com 웹 로그인 세션 토큰으로 `wham/usage` 호출 가능 여부. 이 경로가 Codex 한도인지 ChatGPT 대화 한도인지.

## Gemini

- 사용량 화면: `https://gemini.google.com/usage`
- 쿠키 인증 요청: `https://gemini.google.com/_/BardChatUi/graphql/schemas/GEMINI_WEB_GRAPHQL/executeQuery` (저장된 쿼리 서명 사용)
- 응답 경로: `data.viewer.rpcs.getUsageInfo.pools` 안의 `GXU_FIVE_HOURLY`, `GXU_WEEKLY`
- 사용률 `percentageUsed`, 초기화 `gxu.windowRefreshesAt`
- Gemini CLI 경로(`cloudcode-pa.googleapis.com/v1internal:retrieveUserQuota`)는 출처 문서 기준 2026-06-18부터 개인, AI Pro, Ultra 계정에서 막힘

미확인: 필요한 쿠키 이름, 쿼리 서명 값, HTTP 메서드.

## 다음 검증 (실기기, 실제 구독 계정 필요)

1. Claude: WKWebView 로그인 후 `usage` JSON 응답 원문 저장, 필드 확정
2. ChatGPT: 웹 세션 토큰으로 `wham/usage` 호출 시도
3. Gemini: 사용량 화면의 네트워크 요청 캡처, 쿼리 서명 확보
4. 세 서비스 이용약관에서 자동 조회 관련 조항 확인
5. 서버에서 대신 조회할 때 Cloudflare, 봇 차단 여부 확인

## 출처

- [CodexBar docs/claude.md](https://github.com/steipete/CodexBar/blob/main/docs/claude.md)
- [CodexBar docs/codex.md](https://github.com/steipete/CodexBar/blob/main/docs/codex.md)
- [CodexBar docs/gemini.md](https://github.com/steipete/CodexBar/blob/main/docs/gemini.md)
- [CodexBar docs/providers.md](https://github.com/steipete/CodexBar/blob/main/docs/providers.md)
