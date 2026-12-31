import XCTest
@testable import TokenIslandKit

final class WidgetTimelineTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 2_000_000)

    func testWithoutCountdownOnlyNowAndResets() {
        let reset = now.addingTimeInterval(600)
        XCTAssertEqual(WidgetTimeline.dates(from: now, resets: [reset, now.addingTimeInterval(-5)], countsDown: false), [now, reset])
    }

    func testCountdownAddsMinutesThenTenMinutes() {
        let reset = now.addingTimeInterval(90)
        let dates = WidgetTimeline.dates(from: now, resets: [reset, now.addingTimeInterval(120)], countsDown: true)
        XCTAssertEqual(Array(dates.prefix(4)), [now, now.addingTimeInterval(60), reset, now.addingTimeInterval(120)])
        XCTAssertEqual(dates.last, now.addingTimeInterval(6 * 3600))
        // 지금 1 + 1분 간격 60 + 10분 간격 30 + 겹치지 않는 초기화 1.
        XCTAssertEqual(dates.count, 92)
        XCTAssertEqual(dates, dates.sorted())
    }
}
