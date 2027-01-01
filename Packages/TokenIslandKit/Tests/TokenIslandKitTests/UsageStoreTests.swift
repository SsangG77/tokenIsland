import XCTest
@testable import TokenIslandKit

final class UsageStoreTests: XCTestCase {
    private var suiteName = ""
    private var directory = URL(fileURLWithPath: NSTemporaryDirectory())
    private var store: UsageStore!

    override func setUp() {
        suiteName = "TokenIslandKitTests-\(UUID().uuidString)"
        directory = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(suiteName)
        store = UsageStore(defaults: UserDefaults(suiteName: suiteName)!, historyDirectory: directory)
    }

    override func tearDown() {
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: directory)
    }

    private func snapshot(_ provider: Provider, session: Double, at date: Date) -> UsageSnapshot {
        UsageSnapshot(provider: provider, session: LimitWindow(usedFraction: session, resetsAt: nil), weekly: nil, fetchedAt: date)
    }

    func testSaveReplacesSnapshotPerProvider() {
        let t0 = Date(timeIntervalSince1970: 1_000_000)
        store.save(snapshot(.chatgpt, session: 0.1, at: t0))
        store.save(snapshot(.claude, session: 0.2, at: t0))
        store.save(snapshot(.claude, session: 0.5, at: t0.addingTimeInterval(60)))

        let all = store.snapshots()
        XCTAssertEqual(all.map(\.provider), [.claude, .chatgpt])
        XCTAssertEqual(all.first?.session?.usedPercent, 50)
    }

    func testRemoveSnapshot() {
        store.save(snapshot(.claude, session: 0.2, at: Date(timeIntervalSince1970: 1_000_000)))
        store.removeSnapshot(for: .claude)
        XCTAssertTrue(store.snapshots().isEmpty)
    }

    func testHistoryKeepsMinimumInterval() {
        let t0 = Date(timeIntervalSince1970: 1_000_000)
        store.save(snapshot(.claude, session: 0.1, at: t0))
        store.save(snapshot(.claude, session: 0.2, at: t0.addingTimeInterval(30)))
        store.save(snapshot(.claude, session: 0.3, at: t0.addingTimeInterval(90)))

        let history = store.history(for: .claude)
        XCTAssertEqual(history.count, 2)
        XCTAssertEqual(history.last?.session ?? 0, 0.3, accuracy: 0.0001)
        XCTAssertTrue(store.history(for: .chatgpt).isEmpty)
    }

    func testHistoryThinsOldSamplesKeepingPeak() {
        // 1분마다 30분 기록 뒤 3일 지남: 오래된 기록은 15분 간격으로 솎되 세션 최고치는 남김.
        let t0 = Date(timeIntervalSince1970: 1_000_000)
        for minute in 0..<30 {
            let session = minute == 7 ? 0.9 : 0.1
            store.save(snapshot(.claude, session: session, at: t0.addingTimeInterval(Double(minute) * 60)))
        }
        XCTAssertEqual(store.history(for: .claude).count, 30)
        store.save(snapshot(.claude, session: 0.2, at: t0.addingTimeInterval(3 * 86_400)))
        let history = store.history(for: .claude)
        XCTAssertEqual(history.count, 3)
        XCTAssertEqual(history[0].session ?? 0, 0.9, accuracy: 0.0001)
        XCTAssertEqual(history[0].date, t0)
        XCTAssertEqual(history[1].date, t0.addingTimeInterval(15 * 60))
    }

    func testHistoryDropsOldSamples() {
        let t0 = Date(timeIntervalSince1970: 1_000_000)
        store.save(snapshot(.claude, session: 0.1, at: t0))
        store.save(snapshot(.claude, session: 0.2, at: t0.addingTimeInterval(UsageStore.historyRetention + 3600)))
        XCTAssertEqual(store.history(for: .claude).count, 1)
    }

    func testIslandConfigDefaultsAndPersists() {
        XCTAssertEqual(store.islandConfig, .default)
        let config = IslandConfig(
            leading: IslandSlot(provider: .claude, kind: .weekly),
            trailing: IslandSlot(provider: .gemini, kind: .session)
        )
        store.islandConfig = config
        XCTAssertEqual(store.islandConfig, config)
    }

    // MARK: 여러 계정

    private func snapshot(_ provider: Provider, account: String, session: Double, at date: Date) -> UsageSnapshot {
        var value = snapshot(provider, session: session, at: date)
        value.accountID = account
        return value
    }

    func testSnapshotsAreKeptPerAccount() {
        let t0 = Date(timeIntervalSince1970: 1_000_000)
        store.saveAccounts([
            Account.primary(.claude),
            Account(id: "second", provider: .claude, name: "회사"),
        ])
        store.save(snapshot(.claude, account: "second", session: 0.7, at: t0))
        store.save(snapshot(.claude, session: 0.2, at: t0))
        store.save(snapshot(.claude, account: "second", session: 0.8, at: t0.addingTimeInterval(60)))

        let all = store.snapshots()
        // 계정 목록 순서를 따름. 첫 계정은 계정 ID가 없는 예전 값과 같은 자리.
        XCTAssertEqual(all.map(\.account), ["claude", "second"])
        XCTAssertEqual(all.map { $0.session?.usedPercent }, [20, 80])

        store.removeSnapshot(account: "second")
        XCTAssertEqual(store.snapshots().map(\.account), ["claude"])
    }

    func testHistoryIsKeptPerAccount() {
        let t0 = Date(timeIntervalSince1970: 1_000_000)
        store.save(snapshot(.claude, session: 0.1, at: t0))
        store.save(snapshot(.claude, account: "second", session: 0.9, at: t0))

        XCTAssertEqual(store.history(for: .claude).count, 1)
        XCTAssertEqual(store.history(account: "claude").first?.session ?? 0, 0.1, accuracy: 0.0001)
        XCTAssertEqual(store.history(account: "second").first?.session ?? 0, 0.9, accuracy: 0.0001)

        store.removeHistory(account: "second")
        XCTAssertTrue(store.history(account: "second").isEmpty)
        XCTAssertEqual(store.history(for: .claude).count, 1)
    }

    func testAccountsFallBackToSnapshotsBeforeMigration() {
        XCTAssertFalse(store.hasAccountList)
        store.save(snapshot(.claude, session: 0.1, at: Date(timeIntervalSince1970: 1_000_000)))
        XCTAssertEqual(store.accounts().map(\.id), ["claude"])

        store.saveAccounts([Account(id: "claude", provider: .claude, name: "개인")])
        XCTAssertTrue(store.hasAccountList)
        XCTAssertEqual(store.accounts().first?.name, "개인")
    }

    func testHistoryRecordsExtras() {
        var value = snapshot(.cursor, session: 0.3, at: Date(timeIntervalSince1970: 1_000_000))
        value.extras = [ExtraWindow(name: "Auto", window: LimitWindow(usedFraction: 0.4, resetsAt: nil))]
        store.save(value)
        XCTAssertEqual(store.history(for: .cursor).first?.extras?["Auto"] ?? 0, 0.4, accuracy: 0.0001)
        XCTAssertEqual(UsageAnalytics.extraNames(store.history(for: .cursor)), ["Auto"])
    }

    func testSnapshotsCarryAccountNumberOnlyWithSeveralAccounts() {
        let personal = Account(id: "claude", provider: .claude, name: "개인")
        let work = Account(id: "w", provider: .claude, name: "회사")
        let now = Date(timeIntervalSince1970: 1_000_000)
        var second = snapshot(.claude, session: 0.2, at: now)
        second.accountID = "w"
        store.save(snapshot(.claude, session: 0.1, at: now))
        store.save(second)
        store.saveAccounts([personal, work])
        XCTAssertEqual(store.snapshots().map(\.accountNumber), [1, 2])

        // 계정이 하나로 줄면 번호도 바로 사라짐.
        store.removeSnapshot(account: "w")
        store.saveAccounts([personal])
        XCTAssertEqual(store.snapshots().map(\.accountNumber), [nil])
    }

    func testIconSideNameUsesAccountNameAndFallsBackToProvider() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        store.save(snapshot(.claude, session: 0.1, at: now))
        store.saveAccounts([Account(id: "claude", provider: .claude, name: "진")])
        XCTAssertEqual(store.snapshots().map(\.iconSideName), ["진"])

        // 이름을 정하지 않은 계정과 빈 이름은 AI 이름.
        for name in ["계정 1", "Account 1", "  "] {
            store.saveAccounts([Account(id: "claude", provider: .claude, name: name)])
            XCTAssertEqual(store.snapshots().map(\.iconSideName), ["Claude"])
        }
        store.saveAccounts([])
        XCTAssertEqual(store.snapshots().map(\.iconSideName), ["Claude"])
    }

    func testAccountLabelsAndSlotResolve() {
        let personal = Account(id: "claude", provider: .claude, name: "개인")
        let work = Account(id: "w", provider: .claude, name: "회사")
        let gemini = Account.primary(.gemini)
        let accounts = [personal, work, gemini]

        XCTAssertEqual(accounts.label(work), "Claude (회사)")
        XCTAssertEqual(accounts.label(gemini), "Gemini")
        XCTAssertNil(accounts.shortName(gemini))
        XCTAssertEqual(accounts.number(personal), 1)
        XCTAssertEqual(accounts.number(work), 2)
        XCTAssertNil(accounts.number(gemini))
        XCTAssertEqual(accounts.nextName(.claude), "계정 3")
        XCTAssertEqual(work.initial, "회")
        for name in ["계정 2", "Account 2", "アカウント 2", "账号 2", "帳號 2", "Cuenta 2", "Konto 2", "Compte 2"] {
            XCTAssertEqual(Account(id: "a", provider: .claude, name: name).initial, "2")
        }
        XCTAssertEqual(Account(id: "a", provider: .claude, name: "Konto Privat").initial, "K")
        XCTAssertEqual(Account.primary(.gemini).initial, "1")

        // 계정 지정이 없으면 첫 계정, 지워진 계정이면 첫 계정으로 돌아감.
        XCTAssertEqual(accounts.resolve(IslandSlot(provider: .claude, kind: .session))?.id, "claude")
        XCTAssertEqual(accounts.resolve(IslandSlot(provider: .claude, kind: .session, accountID: "w"))?.id, "w")
        XCTAssertEqual(accounts.resolve(IslandSlot(provider: .claude, kind: .session, accountID: "gone"))?.id, "claude")
    }

    func testOldIslandConfigDecodesWithoutAccount() throws {
        let json = #"{"leading":{"provider":"claude","kind":"session"},"trailing":{"provider":"gemini","kind":"weekly"}}"#
        let config = try JSONDecoder().decode(IslandConfig.self, from: Data(json.utf8))
        XCTAssertNil(config.leading.accountID)
        XCTAssertEqual(config.trailing.provider, .gemini)
    }

    // MARK: 펼친 화면 3칸

    func testExpandedSlotsDefaultFromCollapsedSides() throws {
        let json = #"{"leading":{"provider":"claude","kind":"session"},"trailing":{"provider":"gemini","kind":"weekly"}}"#
        let config = try JSONDecoder().decode(IslandConfig.self, from: Data(json.utf8))
        XCTAssertNil(config.expanded)
        let slots = config.expandedSlots
        XCTAssertEqual(slots.count, 3)
        XCTAssertEqual(slots[0], config.leading)
        XCTAssertEqual(slots[1], config.trailing)
        XCTAssertEqual(slots[2].provider, .chatgpt)
    }

    func testExpandedSlotsSameProviderUsesAnotherAI() {
        let config = IslandConfig.default
        XCTAssertEqual(config.expandedSlots[2].provider, .gemini)
        // 양쪽이 같은 AI여도 세 번째 칸은 다른 AI로 채움.
        XCTAssertNotEqual(config.expandedSlots[2].provider, .claude)
    }

    func testSetExpandedKeepsOtherSlotsAndPersists() {
        var config = IslandConfig.default
        config.setExpanded(IslandSlot(provider: .grok, kind: .session), at: 1)
        XCTAssertEqual(config.expandedSlots[0], config.leading)
        XCTAssertEqual(config.expandedSlots[1].provider, .grok)
        XCTAssertEqual(config.expanded?.count, 3)
        config.setExpanded(IslandSlot(provider: .grok, kind: .session), at: 5)
        XCTAssertEqual(config.expanded?.count, 3)
        store.islandConfig = config
        XCTAssertEqual(store.islandConfig.expandedSlots, config.expandedSlots)
    }
}
