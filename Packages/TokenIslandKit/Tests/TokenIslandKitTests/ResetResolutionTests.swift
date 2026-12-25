import XCTest
@testable import TokenIslandKit

/// 초기화 시각이 지나면 앱이 다시 조회하기 전에도 화면 값이 0%가 되는지.
final class ResetResolutionTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 2_000_000)

    func testWindowAfterResetIsZero() {
        let reset = now.addingTimeInterval(-60)
        let window = LimitWindow(usedFraction: 0.95, resetsAt: reset, length: 18_000)
        let resolved = window.resolved(at: now)
        XCTAssertEqual(resolved.usedFraction, 0)
        XCTAssertEqual(resolved.resetsAt, reset)
        XCTAssertEqual(resolved.length, 18_000)
        XCTAssertTrue(window.hasReset(at: now))
    }

    func testWindowBeforeResetIsUnchanged() {
        let window = LimitWindow(usedFraction: 0.4, resetsAt: now.addingTimeInterval(60))
        XCTAssertEqual(window.resolved(at: now), window)
        let unknown = LimitWindow(usedFraction: 0.4, resetsAt: nil)
        XCTAssertEqual(unknown.resolved(at: now), unknown)
    }

    func testSnapshotResolvesEveryWindow() {
        let past = now.addingTimeInterval(-1)
        let future = now.addingTimeInterval(3600)
        let snapshot = UsageSnapshot(
            provider: .claude,
            session: LimitWindow(usedFraction: 1, resetsAt: past),
            weekly: LimitWindow(usedFraction: 0.6, resetsAt: future),
            fetchedAt: now.addingTimeInterval(-600),
            extras: [ExtraWindow(name: "Opus", window: LimitWindow(usedFraction: 0.3, resetsAt: past))],
            model: LimitWindow(usedFraction: 0.7, resetsAt: past)
        )
        let resolved = snapshot.resolved(at: now)
        XCTAssertEqual(resolved.session?.usedFraction, 0)
        XCTAssertEqual(resolved.weekly?.usedFraction, 0.6)
        XCTAssertEqual(resolved.model?.usedFraction, 0)
        XCTAssertEqual(resolved.extras?.first?.window.usedFraction, 0)
        XCTAssertEqual(resolved.fetchedAt, snapshot.fetchedAt)
    }

    func testUpcomingResetsSortedUniqueAndBounded() {
        let a = now.addingTimeInterval(600)
        let b = now.addingTimeInterval(7200)
        let snapshots = [
            UsageSnapshot(provider: .claude, session: LimitWindow(usedFraction: 0.5, resetsAt: b), weekly: LimitWindow(usedFraction: 0.5, resetsAt: now.addingTimeInterval(9 * 86_400)), fetchedAt: now),
            UsageSnapshot(provider: .chatgpt, session: LimitWindow(usedFraction: 0.5, resetsAt: a), weekly: LimitWindow(usedFraction: 0.5, resetsAt: b), fetchedAt: now),
            UsageSnapshot(provider: .gemini, session: LimitWindow(usedFraction: 0.5, resetsAt: now.addingTimeInterval(-5)), weekly: nil, fetchedAt: now),
        ]
        XCTAssertEqual(snapshots.upcomingResets(after: now, within: 86_400), [a, b])
    }
}
