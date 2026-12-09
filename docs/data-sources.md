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

## 10개 서비스 구현 경로 (2026-12-01, 0.3.0)

전부 실제 계정으로 미검증. 설정의 "사용량 응답 원문" 화면은 0.3.7에서 제거함.
조회 경로 근거는 오픈소스 CodexBar의 `docs/providers.md`와 서비스별 문서임. Grok, Copilot 경로는 근거가 약함.

| 서비스 | 연결 | 요청 | 한도 자리 1 | 한도 자리 2 |
| --- | --- | --- | --- | --- |
| Claude | 웹 로그인, `sessionKey` | `GET claude.ai/api/organizations/{id}/usage` | 5시간 | 주간 |
| ChatGPT | 웹 로그인, 쿠키 → `GET chatgpt.com/api/auth/session`의 `accessToken` | `GET chatgpt.com/backend-api/wham/usage` | `primary_window` | `secondary_window` |
| Gemini | 웹 로그인, google.com 쿠키 | `GET gemini.google.com/_/BardChatUi/graphql/schemas/GEMINI_WEB_GRAPHQL/executeQuery` (서명 `2/dWbCvkVB0X16r9NPnxifeOAAqdCqMf0xeWvau9yPy7g=`) | `GXU_FIVE_HOURLY` | `GXU_WEEKLY` |
| Perplexity | 웹 로그인, 세션 토큰 쿠키 | `GET www.perplexity.ai/rest/billing/credits?version=2.18&source=default` | 월 크레딧 (`credit_grants`의 recurring 대비 `total_usage_cents`) | 없음 |
| Grok | Grok CLI OAuth (xAI 로그인 페이지에서 승인), 접근 토큰과 갱신 토큰 | `GET cli-chat-proxy.grok.com/v1/billing?format=credits`, 헤더 `Authorization: Bearer`, `x-xai-token-auth: xai-grok-cli` | `config.creditUsagePercent` (주간 크레딧) | 없음 |
| Copilot | github.com 웹 로그인, `user_session` 쿠키 | `GET github.com/github-copilot/chat/entitlement` | 프리미엄 요청 | 채팅 |
| ElevenLabs | API 키 (공식 API) | `GET api.elevenlabs.io/v1/user/subscription`, 헤더 `xi-api-key` | `character_count` / `character_limit` | 없음 |
| Manus | 웹 로그인, `session_id` 쿠키를 Bearer로 | `POST api.manus.im/user.v1.UserService/GetAvailableCredits` | 월 크레딧 | 일일 충전 |
| Cursor | 웹 로그인, `WorkosCursorSessionToken` | `GET cursor.com/api/usage-summary` | `individualUsage.plan.totalPercentUsed` | 없음 (Auto, API는 추가 한도) |
| T3 Chat | 웹 로그인, 쿠키 전체 | `GET t3.chat/api/trpc/getCustomerData?batch=1&input=...` | `usageFourHourPercentage` | `usageMonthPercentage` |

알려진 위험

- Grok: 응답 형식은 CodexBar 문서와 테스트 기준임. 실제 계정 응답으로는 미확인. 아래 "Grok 로그인" 참고
- Copilot: `chat/entitlement` 응답 형식은 기억 기준임. CodexBar는 기기 인증 토큰과 `api.github.com/copilot_internal/user`를 씀. 그 방식은 VS Code의 GitHub 앱 ID가 필요해서 쓰지 않음
- ChatGPT, Perplexity: Cloudflare가 앱의 조회 요청을 막을 수 있음 (HTTP 403)
- Gemini: 앱 안 웹 화면에서 Google 로그인이 막힐 수 있음. Safari와 같은 브라우저 표시를 써서 줄임
- T3 Chat: 로그인 쿠키 이름을 몰라 자동 연결이 안 됨. 로그인 뒤 "완료"를 눌러 연결함
- 조회 불가로 제외: Microsoft Copilot, Meta AI, DeepSeek(구독 한도 없음), Poe(잔액만 있고 총량 없음), Notion AI(비즈니스 요금제만), Windsurf(protobuf)

## Grok 로그인 (2026-12-08)

웹 쿠키 방식은 막혀서 Grok CLI OAuth로 바꿈. CLI OAuth 로그인은 Grok만 예외로 허용함 (상진 결정, 2026-12-08).

