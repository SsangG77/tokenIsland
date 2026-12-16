import Foundation

/// 차트 한 칸. 기간을 같은 길이로 나눈 구간.
public struct UsageBucket: Hashable, Sendable {
    public var start: Date
    /// 구간 안 세션 사용률 최고치.
    public var sessionPeak: Double?
    /// 구간 안 마지막 주간 사용률.
    public var weekly: Double?
    /// 구간 안 마지막 모델별 주간 사용률(Claude Fable).
    public var model: Double? = nil
    /// 구간 안 마지막 추가 한도 사용률. 키는 한도 이름.
    public var extras: [String: Double] = [:]
    /// 구간 안에서 세션 한도가 초기화됨.
    public var sessionReset: Bool
    /// 구간 안에서 주간 한도가 초기화됨.
    public var weeklyReset: Bool
}

/// 기간 요약.
public struct UsageInsights: Hashable, Sendable {
    /// 세션 한도에 도달한 횟수.
    public var limitHits: Int
    /// 세션 최고치가 90% 이상인 날 수.
    public var heavyDays: Int
    /// 세션 최고치가 25% 미만인 날 수.
    public var lightDays: Int
    public var averageSession: Double?
    public var averageWeekly: Double?
    /// 모델별 주간 평균(Claude Fable). 기록이 없으면 nil.
    public var averageModel: Double? = nil
    /// 기록이 있는 날 수.
    public var activeDays: Int
}

/// 차트 x축 눈금 간격.
public enum AxisStep: Hashable, Sendable {
    case hours(Int)
    case days(Int)
}

/// 사용 기록 계산. 분석 화면의 재료.
public enum UsageAnalytics {
    /// 초기화로 보는 사용률 하락 폭.
    static let resetDrop = 0.2

    /// 앞 값에서 뒤 값으로 갈 때 한도가 초기화됐는지. 기록에 초기화 시각이 없어 값 하락으로 판단함.
    /// 크게 떨어졌거나(20%p 초과), 낮은 값이어도 절반 아래로 떨어지면(3%p 초과) 초기화로 봄.
    public static func isReset(from before: Double, to after: Double) -> Bool {
        let drop = before - after
        return drop > resetDrop || (drop > 0.03 && after < before * 0.5)
    }

    /// 시간순 항목을 초기화 지점에서 끊어 구간으로 나눔. 값이 없는 항목은 뺌.
    /// 꺾은선을 구간마다 따로 그려 초기화 전 마지막 값과 초기화 뒤 값을 잇지 않게 함.
    public static func segments<Item>(_ items: [Item], value: (Item) -> Double?) -> [[Item]] {
        var result: [[Item]] = []
        var current: [Item] = []
        var last: Double?
        for item in items {
            guard let now = value(item) else { continue }
            if let before = last, isReset(from: before, to: now), !current.isEmpty {
                result.append(current)
                current = []
            }
            current.append(item)
            last = now
        }
        if !current.isEmpty { result.append(current) }
        return result
    }

    /// 현재 창 그래프의 시작점을 정하는 방법.
    public enum WindowStart: Sendable {
        /// 시작점 없음. 창 안 기록만 그림.
        case none
        /// 창 시작 시각에 0. 세션 한도는 창이 시작될 때 0에서 출발하므로 실제 값임.
        case zero
        /// 창 시작 전 마지막 기록 값. 주간, 모델처럼 창보다 긴 한도용.
        case lastBefore
    }

