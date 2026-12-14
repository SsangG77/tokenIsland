import XCTest
@testable import TokenIslandKit

final class ProviderParsersTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_764_500_000)

    func testChatGPT() throws {
        let json = #"{"plan_type":"plus","rate_limit":{"primary_window":{"used_percent":12,"limit_window_seconds":18000,"reset_at":1764503600},"secondary_window":{"used_percent":40,"limit_window_seconds":604800,"reset_at":1764900000}}}"#
        let snapshot = try ChatGPTUsageParser.parseUsage(Data(json.utf8), now: now)
        XCTAssertEqual(snapshot.session?.usedPercent, 12)
        XCTAssertEqual(snapshot.weekly?.usedPercent, 40)
        XCTAssertEqual(snapshot.plan, "Plus")
        XCTAssertEqual(snapshot.length(.session), 18_000)
        XCTAssertEqual(ChatGPTUsageParser.accessToken(Data(#"{"accessToken":"abc.def"}"#.utf8)), "abc.def")
    }

    func testGemini() throws {
        let json = ")]}'\n" + #"[{"data":{"viewer":{"rpcs":{"getUsageInfo":{"subscriptionTier":"TIER1","pools":[{"poolType":"GXU_FIVE_HOURLY","percentageUsed":0.25,"gxu":{"windowRefreshesAt":"2026-12-01T05:00:00Z"}},{"poolType":"GXU_WEEKLY","percentageUsed":0.5}]}}}}}]"#
        let snapshot = try GeminiUsageParser.parseUsage(Data(json.utf8), now: now)
        XCTAssertEqual(snapshot.session?.usedPercent, 25)
        XCTAssertEqual(snapshot.weekly?.usedPercent, 50)
        XCTAssertNotNil(snapshot.session?.resetsAt)
        XCTAssertEqual(snapshot.plan, "Pro")
        XCTAssertThrowsError(try GeminiUsageParser.parseUsage(Data("<html>".utf8))) { error in
            XCTAssertEqual(error as? UsageError, .notSignedIn)
        }
    }

    func testGeminiNewShapeFree() throws {
        let json = #"[{"data":{"viewer":{"if_can_see_usage_limits":{"rpcs":{"getUsageInfo":{"subscriptionTier":"TIER0","pools":[{"poolType":"GXU_WEEKLY","percentageUsed":0.0,"gxu":{"windowRefreshesAt":"2026-12-10T07:05:32Z"}},{"poolType":"GXU_FIVE_HOURLY","percentageUsed":0.0}]}}}}}}]"#
        let snapshot = try GeminiUsageParser.parseUsage(Data(json.utf8), now: now)
        XCTAssertEqual(snapshot.session?.usedPercent, 0)
        XCTAssertEqual(snapshot.weekly?.usedPercent, 0)
        XCTAssertNil(snapshot.plan)
    }

    func testPerplexity() throws {
        let json = #"{"balance_cents":880,"renewal_date_ts":1764900000,"total_usage_cents":120,"credit_grants":[{"type":"recurring","amount_cents":1000}]}"#
        let snapshot = try PerplexityUsageParser.parseUsage(Data(json.utf8), now: now)
        XCTAssertEqual(snapshot.session?.usedPercent, 12)
        XCTAssertEqual(snapshot.plan, "Pro")
    }

    func testGrokCredits() throws {
        let json = #"{"config":{"creditUsagePercent":12.5,"currentPeriod":{"type":"USAGE_PERIOD_TYPE_WEEKLY","start":"2026-08-06T00:00:00Z","end":"2026-08-13T00:00:00Z"},"billingPeriodEnd":"2026-08-13T00:00:00Z","onDemandCap":{"val":1000},"onDemandUsed":{"val":250}},"subscriptionTier":"SuperGrok"}"#
        let at = ISO8601DateFormatter().date(from: "2026-08-10T00:00:00Z")!
        let snapshot = try GrokUsageParser.parseCredits(Data(json.utf8), now: at)
        XCTAssertEqual(snapshot.session?.usedFraction ?? -1, 0.125, accuracy: 0.0001)
        XCTAssertEqual(snapshot.length(.session), 7 * 86_400)
        XCTAssertEqual(snapshot.session?.resetsAt, ISO8601DateFormatter().date(from: "2026-08-13T00:00:00Z"))
        XCTAssertEqual(snapshot.plan, "SuperGrok")
        XCTAssertEqual(snapshot.title(.session), "주간 한도")
    }

    func testGrokRateLimits() throws {
        let at = ISO8601DateFormatter().date(from: "2026-08-10T00:00:00Z")!
        // 무료 계정: 요청 수 한도. 10개 중 8개 남음.
        let queries = #"{"windowSizeSeconds":7200,"remainingQueries":8,"totalQueries":10}"#
        let snapshot = try GrokUsageParser.parseRateLimits(Data(queries.utf8), now: at)
        XCTAssertEqual(snapshot.session?.usedFraction ?? -1, 0.2, accuracy: 0.0001)
        XCTAssertEqual(snapshot.length(.session), 7200)
        XCTAssertEqual(snapshot.title(.session), "2시간 한도")
        XCTAssertNil(snapshot.session?.resetsAt)
        XCTAssertEqual(snapshot.plan, "Free")
        // 다 쓰면 기다릴 시간이 옴.
        let spent = #"{"windowSizeSeconds":7200,"remainingQueries":0,"totalQueries":10,"waitTimeSeconds":1200}"#
        let empty = try GrokUsageParser.parseRateLimits(Data(spent.utf8), plan: "Free", now: at)
        XCTAssertEqual(empty.session?.usedFraction, 1)
        XCTAssertEqual(empty.session?.resetsAt, at.addingTimeInterval(1200))
        // 토큰 수치가 있으면 그 값을 먼저 씀.
        let tokens = #"{"windowSizeSeconds":72000,"remainingQueries":20,"totalQueries":20,"remainingTokens":60,"totalTokens":80}"#
        XCTAssertEqual(try GrokUsageParser.parseRateLimits(Data(tokens.utf8), now: at).session?.usedFraction ?? -1, 0.25, accuracy: 0.0001)
        // 한도 수치가 없으면 한도 미제공, 다른 모양이면 형식 오류.
        XCTAssertThrowsError(try GrokUsageParser.parseRateLimits(Data(#"{"windowSizeSeconds":7200}"#.utf8), now: at)) { XCTAssertEqual($0 as? UsageError, .noQuota) }
        XCTAssertThrowsError(try GrokUsageParser.parseRateLimits(Data(#"{"code":16,"message":"No credentials presented."}"#.utf8), now: at)) { XCTAssertEqual($0 as? UsageError, .unexpectedResponse) }
        XCTAssertTrue(GrokUsageParser.isRateLimits(Data(queries.utf8)))
        XCTAssertFalse(GrokUsageParser.isRateLimits(Data(#"{"code":16}"#.utf8)))
    }

    func testGrokCreditsProto() throws {
        let at = Date(timeIntervalSince1970: 1_796_800_000)
        func varint(_ value: UInt64) -> [UInt8] {
            var rest = value
            var out: [UInt8] = []
            repeat { out.append(UInt8(rest & 0x7f) | (rest > 0x7f ? 0x80 : 0)); rest >>= 7 } while rest > 0
            return out
        }
        func message(_ number: UInt8, _ body: [UInt8]) -> [UInt8] { [number << 3 | 2] + varint(UInt64(body.count)) + body }
        func time(_ number: UInt8, _ seconds: UInt64) -> [UInt8] { message(number, [0x08] + varint(seconds)) }
        let period = message(8, [0x08, 0x01] + time(2, 1_796_500_000) + time(3, 1_797_104_800))
        // 사용률 82.0 (float, 필드 1) + 모르는 글자 필드 + 주기.
        let percent: [UInt8] = [0x0d] + withUnsafeBytes(of: Float(82).bitPattern.littleEndian, Array.init)
        let config = message(1, percent + message(9, Array("x".utf8)) + period)
        let framed = [0, 0, 0, 0, UInt8(config.count)] + config + [0x80, 0, 0, 0, 0]
        for bytes in [framed, config] {
            let snapshot = try GrokUsageParser.parseCreditsProto(Data(bytes), plan: "Free", now: at)
            XCTAssertEqual(snapshot.session?.usedFraction ?? -1, 0.82, accuracy: 0.0001)
            XCTAssertEqual(snapshot.session?.resetsAt, Date(timeIntervalSince1970: 1_797_104_800))
            XCTAssertEqual(snapshot.length(.session), 604_800)
            XCTAssertEqual(snapshot.plan, "Free")
        }
        // 사용률이 없으면 한도 미제공, 빈 응답(인증 실패)과 깨진 응답은 형식 오류.
        XCTAssertThrowsError(try GrokUsageParser.parseCreditsProto(Data(message(1, period)), now: at)) { XCTAssertEqual($0 as? UsageError, .noQuota) }
        XCTAssertThrowsError(try GrokUsageParser.parseCreditsProto(Data(), now: at)) { XCTAssertEqual($0 as? UsageError, .unexpectedResponse) }
        XCTAssertThrowsError(try GrokUsageParser.parseCreditsProto(Data([0x0a, 0x7f, 0x01]), now: at)) { XCTAssertEqual($0 as? UsageError, .unexpectedResponse) }
    }

    /// 무료 계정이 grok.com에서 실제로 받은 응답 (2026-12-14).
    func testGrokFreeAccountRealResponses() throws {
        let at = Date(timeIntervalSince1970: 1_797_200_000)
        let credits = #"{"config":{"currentPeriod":{"type":"USAGE_PERIOD_TYPE_WEEKLY","start":"2026-12-09T05:24:17.752Z","end":"2026-12-16T05:24:17.752Z"},"creditUsagePercent":0,"onDemandCap":null,"onDemandUsed":null,"productUsage":[],"history":[],"isUnifiedBillingUser":true,"prepaidBalance":{"val":"0"},"topUpMethod":"TOP_UP_METHOD_SAVED_PAYMENT_METHOD","additionalUsageLimit":{"state":"STATE_NONE","limit":null,"spent":{"val":"0"},"resetsAt":"2027-01-01T00:00:00Z"},"additionalUsageLimitUnknown":false,"billingPeriodStart":"2026-12-09T05:24:17.752Z","billingPeriodEnd":"2026-12-16T05:24:17.752Z"}}"#
        let weekly = try GrokUsageParser.parseCredits(Data(credits.utf8), plan: "Free", now: at, zeroWhenMissing: false)
        XCTAssertEqual(weekly.session?.usedFraction, 0)
        XCTAssertEqual(weekly.length(.session), 604_800, accuracy: 1)
        XCTAssertEqual(weekly.plan, "Free")

        let limits = #"{"windowSizeSeconds":86400,"remainingQueries":30,"totalQueries":30,"lowEffortRateLimits":null,"highEffortRateLimits":null}"#
        let daily = try GrokUsageParser.parseRateLimits(Data(limits.utf8), now: at)
        XCTAssertEqual(daily.session?.usedFraction, 0)
        XCTAssertEqual(daily.length(.session), 86_400)
        XCTAssertNil(daily.session?.resetsAt)
        XCTAssertEqual(daily.plan, "Free")

        // gRPC-web 응답. 사용률이 0이면 필드 1.1이 빠져서 옴.
        let hex = "00000000520a50220c0881cce3d8061080b8cae6022a0c0881c188d9061080b8cae602421e0802120c0881cce3d8061080b8cae6021a0c0881c188d9061080b8cae602580162006801720c08011a0022060880d9dbd906800000000f677270632d7374617475733a300d0a"
        var bytes: [UInt8] = []
        var index = hex.startIndex
        while index < hex.endIndex {
            let next = hex.index(index, offsetBy: 2)
            bytes.append(UInt8(hex[index..<next], radix: 16)!)
            index = next
        }
        XCTAssertThrowsError(try GrokUsageParser.parseCreditsProto(Data(bytes), now: at)) { XCTAssertEqual($0 as? UsageError, .noQuota) }

        XCTAssertTrue(GrokUsageParser.isFreeTier(settings: Data(#"{"subscription_tier_display":"Free"}"#.utf8)))
        XCTAssertTrue(GrokUsageParser.isFreeTier(settings: Data(#"{"subscription_tier_display":""}"#.utf8)))
        XCTAssertFalse(GrokUsageParser.isFreeTier(settings: Data(#"{"subscription_tier_display":"SuperGrok"}"#.utf8)))
        XCTAssertFalse(GrokUsageParser.isFreeTier(settings: Data("{}".utf8)))
    }

    func testGrokCreditsFallbacks() throws {
        let at = ISO8601DateFormatter().date(from: "2026-08-10T00:00:00Z")!
        // 사용률이 없으면 추가 사용량 비율을 씀.
        let onDemand = #"{"config":{"onDemandCap":{"val":1000},"onDemandUsed":{"val":250}}}"#
        XCTAssertEqual(try GrokUsageParser.parseCredits(Data(onDemand.utf8), now: at).session?.usedFraction ?? -1, 0.25, accuracy: 0.0001)
        // 합계 사용률이 없고 제품별 사용률만 오면 합산함.
        let products = #"{"config":{"productUsage":[{"product":"GrokChat","usagePercent":10.0},{"product":"GrokBuild","usagePercent":5.5}]}}"#
        XCTAssertEqual(try GrokUsageParser.parseCredits(Data(products.utf8), now: at).session?.usedFraction ?? -1, 0.155, accuracy: 0.0001)
        // 어디든 percent 이름의 값이 있으면 읽음. remaining이면 100에서 뺌.
        let nested = #"{"config":{"weekly":{"usedPercent":82.0},"currentPeriod":{"start":"2026-08-06T00:00:00Z","end":"2026-08-13T00:00:00Z"}}}"#
        XCTAssertEqual(try GrokUsageParser.parseCredits(Data(nested.utf8), now: at).session?.usedFraction ?? -1, 0.82, accuracy: 0.0001)
        // 예전 결제 응답.
        let legacy = #"{"monthlyLimit":{"val":1000},"usage":{"totalUsed":{"val":820}},"billingCycle":{"start":"2026-08-06T00:00:00Z","end":"2026-08-13T00:00:00Z"}}"#
        XCTAssertEqual(try GrokUsageParser.parseLegacy(Data(legacy.utf8), now: at).session?.usedFraction ?? -1, 0.82, accuracy: 0.0001)
        // 진행 중인 주기에 값이 없으면 요금제와 상관없이 0%.
        let fresh = #"{"config":{"currentPeriod":{"start":"2026-08-06T00:00:00Z","end":"2026-08-13T00:00:00Z"}}}"#
        let zero = try GrokUsageParser.parseCredits(Data(fresh.utf8), plan: "SuperGrok Heavy", now: at)
        XCTAssertEqual(zero.session?.usedFraction, 0)
        XCTAssertEqual(zero.plan, "SuperGrok Heavy")
        XCTAssertEqual(try GrokUsageParser.parseCredits(Data(fresh.utf8), now: at).session?.usedFraction, 0)
        XCTAssertEqual(try GrokUsageParser.parseCredits(Data(fresh.utf8), plan: "Free", now: at).session?.usedFraction, 0)
        // 지난 주기만 있으면 한도 없음.
        let late = ISO8601DateFormatter().date(from: "2026-09-01T00:00:00Z")!
        XCTAssertThrowsError(try GrokUsageParser.parseCredits(Data(fresh.utf8), now: late))
        XCTAssertThrowsError(try GrokUsageParser.parseCredits(Data("[]".utf8), now: at))
        XCTAssertEqual(GrokUsageParser.planName(settings: Data(#"{"subscription_tier_display":"SuperGrok"}"#.utf8)), "SuperGrok")
    }

    func testCopilotBothShapes() throws {
        let web = #"{"plan":"pro","quotas":{"remaining":{"premiumInteractionsPercentage":41.0,"chatPercentage":100.0},"resetDate":"2026-12-31"}}"#
        let first = try CopilotUsageParser.parseUsage(Data(web.utf8), now: now)
        XCTAssertEqual(first.session?.usedPercent, 59)
        XCTAssertEqual(first.weekly?.usedPercent, 0)
        XCTAssertNotNil(first.session?.resetsAt)

        let api = #"{"copilot_plan":"individual","quota_reset_date":"2026-12-31","quota_snapshots":{"premium_interactions":{"percent_remaining":80,"unlimited":false},"chat":{"percent_remaining":100,"unlimited":true}}}"#
        let second = try CopilotUsageParser.parseUsage(Data(api.utf8), now: now)
        XCTAssertEqual(second.session?.usedPercent, 20)
        XCTAssertNil(second.weekly)
    }

    func testElevenLabs() throws {
        let json = #"{"tier":"creator","character_count":25000,"character_limit":100000,"next_character_count_reset_unix":1764900000}"#
        let snapshot = try ElevenLabsUsageParser.parseUsage(Data(json.utf8), now: now)
        XCTAssertEqual(snapshot.session?.usedPercent, 25)
        XCTAssertEqual(snapshot.plan, "Creator")
    }

    func testManus() throws {
        let json = #"{"totalCredits":900,"proMonthlyCredits":2000,"periodicCredits":500,"refreshCredits":150,"maxRefreshCredits":300,"nextRefreshTime":"2026-12-02T00:00:00Z"}"#
        let snapshot = try ManusUsageParser.parseUsage(Data(json.utf8), now: now)
        XCTAssertEqual(snapshot.session?.usedPercent, 75)
        XCTAssertEqual(snapshot.weekly?.usedPercent, 50)
    }

    func testCursor() throws {
        let json = #"{"billingCycleStart":"2026-11-15T00:00:00.000Z","billingCycleEnd":"2026-12-15T00:00:00.000Z","membershipType":"pro","individualUsage":{"plan":{"used":812,"limit":2000,"totalPercentUsed":40.6,"autoPercentUsed":10.1,"apiPercentUsed":30.5}}}"#
        let snapshot = try CursorUsageParser.parseUsage(Data(json.utf8), now: now)
        XCTAssertEqual(snapshot.session?.usedPercent, 41)
        XCTAssertEqual(snapshot.extras?.count, 2)
        XCTAssertEqual(snapshot.length(.session), 30 * 86_400)
    }

    func testT3Chat() throws {
        let text = #"{"json":{"0":[[{"result":0}]]}}"# + "\n" + #"{"json":[2,0,[[{"usageFourHourPercentage":30,"usageFourHourNextResetAt":1764503600000,"usageMonthPercentage":8,"subTier":"pro","subscription":{"currentPeriodEnd":1765000000}}]]]}"#
        let snapshot = try T3ChatUsageParser.parseUsage(Data(text.utf8), now: now)
        XCTAssertEqual(snapshot.session?.usedPercent, 30)
        XCTAssertEqual(snapshot.weekly?.usedPercent, 8)
        XCTAssertEqual(snapshot.plan, "Pro")
    }

    func testEveryProviderHasWindowInfo() {
        for provider in Provider.allCases {
            XCTAssertFalse(provider.kinds.isEmpty)
            for kind in LimitKind.allCases {
                XCTAssertFalse(provider.title(kind).isEmpty)
                XCTAssertGreaterThan(provider.length(kind), 0)
            }
        }
    }
}
