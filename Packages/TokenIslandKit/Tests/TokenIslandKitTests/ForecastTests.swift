import XCTest
@testable import TokenIslandKit

final class ForecastTests: XCTestCase {
    private let fiveHours: TimeInterval = 5 * 3600

    func testHitsLimitBeforeReset() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        // 5시간 창에서 2시간 지남, 80% 사용. 속도 40%/시간 → 30분 뒤 도달.
        let window = LimitWindow(usedFraction: 0.8, resetsAt: now.addingTimeInterval(3 * 3600))
        let hit = Forecast.limitHitDate(window: window, windowLength: fiveHours, now: now)
        XCTAssertEqual(hit?.timeIntervalSince(now) ?? -1, 1800, accuracy: 1)
    }

    func testNoHitWhenPaceIsSlow() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        // 4시간 지남, 20% 사용. 남은 1시간 안에 도달하지 않음.
        let window = LimitWindow(usedFraction: 0.2, resetsAt: now.addingTimeInterval(3600))
        XCTAssertNil(Forecast.limitHitDate(window: window, windowLength: fiveHours, now: now))
    }

    func testFractionIsClamped() {
        XCTAssertEqual(LimitWindow(usedFraction: 1.4, resetsAt: nil).usedPercent, 100)
    }
}