    /// 현재 창(예: 5시간 세션) 그래프에 그릴 시각과 값. 창 시작점, 창 안 기록, 지금 값 순서.
    /// 앱을 닫아 둔 동안은 기록이 없어(백그라운드 갱신은 iOS가 드물게 돌림) 창 안 기록만 쓰면
    /// 지금 값 하나만 남아 선이 안 보임. 창 시작점을 더해 세션 시작부터 지금까지 선이 이어지게 함.
    public static func windowPoints(
        _ history: [UsageSample],
        from start: Date,
        to now: Date,
        start origin: WindowStart,
        current: Double?,
        value: (UsageSample) -> Double?
    ) -> [(date: Date, value: Double)] {
        var result: [(date: Date, value: Double)] = []
        switch origin {
        case .none:
            break
        case .zero:
            result.append((start, 0))
        case .lastBefore:
            if let before = history.last(where: { $0.date < start && value($0) != nil }), let v = value(before) {
                result.append((start, v))
            }
        }
        for sample in history where sample.date >= start && sample.date <= now {
            guard let v = value(sample) else { continue }
            // 창 시작점과 같은 시각의 기록은 기록 값을 씀.
            if let last = result.last, last.date == sample.date { result.removeLast() }
            result.append((sample.date, v))
        }
        if let current {
            if let last = result.last, last.date == now { result.removeLast() }
            result.append((now, current))
        }
        return result
    }

    /// 기록 그래프(위젯)용 기록. 기록 사이 빈 곳을 아는 값으로 메움.
    /// - 지금 세션이 시작된 시각에 세션 0%를 넣음(초기화 시각을 알 때만). 앱을 닫아 둔 동안 기록이 없어도 세션 선이 시작부터 이어짐.
    /// - 마지막 기록보다 새 값(15분 간격 사이에 받은 값)을 끝에 붙임.
    public static func filled(_ samples: [UsageSample], snapshot: UsageSnapshot?, now: Date) -> [UsageSample] {
        guard let snapshot else { return samples }
        var result = samples
        if let reset = snapshot.session?.resetsAt, reset > now {
            let start = reset.addingTimeInterval(-snapshot.length(.session))
            if start <= now, !result.contains(where: { $0.date == start }) {
                let index = result.firstIndex { $0.date > start } ?? result.endIndex
                result.insert(UsageSample(date: start, session: 0, weekly: nil), at: index)
            }
        }
        if snapshot.fetchedAt <= now, snapshot.fetchedAt > (result.last?.date ?? .distantPast) {
            result.append(UsageSample(
                date: snapshot.fetchedAt,
                session: snapshot.session?.usedFraction,
                weekly: snapshot.weekly?.usedFraction,
                model: snapshot.model?.usedFraction
            ))
        }
        return result
    }

    public static func buckets(_ samples: [UsageSample], from start: Date, to end: Date, count: Int) -> [UsageBucket] {
        guard count > 0, end > start else { return [] }
        let step = end.timeIntervalSince(start) / Double(count)
        var result: [UsageBucket] = []
        result.reserveCapacity(count)
        for index in 0..<count {
            result.append(UsageBucket(
                start: start.addingTimeInterval(Double(index) * step),
                sessionPeak: nil, weekly: nil, sessionReset: false, weeklyReset: false
            ))
        }

        var previous: UsageSample?
        for sample in samples.sorted(by: { $0.date < $1.date }) {
            if sample.date >= start && sample.date <= end {
                let index = min(count - 1, max(0, Int(sample.date.timeIntervalSince(start) / step)))
                if let session = sample.session {
                    result[index].sessionPeak = max(result[index].sessionPeak ?? 0, session)
                }
                if let weekly = sample.weekly {
                    result[index].weekly = weekly
                }
                if let model = sample.model {
                    result[index].model = model
                }
                for (name, value) in sample.extras ?? [:] {
                    result[index].extras[name] = value
                }
                if let before = previous {
                    if let a = before.session, let b = sample.session, isReset(from: a, to: b) {
                        result[index].sessionReset = true
                    }
                    if let a = before.weekly, let b = sample.weekly, isReset(from: a, to: b) {
                        result[index].weeklyReset = true
                    }
                }
            }
            previous = sample
        }
        return result
    }

