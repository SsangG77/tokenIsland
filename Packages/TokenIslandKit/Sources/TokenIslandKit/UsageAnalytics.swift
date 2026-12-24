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

    /// 꺾은선에 그릴 시각과 값. 구간 안 기록을 전부 써서 실제로 오른 시점이 그대로 보임.
    /// 값이 그대로인 동안은 처음과 끝만 남김(모양은 같고 점 수만 줄어듦).
    public static func linePoints(
        _ samples: [UsageSample],
        from start: Date,
        to end: Date,
        value: (UsageSample) -> Double?
    ) -> [(date: Date, value: Double)] {
        var result: [(date: Date, value: Double)] = []
        for sample in samples where sample.date >= start && sample.date <= end {
            guard let v = value(sample) else { continue }
            let count = result.count
            if count >= 2, result[count - 1].value == v, result[count - 2].value == v {
                result[count - 1].date = sample.date
            } else {
                result.append((sample.date, v))
            }
        }
        return result
    }

    /// 세션 창 하나. 사용 기록에서 블록 하나로 그림.
    public struct SessionBlock: Hashable, Sendable {
        public var start: Date
        public var end: Date
        /// 창 안 세션 최고치.
        public var peak: Double
        /// 초기화로 시작한 창. 그래프 왼쪽 끝에 걸친 창은 false.
        public var startsAtReset: Bool
    }

    /// 기록을 세션 창으로 나눔. 값이 초기화됐거나 창 길이가 지나면 새 창으로 봄.
    /// 창 끝은 다음 창의 시작이고, 기록이 비어 있으면 창 길이까지만.
    /// - Parameter currentStart: 지금 창의 시작 시각. 초기화 시각을 알 때만.
    public static func sessionBlocks(
        _ samples: [UsageSample],
        from start: Date,
        to end: Date,
        window: TimeInterval,
        currentStart: Date? = nil
    ) -> [SessionBlock] {
        guard window > 0, end > start else { return [] }
        var blocks: [SessionBlock] = []
        var last: Double?
        // 왼쪽 끝에 걸친 창도 맞게 나누도록 한 창 앞부터 봄.
        for sample in samples where sample.date >= start.addingTimeInterval(-window) && sample.date <= end {
            guard let value = sample.session else { continue }
            var opensNew = blocks.isEmpty
            var opensAt = sample.date
            if let block = blocks.last {
                if let before = last, isReset(from: before, to: value) { opensNew = true }
                if sample.date >= block.start.addingTimeInterval(window) { opensNew = true }
                if let currentStart, block.start < currentStart, sample.date >= currentStart {
                    opensNew = true
                    opensAt = currentStart
                }
            }
            if opensNew {
                let isFirst = blocks.isEmpty
                if let index = blocks.indices.last {
                    blocks[index].end = min(opensAt, blocks[index].start.addingTimeInterval(window))
                }
                blocks.append(SessionBlock(start: opensAt, end: end, peak: value, startsAtReset: !isFirst))
            } else {
                blocks[blocks.count - 1].peak = max(blocks[blocks.count - 1].peak, value)
            }
            last = value
        }
        if let index = blocks.indices.last {
            blocks[index].end = min(end, blocks[index].start.addingTimeInterval(window))
        }
        return blocks.compactMap { block in
            guard block.end > start else { return nil }
            var block = block
            if block.start < start {
                block.start = start
                block.startsAtReset = false
            }
            return block
        }
    }

    /// 서비스 연결 전 화면 확인용 예시 기록. 최근 3일은 15분, 그 전은 1시간 간격.
    /// 세션 창마다 몰아 쓰고 쉬는 모양이고, 주간과 모델별은 세션에서 쓴 만큼만 오름.
    public static func sampleHistory(_ provider: Provider, now: Date = Date(), days: Int = 90) -> [UsageSample] {
        let intensity: Double
        switch provider {
        case .claude: intensity = 1.0
        case .chatgpt: intensity = 0.6
        case .gemini: intensity = 0.3
        default: intensity = 0.45
        }
        let current = UsageSnapshot.sample(provider, now: now)
        let window = provider.length(.session)
        let sessionStart = (current.session?.resetsAt ?? now).addingTimeInterval(-window)
        let span = TimeInterval(max(1, days)) * 86_400
        let week = provider.length(.weekly)

        /// 창 안 진행(0~1)에 따른 사용 모양. 앞뒤로 쉬고 가운데에 몰아 씀.
        func shape(_ progress: Double) -> Double {
            let x = min(1, max(0, (progress - 0.05) / 0.45))
            return x * x * (3 - 2 * x)
        }
        let nowShape = max(0.01, shape(now.timeIntervalSince(sessionStart) / window))

        // 창 번호: 지금 창이 0, 과거로 갈수록 -1, -2. 주간 합을 위해 한 주 더 앞에서 시작.
        let first = Int(((-span - week) / window).rounded(.down)) - 1
        func peak(_ index: Int) -> Double {
            if index == 0 { return min(1, (current.session?.usedFraction ?? 0) / nowShape) }
            let wave = 0.25 + 0.75 * abs(sin(Double(index) * 1.7 + intensity * 3))
            // 다섯 창 중 하나는 거의 안 쓰는 시간(밤).
            let rest = abs(index) % 5 == 2 ? 0.06 : 1.0
            return min(1, wave * rest * intensity * 1.25)
        }
        /// 모델별 한도는 일부 창에서만 많이 씀.
        func modelShare(_ index: Int) -> Double { abs(index) % 3 == 0 ? 1 : 0.1 }

        /// 주간에 더해지는 비중. 최근 창은 무거운 작업을 한 날처럼 크게 잡아 12h, 24h에서도 오르는 모양이 보임.
        func weight(_ index: Int) -> Double { index >= -5 ? 3 : 1 }

        // 창마다 그 앞까지 쓴 양의 합.
        var sums: [(all: Double, model: Double)] = [(0, 0)]
        for index in first..<0 {
            let last = sums[sums.count - 1]
            let amount = peak(index) * weight(index)
            sums.append((last.all + amount, last.model + amount * modelShare(index)))
        }
        func used(_ date: Date) -> (session: Double, all: Double, model: Double) {
            let position = date.timeIntervalSince(sessionStart) / window
            let index = min(0, max(first, Int(position.rounded(.down))))
            let session = peak(index) * shape(position - Double(index))
            let before = sums[index - first]
            let amount = session * weight(index)
            return (session, before.all + amount, before.model + amount * modelShare(index))
        }

        let weekStart = (current.weekly?.resetsAt ?? now).addingTimeInterval(-week)
        let nowUsed = used(now)
        let nowBase = used(weekStart)
        let weeklyScale = (current.weekly?.usedFraction ?? 0) / max(0.01, nowUsed.all - nowBase.all)
        let modelScale = (current.model?.usedFraction ?? 0) / max(0.01, nowUsed.model - nowBase.model)
        /// 서비스 값처럼 1% 단위.
        func percent(_ value: Double) -> Double { (min(1, max(0, value)) * 100).rounded() / 100 }

        var result: [UsageSample] = []
        var back = span
        while back > 0 {
            let date = now.addingTimeInterval(-back)
            let weeksAgo = (date.timeIntervalSince(weekStart) / week).rounded(.down)
            let base = used(weekStart.addingTimeInterval(weeksAgo * week))
            let value = used(date)
            result.append(UsageSample(
                date: date,
                session: percent(value.session),
                weekly: current.weekly == nil ? nil : percent((value.all - base.all) * weeklyScale),
                model: current.model == nil ? nil : percent((value.model - base.model) * modelScale)
            ))
            back -= back > 3 * 86_400 ? 3600 : 900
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
