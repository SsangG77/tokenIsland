import Foundation

/// 다이나믹 아일랜드에 보여 줄 값.
public enum IslandValueMode: String, Codable, Sendable, CaseIterable {
    /// 사용률 %.
    case percent
    /// 초기화까지 남은 시간.
    case remaining
}

/// 다이나믹 아일랜드 양쪽 구성.
public struct IslandConfig: Codable, Hashable, Sendable {
    public var leading: IslandSlot
    public var trailing: IslandSlot
    /// 표시 값. 예전 저장 값에는 없어서 nil일 수 있음.
    public var mode: IslandValueMode?
    /// 꾹 눌러 펼쳤을 때 보일 3칸(왼쪽, 가운데, 오른쪽). 예전 저장 값에는 없어서 nil일 수 있음.
    /// 읽을 때는 `expandedSlots`를 씀.
    public var expanded: [IslandSlot]?

    /// 펼친 화면의 칸 수.
    public static let expandedCount = 3

    public init(leading: IslandSlot, trailing: IslandSlot, mode: IslandValueMode? = nil, expanded: [IslandSlot]? = nil) {
        self.leading = leading
        self.trailing = trailing
        self.mode = mode
        self.expanded = expanded
    }

    /// 펼친 화면 3칸. 저장된 값이 없거나 모자라면 접힌 양쪽과 아직 안 쓴 AI로 채움.
    public var expandedSlots: [IslandSlot] {
        var slots = Array((expanded ?? []).prefix(Self.expandedCount))
        let fallback = defaultExpanded
        while slots.count < Self.expandedCount { slots.append(fallback[slots.count]) }
        return slots
    }

    /// 펼친 화면 한 칸을 바꿈. 나머지 칸은 지금 보이는 값으로 고정함.
    public mutating func setExpanded(_ slot: IslandSlot, at index: Int) {
        guard (0..<Self.expandedCount).contains(index) else { return }
        var slots = expandedSlots
        slots[index] = slot
        expanded = slots
    }

    /// 저장 값이 없을 때의 3칸: 접힌 왼쪽, 접힌 오른쪽, 양쪽에 없는 첫 AI의 대표 한도.
    private var defaultExpanded: [IslandSlot] {
        let used: Set<Provider> = [leading.provider, trailing.provider]
        let third = Provider.shown.first { !used.contains($0) }
            .map { IslandSlot(provider: $0, kind: .session) }
            ?? IslandSlot(provider: leading.provider, kind: leading.provider.kinds.first { $0 != leading.kind } ?? leading.kind)
        return [leading, trailing, third]
    }

    public var valueMode: IslandValueMode { mode ?? .percent }

    /// 한쪽에 보여 줄 값. 쪽별 선택이 없으면 전체 값을 따름.
    public func valueMode(for slot: IslandSlot) -> IslandValueMode { slot.mode ?? valueMode }

    /// 기본값: 왼쪽 Claude 세션, 오른쪽 Claude 주간.
    public static let `default` = IslandConfig(
        leading: IslandSlot(provider: .claude, kind: .session),
        trailing: IslandSlot(provider: .claude, kind: .weekly)
    )
}

/// 사용 기록 한 점. 분석 화면(차트, 히트맵)의 재료.
public struct UsageSample: Codable, Hashable, Sendable {
    public var date: Date
    public var session: Double?
    public var weekly: Double?
    /// 모델별 주간 사용률(Claude Fable). 예전 기록에는 없음.
    public var model: Double?
    /// 추가 한도 사용률. 키는 한도 이름. 예전 기록에는 없음.
    public var extras: [String: Double]?

    public init(date: Date, session: Double?, weekly: Double?, model: Double? = nil, extras: [String: Double]? = nil) {
        self.date = date
        self.session = session
        self.weekly = weekly
        self.model = model
        self.extras = extras
    }
}

/// 앱과 위젯 확장이 같이 읽는 저장소.
/// 최신 스냅샷과 설정은 UserDefaults, 사용 기록은 서비스별 JSON 파일에 둠.
public final class UsageStore: @unchecked Sendable {
    /// 기록을 남기는 최소 간격. 앱이 켜져 있는 동안 갱신 주기(1분)와 같게 둬 갱신마다 기록함.
    public static let historyInterval: TimeInterval = 60
    /// 이 기간보다 오래된 기록은 `thinnedInterval` 간격으로 솎음. 파일이 커져 화면과 위젯이 느려지지 않게 함.
    public static let detailedSpan: TimeInterval = 2 * 86_400
    /// 오래된 기록의 간격.
    public static let thinnedInterval: TimeInterval = 15 * 60
    /// 기록 보관 기간.
    public static let historyRetention: TimeInterval = 90 * 86_400

    private let defaults: UserDefaults
    private let historyDirectory: URL
    private let lock = NSLock()

