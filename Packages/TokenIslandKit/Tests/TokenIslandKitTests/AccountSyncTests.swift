import XCTest
@testable import TokenIslandKit

final class AccountSyncTests: XCTestCase {
    private let claude = Account(id: "claude", provider: .claude, name: "개인")
    private let work = Account(id: "uuid-work", provider: .claude, name: "회사")
    private let gemini = Account(id: "gemini", provider: .gemini, name: "계정 1")

    func testFirstUploadWhenCloudIsEmpty() {
        let result = AccountSync.merge(local: [claude], cloud: nil)
        XCTAssertTrue(result.needsPush)
        XCTAssertEqual(result.cloud.accounts, [CloudAccount(claude)])
        XCTAssertTrue(result.pending.isEmpty)
    }

    func testFreshDeviceDoesNotUploadEmptyList() {
        let result = AccountSync.merge(local: [], cloud: nil)
        XCTAssertFalse(result.needsPush)
    }

    func testOtherDeviceAccountsBecomePending() {
        let cloud = CloudAccounts(accounts: [CloudAccount(claude), CloudAccount(work), CloudAccount(gemini)])
        let result = AccountSync.merge(local: [gemini], cloud: cloud)
        XCTAssertEqual(result.local, [gemini])
        XCTAssertEqual(result.pending, [claude, work])
        XCTAssertFalse(result.needsPush)
    }

    func testCloudNameWinsOnMerge() {
        var renamed = claude
        renamed.name = "메인"
        let result = AccountSync.merge(local: [claude], cloud: CloudAccounts(accounts: [CloudAccount(renamed)]))
        XCTAssertEqual(result.local, [renamed])
        XCTAssertFalse(result.needsPush)
    }

    func testLocalOnlyAccountIsAddedToCloud() {
        let cloud = CloudAccounts(accounts: [CloudAccount(claude)])
        let result = AccountSync.merge(local: [gemini], cloud: cloud)
        XCTAssertTrue(result.needsPush)
        XCTAssertEqual(Set(result.cloud.accounts), [CloudAccount(claude), CloudAccount(gemini)])
        XCTAssertEqual(result.pending, [claude])
    }

    func testMergeConvergesAfterPush() {
        let cloud = CloudAccounts(accounts: [CloudAccount(claude)])
        let first = AccountSync.merge(local: [gemini], cloud: cloud)
        let second = AccountSync.merge(local: first.local, cloud: first.cloud)
        XCTAssertFalse(second.needsPush)
        XCTAssertEqual(second.cloud, first.cloud)
    }

    func testDisconnectHidesAccountOnDevicesWithoutLogin() {
        let cloud = CloudAccounts(accounts: [CloudAccount(claude), CloudAccount(work)])
        let written = AccountSync.write(local: [claude], cloud: cloud, removed: [work.id])
        XCTAssertEqual(written.accounts, [CloudAccount(claude)])
        XCTAssertEqual(written.removed, [work.id])
        XCTAssertTrue(AccountSync.pending(local: [], cloud: written).map(\.id) == [claude.id])
    }

    func testDeviceStillLoggedInKeepsRemovedAccount() {
        // 다른 기기에서 해제해도 이 기기의 로그인은 그대로 둠. 해제한 기기에는 다시 나타나지 않음.
        let cloud = CloudAccounts(accounts: [CloudAccount(claude)], removed: [work.id])
        let result = AccountSync.merge(local: [claude, work], cloud: cloud)
        XCTAssertEqual(result.local, [claude, work])
        XCTAssertTrue(result.cloud.removed.contains(work.id))
        XCTAssertTrue(AccountSync.pending(local: [claude], cloud: result.cloud).isEmpty)
    }

    func testReconnectClearsRemovedMark() {
        let cloud = CloudAccounts(accounts: [], removed: [claude.id])
        let written = AccountSync.write(local: [claude], cloud: cloud, restored: [claude.id])
        XCTAssertTrue(written.removed.isEmpty)
        XCTAssertEqual(AccountSync.pending(local: [], cloud: written), [claude])
    }

    func testLocalNameWinsOnWrite() {
        var renamed = claude
        renamed.name = "메인"
        let written = AccountSync.write(local: [renamed], cloud: CloudAccounts(accounts: [CloudAccount(claude)]))
        XCTAssertEqual(written.accounts, [CloudAccount(renamed)])
    }

    func testUnknownProviderIsKeptButNotShown() {
        let future = CloudAccount(id: "x", provider: "future-ai", name: "계정 1")
        let cloud = CloudAccounts(accounts: [future])
        let result = AccountSync.merge(local: [claude], cloud: cloud)
        XCTAssertTrue(result.pending.isEmpty)
        XCTAssertTrue(result.cloud.accounts.contains(future))
    }

    func testCodableRoundTrip() throws {
        let cloud = CloudAccounts(accounts: [CloudAccount(claude)], removed: ["a"])
        let data = try JSONEncoder().encode(cloud)
        XCTAssertEqual(try JSONDecoder().decode(CloudAccounts.self, from: data), cloud)
    }
}