- 예전 방식: `sso` 쿠키로 `POST grok.com/rest/rate-limits`. 이 경로는 브라우저가 가진 키 쌍 증명(WKE)을 요구함. 로그인 안 한 상태 응답은 `401 {"code":16,"message":"No credentials presented. [WKE=unauthenticated:no-credentials]"}`
- 흐름: 인증 코드 + PKCE(S256)
  - 승인 주소 `https://auth.x.ai/oauth2/authorize`, 토큰 주소 `https://auth.x.ai/oauth2/token`
  - 클라이언트 ID `b1a00492-073a-47ea-816f-4c329264a828` (Grok CLI 공개 값)
  - 범위 `openid profile email offline_access grok-cli:access api:access`
  - 돌아오는 주소 `http://127.0.0.1:56121/callback`. 앱은 서버를 열지 않음. 로그인 화면(`GrokOAuthLoginView`)이 이 주소로 가는 페이지 이동과 fetch, XMLHttpRequest를 가로채 `code`를 받음
- 토큰: 접근 토큰, 갱신 토큰, 만료 시각을 Keychain에 저장함 (`ProviderCredential`)
  - 만료 2분 전이거나 조회가 401이면 갱신함. xAI는 갱신 토큰을 한 번만 쓰게 하므로 새 값을 바로 저장함
  - 갱신이 400, 401이면 로그인 만료로 봄
- 조회: `config.creditUsagePercent`, 없으면 `onDemandUsed.val / onDemandCap.val`. 둘 다 없고 진행 중인 주기면 0으로 봄 (SuperGrok Heavy는 값이 빠져 올 수 있어 0이 틀릴 수 있음)
  - 리셋은 `config.currentPeriod.end`, 없으면 `config.billingPeriodEnd`
  - 요금제 이름은 `GET cli-chat-proxy.grok.com/v1/settings`의 `subscription_tier_display` (선택, 실패해도 사용량은 보여 줌)
- 예전 쿠키로 연결한 계정은 "로그인 만료"로 뜸. 다시 로그인하면 됨
- 미확인: 실제 계정 로그인과 조회, 승인 페이지가 코드를 넘기는 방식

## 출처

- [CodexBar docs/claude.md](https://github.com/steipete/CodexBar/blob/main/docs/claude.md)
- [CodexBar docs/codex.md](https://github.com/steipete/CodexBar/blob/main/docs/codex.md)
- [CodexBar docs/gemini.md](https://github.com/steipete/CodexBar/blob/main/docs/gemini.md)
- [CodexBar docs/providers.md](https://github.com/steipete/CodexBar/blob/main/docs/providers.md)
- [CodexBar docs/grok.md](https://github.com/steipete/CodexBar/blob/main/docs/grok.md)
- [xai-org/grok-build 로그인 설정](https://github.com/xai-org/grok-build/blob/main/crates/codegen/xai-grok-login/src/config.rs)
- [auth.x.ai OpenID 설정](https://auth.x.ai/.well-known/openid-configuration)

## 서비스별 한도 기준 (2026-12-01, 0.3.7)

응답에 있는 항목만 표시함. 없는 항목은 화면에 나오지 않음.

| 서비스 | 대표 한도 | 두 번째 한도 | 추가 한도 (응답에 있을 때) |
| --- | --- | --- | --- |
| Claude | 5시간 세션 (`five_hour`) | 주간 (`seven_day`, 없으면 `seven_day_oauth_apps`) | `seven_day_opus`, `seven_day_sonnet`, `seven_day_routines`, `seven_day_cowork`, 그 밖의 `seven_day_*`, `extra_usage` |

Claude 모델별 주간 한도(Fable, 2026-12): `limits[]` 배열의 `kind: "weekly_scoped"` 줄에서 읽음 (`scope.model.display_name`, `percent`, `resets_at`). 없으면 `seven_day_fable`, `seven_day_overage_included` 키. 이름은 Claude Code CLI 코드에서 확인했고 claude.ai 실제 응답으로는 아직 확인 안 함. Max 이상 요금제에만 있고, Pro는 없으면 빈 칸으로 보임. 앱에서는 `LimitKind.model`("주간 Fable", 태그 "Fable").
| Codex | `primary_window` (이름은 `limit_window_seconds`로 정함) | `secondary_window` | `additional_rate_limits[]`, `code_review_rate_limit` |
| Gemini | `GXU_FIVE_HOURLY` | `GXU_WEEKLY` | 그 밖의 `pools[]` 항목 |
| Grok | 크레딧 사용률 (이름은 주기 길이로 정함. 보통 주간) | 없음 | 없음 |
| Cursor | 월 플랜 사용량 (결제 주기) | 없음 | Auto, API |

- Gemini 앱은 2026-05부터 5시간, 주간 한도를 씀 (CodexBar docs/gemini.md, gemini.google.com/usage)
- Grok 구독은 주간 크레딧 방식임 (CodexBar docs/grok.md)
- Codex `additional_rate_limits[]`의 항목 이름 필드(`limit_name`, `metered_feature`)는 미확인
