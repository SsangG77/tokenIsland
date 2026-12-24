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

    func testWindowPointsStartSessionAtZeroWithoutRecords() {
        // 앱을 닫아 둔 동안 기록 없음: 창 시작 0%에서 지금 36%까지 선이 이어져야 함.
        let windowStart = start
        let now = start.addingTimeInterval(88 * 60)
        let old = [UsageSample(date: start.addingTimeInterval(-3 * 3600), session: 0.8, weekly: 0.1, model: 0.05)]
        let session = UsageAnalytics.windowPoints(old, from: windowStart, to: now, start: .zero, current: 0.36) { $0.session }
        XCTAssertEqual(session.map(\.value), [0, 0.36])
        XCTAssertEqual(session.first?.date, windowStart)
        XCTAssertEqual(UsageAnalytics.segments(session) { $0.value }.count, 1)
        // 주간은 창 시작 전 마지막 값에서 시작.
        let weekly = UsageAnalytics.windowPoints(old, from: windowStart, to: now, start: .lastBefore, current: 0.12) { $0.weekly }
        XCTAssertEqual(weekly.map(\.value), [0.1, 0.12])
        // 시작점이 없으면 지금 값 하나뿐.
        XCTAssertEqual(UsageAnalytics.windowPoints(old, from: windowStart, to: now, start: .none, current: 0.36) { $0.session }.count, 1)
    }

    func testWindowPointsKeepRecordsInsideWindow() {
        let now = start.addingTimeInterval(3 * 3600)
        let history = [
            UsageSample(date: start.addingTimeInterval(-600), session: 0.9, weekly: 0.2),
            UsageSample(date: start, session: 0.02, weekly: 0.2),
            UsageSample(date: start.addingTimeInterval(3600), session: 0.2, weekly: 0.25),
            UsageSample(date: now, session: 0.4, weekly: 0.3),
        ]
        let session = UsageAnalytics.windowPoints(history, from: start, to: now, start: .zero, current: 0.41) { $0.session }
        // 시작 시각 기록은 시작점 대신, 지금 시각 기록은 지금 값으로 바뀜. 창 밖(0.9)은 뺌.
        XCTAssertEqual(session.map(\.value), [0.02, 0.2, 0.41])
    }

    func testFilledAddsSessionStartAndLatestValue() {
        // 이전 세션 기록 뒤 앱을 닫아 둠. 새 세션은 4시간 뒤 시작, 지금 36%.
        let now = start.addingTimeInterval(6 * 3600)
        let reset = now.addingTimeInterval(3 * 3600)
        let snapshot = UsageSnapshot(provider: .claude, session: LimitWindow(usedFraction: 0.36, resetsAt: reset), weekly: LimitWindow(usedFraction: 0.12, resetsAt: nil), fetchedAt: now)
        let history = [UsageSample(date: start, session: 0.8, weekly: 0.1)]
        let filled = UsageAnalytics.filled(history, snapshot: snapshot, now: now)
        let sessionStart = reset.addingTimeInterval(-snapshot.length(.session))
        XCTAssertEqual(filled.map(\.date), [start, sessionStart, now])
        XCTAssertEqual(filled.map(\.session), [0.8, 0, 0.36])
        // 이전 세션(0.8)과 새 세션(0 → 0.36)은 따로 그림.
        XCTAssertEqual(UsageAnalytics.segments(filled) { $0.session }.map(\.count), [1, 2])
        // 주간은 시작점이 없어 이전 값에서 지금 값으로 이어짐.
        XCTAssertEqual(UsageAnalytics.segments(filled) { $0.weekly }.map(\.count), [2])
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
        // 15분 간격 2일 + 지금.
        XCTAssertEqual(history.count, 2 * 96 + 1)
        XCTAssertEqual(history.last?.date, start)
        XCTAssertTrue(history.allSatisfy { ($0.session ?? 0) >= 0 && ($0.session ?? 0) <= 1 })
        // 이번 주 안에서는 주간 값이 줄지 않고 지금 값까지 이어짐.
        let weekly = history.compactMap { $0.weekly }
        XCTAssertTrue(zip(weekly, weekly.dropFirst()).allSatisfy { $0 <= $1 + 0.011 })
    }

    private func hourly(_ values: [Double]) -> [UsageSample] {
        values.enumerated().map { UsageSample(date: start.addingTimeInterval(Double($0) * 3600), session: $1, weekly: nil) }
    }

    func testSessionBlocksSplitAtResetWithPeak() {
        let samples = hourly([0.2, 0.6, 0.6, 0.0, 0.3])
        let blocks = UsageAnalytics.sessionBlocks(samples, from: start, to: start.addingTimeInterval(4 * 3600), window: 5 * 3600)
        XCTAssertEqual(blocks.map { $0.peak }, [0.6, 0.3])
        XCTAssertEqual(blocks.map { $0.startsAtReset }, [false, true])
        XCTAssertEqual(blocks[0].end, blocks[1].start)
        XCTAssertEqual(blocks[1].start, start.addingTimeInterval(3 * 3600))
        XCTAssertEqual(blocks[1].end, start.addingTimeInterval(4 * 3600))
    }

    func testSessionBlocksStopAtWindowLengthWhenNoRecords() {
        let samples = [
            UsageSample(date: start, session: 0.4, weekly: nil),
            UsageSample(date: start.addingTimeInterval(20 * 3600), session: 0.5, weekly: nil)
        ]
        let blocks = UsageAnalytics.sessionBlocks(samples, from: start, to: start.addingTimeInterval(21 * 3600), window: 5 * 3600)
        XCTAssertEqual(blocks.count, 2)
        XCTAssertEqual(blocks[0].end, start.addingTimeInterval(5 * 3600))
    }

    func testSessionBlocksUseKnownCurrentStartAndClipLeft() {
        let samples = hourly([0.2, 0.3, 0.3, 0.3])
        let current = start.addingTimeInterval(2.5 * 3600)
        let blocks = UsageAnalytics.sessionBlocks(
            samples, from: start.addingTimeInterval(1800), to: start.addingTimeInterval(3 * 3600),
            window: 5 * 3600, currentStart: current
        )
        XCTAssertEqual(blocks.map { $0.start }, [start.addingTimeInterval(1800), current])
        XCTAssertEqual(blocks.map { $0.startsAtReset }, [false, true])
    }

    func testLinePointsKeepEveryChangeAndDropFlatMiddle() {
        let samples = [0.1, 0.2, 0.2, 0.2, 0.2, 0.3].enumerated().map { index, value in
            UsageSample(date: start.addingTimeInterval(Double(index) * 60), session: nil, weekly: value)
        }
        let points = UsageAnalytics.linePoints(samples, from: start, to: start.addingTimeInterval(3600)) { $0.weekly }
        XCTAssertEqual(points.map { $0.value }, [0.1, 0.2, 0.2, 0.3])
        XCTAssertEqual(points.map { $0.date.timeIntervalSince(start) }, [0, 60, 240, 300])
    }

    func testLinePointsIgnoreOutsideRange() {
        let samples = (0..<4).map { UsageSample(date: start.addingTimeInterval(Double($0) * 60), session: nil, weekly: Double($0) / 10) }
        let points = UsageAnalytics.linePoints(samples, from: start.addingTimeInterval(60), to: start.addingTimeInterval(120)) { $0.weekly }
        XCTAssertEqual(points.map { $0.value }, [0.1, 0.2])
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
