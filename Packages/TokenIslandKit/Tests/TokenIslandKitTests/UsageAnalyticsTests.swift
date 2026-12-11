import XCTest
@testable import TokenIslandKit

final class UsageAnalyticsTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_700_000_000)

    func testBucketsKeepPeakAndMarkReset() {
        let samples = [
            UsageSample(date: start.addingTimeInterval(60), session: 0.4, weekly: 0.1),
            UsageSample(date: start.addingTimeInterval(120), session: 0.9, weekly: 0.2),
            UsageSample(date: start.addingTimeInterval(3_700), session: 0.1, weekly: 0.2),
        ]
        let buckets = UsageAnalytics.buckets(samples, from: start, to: start.addingTimeInterval(7_200), count: 2)
        XCTAssertEqual(buckets.count, 2)
        XCTAssertEqual(buckets[0].sessionPeak ?? 0, 0.9, accuracy: 0.0001)
        XCTAssertFalse(buckets[0].sessionReset)
        XCTAssertTrue(buckets[1].sessionReset)
        XCTAssertFalse(buckets[1].weeklyReset)
    }

    func testSegmentsBreakAtReset() {
        // 0.2 → 0.6 → 0.9 다음 0.05로 초기화, 다시 0.3까지 오름. 값이 없는 항목은 빠짐.
        let values: [Double?] = [0.2, 0.6, nil, 0.9, 0.05, 0.3]
        let segments = UsageAnalytics.segments(values) { $0 }
        XCTAssertEqual(segments.map { $0.compactMap { $0 } }, [[0.2, 0.6, 0.9], [0.05, 0.3]])
    }

    func testSegmentsKeepSmallDipsAndSplitLowResets() {
        // 작은 하락(반올림, 이동 창)은 끊지 않음.
        XCTAssertEqual(UsageAnalytics.segments([0.5, 0.48, 0.52]) { $0 }.count, 1)
        XCTAssertFalse(UsageAnalytics.isReset(from: 0.10, to: 0.08))
        // 낮은 값에서의 초기화(15% → 1%)도 끊음.
        XCTAssertTrue(UsageAnalytics.isReset(from: 0.15, to: 0.01))
        XCTAssertEqual(UsageAnalytics.segments([0.1, 0.15, 0.01, 0.04]) { $0 }.count, 2)
        // 초기화가 연달아 있으면 점 하나짜리 구간도 남김.
        XCTAssertEqual(UsageAnalytics.segments([0.9, 0.1, 0.0]) { $0 }.map(\.count), [1, 1, 1])
        XCTAssertTrue(UsageAnalytics.segments([Double]()) { $0 }.isEmpty)
    }

    func testInsightsCountLimitHitsOncePerRun() {
        let samples = [0.5, 1.0, 1.0, 0.1, 1.0].enumerated().map { index, value in
            UsageSample(date: start.addingTimeInterval(Double(index) * 900), session: value, weekly: 0.5)
        }
        let insights = UsageAnalytics.insights(samples)
        XCTAssertEqual(insights.limitHits, 2)
        XCTAssertEqual(insights.averageWeekly ?? 0, 0.5, accuracy: 0.0001)
    }

    func testSampleHistoryEndsAtNowWithinRange() {
        let history = UsageAnalytics.sampleHistory(.claude, now: start, days: 2)
        XCTAssertEqual(history.count, 49)
        XCTAssertEqual(history.last?.date, start)
        XCTAssertTrue(history.allSatisfy { ($0.session ?? 0) >= 0 && ($0.session ?? 0) <= 1 })
    }

    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        utc.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    func testTicksEveryFourHoursInHalfDay() {
        let end = date(10, 18, 30)
        let ticks = UsageAnalytics.ticks(from: end.addingTimeInterval(-12 * 3600), to: end, step: .hours(4), calendar: utc)
        XCTAssertEqual(ticks, [date(10, 8), date(10, 12), date(10, 16)])
    }

    func testTicksEverySixHoursAcrossMidnight() {
        let end = date(10, 2)
        let ticks = UsageAnalytics.ticks(from: end.addingTimeInterval(-24 * 3600), to: end, step: .hours(6), calendar: utc)
        XCTAssertEqual(ticks, [date(9, 6), date(9, 12), date(9, 18), date(10, 0)])
    }

    func testTicksDailyForThreeAndSevenDays() {
        let end = date(10, 18, 30)
        let three = UsageAnalytics.ticks(from: end.addingTimeInterval(-3 * 86_400), to: end, step: .days(1), calendar: utc)
        XCTAssertEqual(three, [date(8, 0), date(9, 0), date(10, 0)])
        let seven = UsageAnalytics.ticks(from: end.addingTimeInterval(-7 * 86_400), to: end, step: .days(1), calendar: utc)
        XCTAssertEqual(seven.count, 7)
        XCTAssertEqual(seven.first, date(4, 0))
        XCTAssertEqual(seven.last, date(10, 0))
    }

    func testProjectedFraction() {
        let window = LimitWindow(usedFraction: 0.5, resetsAt: start.addingTimeInterval(2.5 * 3600))
        let projected = Forecast.projectedFraction(window: window, windowLength: 5 * 3600, now: start)
        XCTAssertEqual(projected ?? 0, 1.0, accuracy: 0.0001)
    }
}
