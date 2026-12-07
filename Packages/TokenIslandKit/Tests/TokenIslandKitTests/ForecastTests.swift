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

    func testWarnsWhenHitIsWithinLead() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        // 30분 뒤 도달 예상. 기준 30분 안이므로 알림.
        let window = LimitWindow(usedFraction: 0.8, resetsAt: now.addingTimeInterval(3 * 3600))
        let hit = Forecast.warningDate(window: window, windowLength: fiveHours, now: now, lead: 1800, lastWarnedReset: nil)
        XCTAssertEqual(hit?.timeIntervalSince(now) ?? -1, 1800, accuracy: 1)
    }

    func testNoWarningWhenHitIsFar() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        // 1시간 지남, 30% 사용. 2시간 20분 뒤 도달 예상이라 아직 알리지 않음.
        let window = LimitWindow(usedFraction: 0.3, resetsAt: now.addingTimeInterval(4 * 3600))
        XCTAssertNotNil(Forecast.limitHitDate(window: window, windowLength: fiveHours, now: now))
        XCTAssertNil(Forecast.warningDate(window: window, windowLength: fiveHours, now: now, lead: 1800, lastWarnedReset: nil))
    }

    func testWarnsOncePerWindow() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let reset = now.addingTimeInterval(3 * 3600)
        let window = LimitWindow(usedFraction: 0.8, resetsAt: reset)
        // 같은 창에서 이미 알렸으면 다시 알리지 않음. 초기화 시각이 몇 초 달라도 같은 창임.
        XCTAssertNil(Forecast.warningDate(window: window, windowLength: fiveHours, now: now, lead: 1800, lastWarnedReset: reset.addingTimeInterval(20)))
        // 이전 창에서 알린 기록은 새 창을 막지 않음.
        XCTAssertNotNil(Forecast.warningDate(window: window, windowLength: fiveHours, now: now, lead: 1800, lastWarnedReset: reset.addingTimeInterval(-5 * 3600)))
    }

    func testNoWarningAtLimitOrWithoutReset() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let full = LimitWindow(usedFraction: 1, resetsAt: now.addingTimeInterval(3600))
        XCTAssertNil(Forecast.warningDate(window: full, windowLength: fiveHours, now: now, lead: 1800, lastWarnedReset: nil))
        let noReset = LimitWindow(usedFraction: 0.9, resetsAt: nil)
        XCTAssertNil(Forecast.warningDate(window: noReset, windowLength: fiveHours, now: now, lead: 1800, lastWarnedReset: nil))
    }
}
