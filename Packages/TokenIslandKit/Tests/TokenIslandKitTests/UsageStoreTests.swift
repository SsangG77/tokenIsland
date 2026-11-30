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
        store.save(snapshot(.claude, session: 0.2, at: t0.addingTimeInterval(5 * 60)))
        store.save(snapshot(.claude, session: 0.3, at: t0.addingTimeInterval(16 * 60)))

        let history = store.history(for: .claude)
        XCTAssertEqual(history.count, 2)
        XCTAssertEqual(history.last?.session ?? 0, 0.3, accuracy: 0.0001)
        XCTAssertTrue(store.history(for: .chatgpt).isEmpty)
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
}
