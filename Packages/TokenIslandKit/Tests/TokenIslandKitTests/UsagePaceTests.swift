import XCTest
@testable import TokenIslandKit

final class UsagePaceTests: XCTestCase {
    private let fiveHours: TimeInterval = 5 * 3600
    private let now = Date(timeIntervalSince1970: 1_000_000)

    /// 5시간 창에서 `elapsedHours` 지난 시점의 창.
    private func window(_ fraction: Double, elapsedHours: Double) -> LimitWindow {
        LimitWindow(usedFraction: fraction, resetsAt: now.addingTimeInterval((5 - elapsedHours) * 3600))
    }

    private func pace(_ window: LimitWindow) -> UsagePace {
        UsagePace.of(window: window, windowLength: fiveHours, now: now)
    }

    func testWeeklyExampleFromSangjin() {
        // 7일 창에서 56% 지남(목요일). 50~56% 적정, 미만 여유, 초과 초과.
        let week: TimeInterval = 7 * 86_400
        let resetsAt = now.addingTimeInterval(week * 0.44)
        func weekly(_ fraction: Double) -> UsagePace {
            UsagePace.of(window: LimitWindow(usedFraction: fraction, resetsAt: resetsAt), windowLength: week, now: now)
        }
        XCTAssertEqual(weekly(0.45), .relaxed)
        XCTAssertEqual(weekly(0.50), .steady)
        XCTAssertEqual(weekly(0.56), .steady)
        XCTAssertEqual(weekly(0.60), .over)
    }

    func testOverWhenAheadOfElapsedTime() {
        // 2시간(40%) 지남, 60% 사용.
        XCTAssertEqual(pace(window(0.6, elapsedHours: 2)), .over)
    }

    func testSteadyJustBelowElapsed() {
        // 2.5시간(50%) 지남, 46% 사용.
        XCTAssertEqual(pace(window(0.46, elapsedHours: 2.5)), .steady)
    }

    func testRelaxedWhenBehind() {
        // 4시간(80%) 지남, 30% 사용.
        XCTAssertEqual(pace(window(0.3, elapsedHours: 4)), .relaxed)
    }

    func testFullIsAlwaysOver() {
        XCTAssertEqual(pace(window(1, elapsedHours: 4.9)), .over)
    }

    func testJustStartedUsesFraction() {
        // 10분 지남, 5% 사용. 지난 시간(3%)보다 많지만 시작 직후라 사용률 기준으로 여유.
        XCTAssertEqual(pace(window(0.05, elapsedHours: 1.0 / 6)), .relaxed)
    }

    func testProviderLengthIsUsedOnlyWhenWindowHasNone() {
        // 초기화까지 2.5시간, 40% 사용. 기본 5시간 창이면 50%가 지나 여유, 3시간 창이면 17%만 지나 초과.
        let resetsAt = now.addingTimeInterval(2.5 * 3600)
        let noLength = LimitWindow(usedFraction: 0.4, resetsAt: resetsAt)
        XCTAssertEqual(UsagePace.of(window: noLength, provider: .claude, kind: .session, now: now), .relaxed)
        let threeHours = LimitWindow(usedFraction: 0.4, resetsAt: resetsAt, length: 3 * 3600)
        XCTAssertEqual(UsagePace.of(window: threeHours, provider: .claude, kind: .session, now: now), .over)
    }

    func testAfterResetIsRelaxed() {
        // 초기화가 지나 0%로 바뀐 값.
        let window = LimitWindow(usedFraction: 0.9, resetsAt: now.addingTimeInterval(-60)).resolved(at: now)
        XCTAssertEqual(UsagePace.of(window: window, provider: .claude, kind: .session, now: now), .relaxed)
    }

    func testNoResetUsesFraction() {
        XCTAssertEqual(pace(LimitWindow(usedFraction: 0.95, resetsAt: nil)), .over)
        XCTAssertEqual(pace(LimitWindow(usedFraction: 0.75, resetsAt: nil)), .steady)
        XCTAssertEqual(pace(LimitWindow(usedFraction: 0.2, resetsAt: nil)), .relaxed)
    }
}
