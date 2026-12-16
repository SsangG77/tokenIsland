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

## Grok 무료 계정 (2026-12-09)

무료 계정은 `billing?format=credits`에 사용률 값이 없음. Grok CLI 코드에도 무료 한도를 주는 주소가 없음 (다 쓰면 429 `subscription:free-usage-exhausted`만 옴). 그래서 grok.com 웹이 쓰는 요청 수 한도를 읽음.

- 요청: `POST grok.com/rest/rate-limits`, 본문 `{"requestKind":"DEFAULT","modelName":"grok-3"}`
- 응답: `windowSizeSeconds`, `remainingQueries`, `totalQueries`, 다 썼을 때 `waitTimeSeconds`. 토큰 방식 모델은 `remainingTokens`, `totalTokens`
  - 사용률은 `1 - remaining / total`. 토큰 값이 있으면 그 값을 먼저 씀 (`GrokUsageParser.parseRateLimits`)
  - 창 길이는 `windowSizeSeconds`, 리셋 시각은 `waitTimeSeconds`가 있을 때만
- 세션 받기: OAuth 로그인이 끝나면 같은 로그인 화면에서 `accounts.x.ai/sign-in?redirect=grok-com`을 열어 grok.com `sso` 쿠키를 기다림 (최대 8초). 받으면 `ProviderCredential.cookie`에 저장함. 못 받아도 토큰 연결은 그대로 됨
- 조회 순서 (2026-12-14 변경 전. 무료 계정은 아래 "Grok 무료 계정 실제 응답" 참고): 크레딧 응답 → 예전 결제 응답(`/v1/billing`) → grok.com 웹 크레딧(토큰) → 요청 수 한도(토큰) → 요청 수 한도(저장한 쿠키, 웹 화면) → 진행 중인 주기를 0%로 표시
- 토큰 직접 전송 (2026-12-09 추가): grok.com은 `Authorization: Bearer <OAuth 접근 토큰>`을 받음. 쿠키와 WKE가 필요 없고 다시 로그인하지 않아도 됨
  - `GET grok.com/rest/grok/credits` (크레딧 응답과 같은 모양), `POST grok.com/rest/rate-limits` (`grok-3`, `grok-4` 순서)
  - 확인: 틀린 토큰을 보내면 응답이 `No credentials presented [WKE...]`에서 `Invalid bearer token`으로 바뀜 (세 주소 모두, URLSession과 같은 방식의 요청). CodexBar도 같은 토큰을 `grok.com/grok_api_v2.GrokBuildBilling/GetGrokCreditsConfig`에 보냄
  - `POST grok.com/grok_api_v2.GrokBuildBilling/GetGrokCreditsConfig` (gRPC-web, 본문 `00 00 00 00 02 08 00`). 웹 크레딧 다음, 요청 수 한도 앞 순서. 사용률은 protobuf 필드 1.1 (`GrokUsageParser.parseCreditsProto`)
  - Limits 앱도 Grok CLI OAuth 토큰만 씀 (같은 범위, Safari 로그인, 쿠키 없음. getlimits.app 설명). 그래서 토큰만으로 주간 사용률이 나오는 주소가 있음
  - 미확인: 실제 토큰으로 받은 응답, Limits가 부르는 정확한 주소
- 요청 수 한도는 `GrokWebLimits`가 보이지 않는 웹 화면에 쿠키를 넣고 grok.com을 열어 읽음 (최대 12초). 실패하면 다음 순서로 넘어감
  - 화면이 스스로 부르는 `rate-limits` 응답을 가로채고, 없으면 화면 안에서 직접 부름. URLSession은 401(WKE)이라 쓰지 않음
  - 세션이 없으면 grok.com이 `accounts.x.ai/sign-in`으로 넘김. 이때는 바로 그만둠
- 이 기능 전에 연결한 무료 계정은 쿠키가 없어 0%로 보임. 다시 로그인하면 요청 수 한도를 시도함
- 확인: 로그인 안 한 상태의 401 응답, 세션 없을 때 로그인 화면으로 넘어가는 동작 (시뮬레이터), OAuth 승인 주소가 `accounts.x.ai/sign-in`으로 가는 것
- 미확인: 로그인한 계정의 실제 응답 모양, OAuth 로그인 뒤 grok.com 세션이 자동으로 생기는지, 화면 안 요청이 WKE 검사를 통과하는지, 앱이 뒤에 있을 때 웹 화면 조회가 되는지

