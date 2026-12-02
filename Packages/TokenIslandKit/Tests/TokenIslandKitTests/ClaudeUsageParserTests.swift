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

    func testEmptyOrganizationsThrows() {
        XCTAssertThrowsError(try ClaudeUsageParser.pickOrganization(Data("[]".utf8)))
    }
}
