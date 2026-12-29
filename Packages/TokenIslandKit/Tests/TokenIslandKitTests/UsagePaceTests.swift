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

    func testOverWhenAheadOfElapsedTime() {
        // 2시간(40%) 지남, 60% 사용 → 예상 150%.
        XCTAssertEqual(pace(window(0.6, elapsedHours: 2)), .over)
    }

    func testSteadyNearEvenPace() {
        // 2.5시간(50%) 지남, 45% 사용 → 예상 90%.
        XCTAssertEqual(pace(window(0.45, elapsedHours: 2.5)), .steady)
    }

    func testRelaxedWhenBehind() {
        // 4시간(80%) 지남, 30% 사용 → 예상 37.5%.
        XCTAssertEqual(pace(window(0.3, elapsedHours: 4)), .relaxed)
    }

    func testFullIsAlwaysOver() {
        XCTAssertEqual(pace(window(1, elapsedHours: 4.9)), .over)
    }

    func testJustStartedUsesFraction() {
        // 10분 지남, 5% 사용. 속도로는 150%지만 시작 직후라 여유.
        XCTAssertEqual(pace(window(0.05, elapsedHours: 1.0 / 6)), .relaxed)
    }

    func testNoResetUsesFraction() {
        XCTAssertEqual(pace(LimitWindow(usedFraction: 0.95, resetsAt: nil)), .over)
        XCTAssertEqual(pace(LimitWindow(usedFraction: 0.75, resetsAt: nil)), .steady)
        XCTAssertEqual(pace(LimitWindow(usedFraction: 0.2, resetsAt: nil)), .relaxed)
    }
}
