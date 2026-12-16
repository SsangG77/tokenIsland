import XCTest
@testable import TokenIslandKit

final class ClaudeUsageParserTests: XCTestCase {
    func testParsesSessionAndWeekly() throws {
        let json = """
        {"five_hour": {"utilization": 72.0, "resets_at": "2026-11-30T09:30:00.123456+00:00"},
         "seven_day": {"utilization": 41, "resets_at": "2026-12-03T00:00:00Z"},
         "seven_day_opus": null}
        """
        let snapshot = try ClaudeUsageParser.parseUsage(Data(json.utf8))
        XCTAssertEqual(snapshot.provider, .claude)
        XCTAssertEqual(snapshot.session?.usedPercent, 72)
        XCTAssertEqual(snapshot.weekly?.usedPercent, 41)
        XCTAssertNotNil(snapshot.session?.resetsAt)
        XCTAssertEqual(snapshot.weekly?.resetsAt, Date(timeIntervalSince1970: 1_796_256_000))
    }

    func testMissingSessionStillParsesWeekly() throws {
        let json = #"{"five_hour": null, "seven_day": {"utilization": 9.5, "resets_at": null}}"#
        let snapshot = try ClaudeUsageParser.parseUsage(Data(json.utf8))
        XCTAssertNil(snapshot.session)
        XCTAssertEqual(snapshot.weekly?.usedPercent, 10)
        XCTAssertNil(snapshot.weekly?.resetsAt)
    }

    func testUnknownShapeThrows() {
        XCTAssertThrowsError(try ClaudeUsageParser.parseUsage(Data(#"{"error": "nope"}"#.utf8)))
        XCTAssertThrowsError(try ClaudeUsageParser.parseUsage(Data("<html>".utf8)))
    }

    func testPicksChatOrganization() throws {
        let json = """
        [{"uuid": "api-org", "capabilities": ["api"]},
         {"uuid": "chat-org", "capabilities": ["chat", "claude_max"]}]
        """
        let org = try ClaudeUsageParser.pickOrganization(Data(json.utf8))
        XCTAssertEqual(org.id, "chat-org")
        XCTAssertEqual(org.plan, "Max")
    }

    func testFallsBackToFirstOrganization() throws {
        let org = try ClaudeUsageParser.pickOrganization(Data(#"[{"uuid": "only"}]"#.utf8))
        XCTAssertEqual(org.id, "only")
        XCTAssertNil(org.plan)
    }

    func testFreePlanReadsSessionFromLimitsRows() throws {
        let json = #"""
        {"five_hour": null, "seven_day": null,
         "limits": [{"kind": "session", "group": "session", "percent": 35, "resets_at": "2026-12-09T09:00:00Z"}]}
        """#
        let snapshot = try ClaudeUsageParser.parseUsage(Data(json.utf8))
        XCTAssertEqual(snapshot.session?.usedPercent, 35)
        XCTAssertNil(snapshot.weekly)
    }

    func testShapeListsKeysOnly() {
        XCTAssertEqual(ClaudeUsageParser.shape(Data(#"{"b": "secret", "a": 1}"#.utf8)), "a, b")
        XCTAssertEqual(ClaudeUsageParser.shape(Data("<html>".utf8)), "웹 화면")
    }

    func testEmptyLimitsThrowsNoQuota() {
        let json = #"{"five_hour": null, "seven_day": null, "seven_day_opus": null}"#
        XCTAssertThrowsError(try ClaudeUsageParser.parseUsage(Data(json.utf8))) { error in
            XCTAssertEqual(error as? UsageError, .noQuota)
        }
        XCTAssertThrowsError(try ClaudeUsageParser.parseUsage(Data(#"{"error": "nope"}"#.utf8))) { error in
            XCTAssertEqual(error as? UsageError, .unexpectedResponse)
        }
    }

    func testOrdersOrganizationsSubscriptionFirst() throws {
        let json = """
        [{"uuid": "api-org", "capabilities": ["api"]},
         {"uuid": "team-org", "capabilities": ["chat", "raven"]},
         {"uuid": "personal", "capabilities": ["chat", "claude_pro"]}]
        """
        let orgs = try ClaudeUsageParser.organizations(Data(json.utf8))
        XCTAssertEqual(orgs.map(\.id), ["personal", "team-org", "api-org"])
        XCTAssertEqual(orgs.first?.plan, "Pro")
    }

    func testEmptyOrganizationsThrows() {
        XCTAssertThrowsError(try ClaudeUsageParser.pickOrganization(Data("[]".utf8)))
    }

    func testFableFromScopedLimits() throws {
        let json = #"""
        {"five_hour": {"utilization": 10, "resets_at": null},
         "seven_day": {"utilization": 40, "resets_at": null},
         "seven_day_overage_included": {"utilization": 30, "resets_at": null},
         "limits": [
           {"kind": "session", "group": "session", "percent": 10, "resets_at": null},
           {"kind": "weekly_scoped", "group": "weekly", "percent": 62, "resets_at": "2026-12-03T00:00:00Z",
            "scope": {"model": {"display_name": "Fable"}}}
         ]}
        """#
        let snapshot = try ClaudeUsageParser.parseUsage(Data(json.utf8))
        XCTAssertEqual(snapshot.model?.usedPercent, 62)
        XCTAssertEqual(snapshot.model?.resetsAt, Date(timeIntervalSince1970: 1_796_256_000))
        XCTAssertEqual(snapshot.modelName, "Fable")
        XCTAssertEqual(snapshot.title(.model), "주간 Fable")
        XCTAssertEqual(snapshot.tag(.model), "Fable")
        XCTAssertNil(snapshot.extras)
    }

    func testFableFromLegacyKey() throws {
        let json = #"{"five_hour": {"utilization": 10, "resets_at": null}, "seven_day_overage_included": {"utilization": 25, "resets_at": null}}"#
        let snapshot = try ClaudeUsageParser.parseUsage(Data(json.utf8))
        XCTAssertEqual(snapshot.model?.usedPercent, 25)
        XCTAssertEqual(snapshot.window(.model)?.usedPercent, 25)
    }

    func testNoFableOnPlanWithoutIt() throws {
        let json = #"{"five_hour": {"utilization": 10, "resets_at": null}}"#
        let snapshot = try ClaudeUsageParser.parseUsage(Data(json.utf8))
        XCTAssertNil(snapshot.model)
        XCTAssertEqual(snapshot.title(.model), "주간 Fable")
    }
}