    private enum Key {
        static let snapshots = "usage.snapshots.v1"
        static let accounts = "accounts.v1"
        static let islandConfig = "island.config.v1"
        static let isPro = "pro.active.v1"
        static let isDeveloperMode = "developer.mode.shared.v1"
    }

    public init(defaults: UserDefaults, historyDirectory: URL) {
        self.defaults = defaults
        self.historyDirectory = historyDirectory
    }

    // MARK: 계정

    /// 저장된 계정 목록. 앱이 쓰고 위젯이 읽음.
    /// 목록이 아직 없으면(예전 버전 값) 스냅샷에서 서비스별 첫 계정을 만들어 돌려줌.
    public func accounts() -> [Account] {
        lock.lock(); defer { lock.unlock() }
        return loadAccounts()
    }

    /// 계정 목록을 저장한 적이 있는지. 없으면 예전 버전에서 올라온 것.
    public var hasAccountList: Bool { defaults.data(forKey: Key.accounts) != nil }

    public func saveAccounts(_ accounts: [Account]) {
        lock.lock(); defer { lock.unlock() }
        if let data = try? Self.encoder.encode(accounts) {
            defaults.set(data, forKey: Key.accounts)
        }
    }

    // MARK: 최신 스냅샷

    /// 계정별 최신 스냅샷. 서비스 순서, 그 안에서는 계정 순서.
    public func snapshots() -> [UsageSnapshot] {
        lock.lock(); defer { lock.unlock() }
        // 숨긴 서비스의 예전 스냅샷은 화면과 위젯에 내보내지 않음.
        let accounts = loadAccounts()
        return sorted(loadSnapshots().filter { Provider.shown.contains($0.provider) }).map { snapshot in
            let account = accounts.find(snapshot.account)
            var labeled = snapshot
            labeled.accountNumber = account.flatMap { accounts.number($0) }
            labeled.customAccountName = account?.customName
            return labeled
        }
    }

    /// 계정별 최신 스냅샷을 바꿔 넣고, 간격이 지났으면 기록에도 추가함.
    /// 더미 값은 `recordsHistory`를 false로 넘겨 기록에 넣지 않음.
    public func save(_ snapshot: UsageSnapshot, recordsHistory: Bool = true) {
        lock.lock(); defer { lock.unlock() }
        var all = loadSnapshots().filter { $0.account != snapshot.account }
        all.append(snapshot)
        all = sorted(all)
        if let data = try? Self.encoder.encode(all) {
            defaults.set(data, forKey: Key.snapshots)
        }
        if recordsHistory {
            appendHistory(snapshot)
        }
    }

    /// 서비스의 첫 계정 스냅샷을 지움.
    public func removeSnapshot(for provider: Provider) {
        removeSnapshot(account: Account.primaryID(provider))
    }

    public func removeSnapshot(account: String) {
        lock.lock(); defer { lock.unlock() }
        let all = loadSnapshots().filter { $0.account != account }
        if let data = try? Self.encoder.encode(all) {
            defaults.set(data, forKey: Key.snapshots)
        }
    }

    // MARK: 다이나믹 아일랜드 설정

    public var islandConfig: IslandConfig {
        get {
            guard let data = defaults.data(forKey: Key.islandConfig),
                  let config = try? Self.decoder.decode(IslandConfig.self, from: data) else { return .default }
            return config
        }
        set {
            if let data = try? Self.encoder.encode(newValue) {
                defaults.set(data, forKey: Key.islandConfig)
            }
        }
    }

    // MARK: 위젯이 같이 보는 상태

    /// Pro 사용 중. 앱이 쓰고 위젯이 읽음 (무료 위젯의 잠금 칸).
    public var isPro: Bool {
        get { defaults.bool(forKey: Key.isPro) }
        set { defaults.set(newValue, forKey: Key.isPro) }
    }

    /// 개발자 모드. 위젯이 더미 기록을 보여 줄지 정할 때 씀.
    public var isDeveloperMode: Bool {
        get { defaults.bool(forKey: Key.isDeveloperMode) }
        set { defaults.set(newValue, forKey: Key.isDeveloperMode) }
    }

    // MARK: 사용 기록

    /// 서비스의 첫 계정 기록.
    public func history(for provider: Provider, since: Date = .distantPast) -> [UsageSample] {
        history(account: Account.primaryID(provider), since: since)
    }

    public func history(account: String, since: Date = .distantPast) -> [UsageSample] {
        lock.lock(); defer { lock.unlock() }
        return loadHistory(account).filter { $0.date >= since }
    }

    public func removeHistory(for provider: Provider) {
        removeHistory(account: Account.primaryID(provider))
    }

    public func removeHistory(account: String) {
        lock.lock(); defer { lock.unlock() }
        try? FileManager.default.removeItem(at: historyURL(account))
    }