    /// 구간 안의 x축 눈금 시각. 끝 날짜 0시를 기준으로 간격만큼 떨어진 정각만 고름.
    /// 예: 4시간 간격이면 0, 4, 8, 12, 16, 20시. 1일 간격이면 날마다 0시.
    public static func ticks(from start: Date, to end: Date, step: AxisStep, calendar: Calendar = .current) -> [Date] {
        guard end > start else { return [] }
        let component: Calendar.Component
        let count: Int
        switch step {
        case .hours(let hours):
            component = .hour
            count = max(1, hours)
        case .days(let days):
            component = .day
            count = max(1, days)
        }
        let anchor = calendar.startOfDay(for: end)
        var result: [Date] = []
        var offset = 0
        while let tick = calendar.date(byAdding: component, value: offset, to: anchor), tick <= end {
            if tick >= start { result.append(tick) }
            offset += count
        }
        offset = -count
        while let tick = calendar.date(byAdding: component, value: offset, to: anchor), tick >= start {
            result.insert(tick, at: 0)
            offset -= count
        }
        return result
    }

    /// 날짜별 세션 최고치. 키는 그날 0시.
    public static func dailyPeaks(_ samples: [UsageSample], calendar: Calendar = .current) -> [Date: Double] {
        var result: [Date: Double] = [:]
        for sample in samples {
            guard let session = sample.session else { continue }
            let day = calendar.startOfDay(for: sample.date)
            result[day] = max(result[day] ?? 0, session)
        }
        return result
    }

    public static func insights(_ samples: [UsageSample], calendar: Calendar = .current) -> UsageInsights {
        let sorted = samples.sorted { $0.date < $1.date }
        var hits = 0
        var wasAtLimit = false
        for sample in sorted {
            let atLimit = (sample.session ?? 0) >= 0.995
            if atLimit && !wasAtLimit { hits += 1 }
            wasAtLimit = atLimit
        }
        let peaks = dailyPeaks(sorted, calendar: calendar)
        let sessions = sorted.compactMap { $0.session }
        let weeklies = sorted.compactMap { $0.weekly }
        let models = sorted.compactMap { $0.model }
        return UsageInsights(
            limitHits: hits,
            heavyDays: peaks.values.filter { $0 >= 0.9 }.count,
            lightDays: peaks.values.filter { $0 < 0.25 }.count,
            averageSession: average(sessions),
            averageWeekly: average(weeklies),
            averageModel: average(models),
            activeDays: peaks.count
        )
    }

    /// 기록에 나온 추가 한도 이름. 처음 나온 순서, 최대 `limit`개.
    public static func extraNames(_ samples: [UsageSample], limit: Int = 4) -> [String] {
        var names: [String] = []
        for sample in samples {
            guard let extras = sample.extras else { continue }
            for name in extras.keys.sorted() where !names.contains(name) {
                names.append(name)
            }
        }
        return Array(names.prefix(limit))
    }

    static func average(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    /// 서비스 연결 전 화면 확인용 예시 기록. 1시간 간격.
    public static func sampleHistory(_ provider: Provider, now: Date = Date(), days: Int = 90) -> [UsageSample] {
        let intensity: Double
        switch provider {
        case .claude: intensity = 1.0
        case .chatgpt: intensity = 0.6
        case .gemini: intensity = 0.3
        default: intensity = 0.45
        }
        let current = UsageSnapshot.sample(provider, now: now)
        let hours = max(1, days) * 24
        var result: [UsageSample] = []
        result.reserveCapacity(hours + 1)
        for back in stride(from: hours, through: 1, by: -1) {
            let date = now.addingTimeInterval(-Double(back) * 3600)
            let hourIndex = max(0, Int(date.timeIntervalSince1970 / 3600))
            let dayIndex = hourIndex / 24
            let dayFactor = 0.25 + 0.75 * abs(sin(Double(dayIndex) * 1.7 + intensity * 3))
            let sessionPhase = Double(hourIndex % 5) / 4
            let session = min(1, sessionPhase * dayFactor * intensity * 1.25)
            let weekPhase = Double(hourIndex % 168) / 167
            let weekly = min(1, weekPhase * 0.75 * intensity)
            let model: Double? = provider.kinds.contains(.model) ? min(1, weekPhase * 0.55 * intensity) : nil
            result.append(UsageSample(date: date, session: session, weekly: weekly, model: model))
        }
        result.append(UsageSample(
            date: now,
            session: current.session?.usedFraction,
            weekly: current.weekly?.usedFraction,
            model: current.model?.usedFraction
        ))
        return result
    }
}
