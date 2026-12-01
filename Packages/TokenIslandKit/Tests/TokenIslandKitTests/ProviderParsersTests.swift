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

    func testPerplexity() throws {
        let json = #"{"balance_cents":880,"renewal_date_ts":1764900000,"total_usage_cents":120,"credit_grants":[{"type":"recurring","amount_cents":1000}]}"#
        let snapshot = try PerplexityUsageParser.parseUsage(Data(json.utf8), now: now)
        XCTAssertEqual(snapshot.session?.usedPercent, 12)
        XCTAssertEqual(snapshot.plan, "Pro")
    }

    func testGrok() throws {
        let json = #"{"windowSizeSeconds":7200,"remainingQueries":15,"totalQueries":20}"#
        let snapshot = try GrokUsageParser.parseUsage(Data(json.utf8), now: now)
        XCTAssertEqual(snapshot.session?.usedPercent, 25)
        XCTAssertEqual(snapshot.length(.session), 7200)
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