    // MARK: 내부

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return decoder
    }()

    private static func order(_ provider: Provider) -> Int {
        Provider.shown.firstIndex(of: provider) ?? Provider.shown.count
    }

    private func loadSnapshots() -> [UsageSnapshot] {
        guard let data = defaults.data(forKey: Key.snapshots),
              let all = try? Self.decoder.decode([UsageSnapshot].self, from: data) else { return [] }
        return all
    }

    private func loadAccounts() -> [Account] {
        if let data = defaults.data(forKey: Key.accounts),
           let all = try? Self.decoder.decode([Account].self, from: data) {
            return all.filter { Provider.shown.contains($0.provider) }
        }
        var seen = Set<String>()
        return sorted(loadSnapshots().filter { Provider.shown.contains($0.provider) }).compactMap { snapshot in
            guard seen.insert(snapshot.account).inserted else { return nil }
            return Account(id: snapshot.account, provider: snapshot.provider, name: L("계정 \(seen.count)"))
        }
    }

    /// 서비스 순서, 그 안에서는 계정 목록 순서. 목록에 없는 계정은 뒤로.
    private func sorted(_ snapshots: [UsageSnapshot]) -> [UsageSnapshot] {
        var position: [String: Int] = [:]
        if let data = defaults.data(forKey: Key.accounts),
           let all = try? Self.decoder.decode([Account].self, from: data) {
            for (index, account) in all.enumerated() { position[account.id] = index }
        }
        return snapshots.enumerated().sorted { a, b in
            let pa = Self.order(a.element.provider), pb = Self.order(b.element.provider)
            if pa != pb { return pa < pb }
            let ia = position[a.element.account] ?? Int.max, ib = position[b.element.account] ?? Int.max
            if ia != ib { return ia < ib }
            return a.offset < b.offset
        }.map(\.element)
    }

    /// 기록 파일. 첫 계정은 예전 파일 이름(`usage-history-claude.json`)과 같음.
    private func historyURL(_ account: String) -> URL {
        let safe = account.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        return historyDirectory.appendingPathComponent("usage-history-\(safe).json")
    }

    private func loadHistory(_ account: String) -> [UsageSample] {
        guard let data = try? Data(contentsOf: historyURL(account)),
              let samples = try? Self.decoder.decode([UsageSample].self, from: data) else { return [] }
        return samples
    }

    private func appendHistory(_ snapshot: UsageSnapshot) {
        var samples = loadHistory(snapshot.account)
        if let last = samples.last, snapshot.fetchedAt.timeIntervalSince(last.date) < Self.historyInterval {
            return
        }
        samples.append(UsageSample(
            date: snapshot.fetchedAt,
            session: snapshot.session?.usedFraction,
            weekly: snapshot.weekly?.usedFraction,
            model: snapshot.model?.usedFraction,
            extras: Self.extraValues(snapshot)
        ))
        let cutoff = snapshot.fetchedAt.addingTimeInterval(-Self.historyRetention)
        samples.removeAll { $0.date < cutoff }
        samples = Self.thinned(samples, before: snapshot.fetchedAt.addingTimeInterval(-Self.detailedSpan))
        guard let data = try? Self.encoder.encode(samples) else { return }
        try? FileManager.default.createDirectory(at: historyDirectory, withIntermediateDirectories: true)
        try? data.write(to: historyURL(snapshot.account), options: .atomic)
    }

    /// `limit`보다 오래된 기록을 `thinnedInterval` 간격으로 솎음. 최근 기록은 그대로 둠.
    /// 솎을 때 구간 안 세션 최고치는 남김(한도 도달 횟수, 최고치 그래프가 바뀌지 않게).
    static func thinned(_ samples: [UsageSample], before limit: Date) -> [UsageSample] {
        var result: [UsageSample] = []
        result.reserveCapacity(samples.count)
        var keptAt: Date?
        for sample in samples {
            guard sample.date < limit else {
                result.append(sample)
                continue
            }
            if let kept = keptAt, sample.date.timeIntervalSince(kept) < thinnedInterval, var last = result.popLast() {
                // 같은 칸: 세션 최고치를 유지하고 나머지는 최신 값으로.
                let peak = max(last.session ?? 0, sample.session ?? 0)
                last = sample
                if last.session != nil || peak > 0 { last.session = peak }
                last.date = kept
                result.append(last)
            } else {
                keptAt = sample.date
                result.append(sample)
            }
        }
        return result
    }

    /// 추가 한도의 사용률. 없으면 nil.
    static func extraValues(_ snapshot: UsageSnapshot) -> [String: Double]? {
        guard let extras = snapshot.extras, !extras.isEmpty else { return nil }
        var result: [String: Double] = [:]
        for extra in extras { result[extra.name] = extra.window.usedFraction }
        return result
    }
}