## Grok 무료 계정 실제 응답 (2026-12-14)

맥 내장 브라우저에 로그인된 무료 계정(grok.com 설정의 계획 "무료")으로 직접 확인함. 웹 세션 기준이고 CLI OAuth 토큰 기준은 아님.

- grok.com 설정 메뉴에 사용량 항목이 없음 (계정, 화면 스타일, 행동 유형, 알림, 맞춤 설정, Connect Apps, 스킬, 자동화, 데이터 제어)
- `GET grok.com/rest/grok/credits` 200: `currentPeriod` 주간(시작 2026-12-09, 끝 2026-12-16), `creditUsagePercent: 0`, `productUsage: []`, `isUnifiedBillingUser: true`
- `POST grok.com/grok_api_v2.GrokBuildBilling/GetGrokCreditsConfig` 200: 주기 시작과 끝만 있고 사용률 필드(1.1)는 빠져 있음. 필드 번호 1.8.2.1, 1.8.3.1이 실제 응답과 맞음 (시작은 1.4.1, 끝은 1.5.1에도 있음)
- `POST grok.com/rest/rate-limits` 200: `grok-3`은 `{"windowSizeSeconds":86400,"remainingQueries":30,"totalQueries":30}`, `grok-4`는 7회. `lowEffortRateLimits`, `highEffortRateLimits`는 null
- `GET grok.com/rest/plan/profile` 200: `dominantPlan: "free"`
- 공식 CLI(xai-org/grok-build)는 무료와 X Basic 계정에서 `/usage` 명령을 막고 업그레이드 안내를 띄움 (`app_view.rs`의 `TIER_RESTRICTED_COMMANDS`). 무료 한도를 다 쓰면 429 `subscription:free-usage-exhausted`
- 그래서 조회 순서를 바꿈: `/v1/settings`가 무료이고 크레딧이 0%면 요청 수 한도를 먼저 보여 줌. 못 읽으면 주간 0%를 그대로 보여 줌
- 미확인: 무료 계정이 쓰면 `creditUsagePercent`가 오르는지 (확인한 계정은 이번 주 사용 0), CLI OAuth 토큰으로 `cli-chat-proxy.grok.com/v1/billing?format=credits`와 `grok.com/rest/rate-limits`를 불렀을 때의 응답, Limits 앱이 무료 계정에 보여 주는 값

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
| Grok | 크레딧 사용률 (이름은 주기 길이로 정함. 보통 주간). 무료 계정은 요청 수 한도 | 없음 | 없음 |
| Cursor | 월 플랜 사용량 (결제 주기) | 없음 | Auto, API |

- Gemini 앱은 2026-05부터 5시간, 주간 한도를 씀 (CodexBar docs/gemini.md, gemini.google.com/usage)
- Grok 구독은 주간 크레딧 방식임 (CodexBar docs/grok.md)
- Codex `additional_rate_limits[]`의 항목 이름 필드(`limit_name`, `metered_feature`)는 미확인

## Claude 듀엣 (2026-12-11 조사)

- Claude Duet: Anthropic의 별도 앱. Pro, Max, Ultra, Team 요금제, 153개국(한국 포함)
- 별도 한도 없음. 요금제의 5시간 세션 한도와 주간 한도를 그대로 씀
- 아침 브리핑, 체크인 같은 백그라운드 작업은 주간 한도에만 차감, 5시간 한도에는 차감 안 됨
- 따라서 앱의 Claude 항목(5시간, 주간)에 듀엣 사용분이 이미 포함됨. Provider 추가 없음
- 듀엣만 따로 보여 주는 수치는 공식 문서에 없음. 응답에 `seven_day_duet` 같은 키가 생기면 파서가 추가 한도로 자동 표시함
- 출처: https://support.claude.com/en/articles/17631495-get-started-with-claude-duet
- 미확인: 듀엣 사용 계정의 실제 usage 응답 (맥 내장 브라우저는 무료 계정이고 claude.ai에서는 스크립트 실행이 막혀 있음)
