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

    public init(leading: IslandSlot, trailing: IslandSlot, mode: IslandValueMode? = nil) {
        self.leading = leading
        self.trailing = trailing
        self.mode = mode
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

    public init(date: Date, session: Double?, weekly: Double?, model: Double? = nil) {
        self.date = date
        self.session = session
        self.weekly = weekly
        self.model = model
    }
}

/// 앱과 위젯 확장이 같이 읽는 저장소.
/// 최신 스냅샷과 설정은 UserDefaults, 사용 기록은 서비스별 JSON 파일에 둠.
public final class UsageStore: @unchecked Sendable {
    /// 기록을 남기는 최소 간격.
    public static let historyInterval: TimeInterval = 15 * 60
    /// 기록 보관 기간.
    public static let historyRetention: TimeInterval = 90 * 86_400

    private let defaults: UserDefaults
    private let historyDirectory: URL
    private let lock = NSLock()

    private enum Key {
        static let snapshots = "usage.snapshots.v1"
        static let islandConfig = "island.config.v1"
        static let isPro = "pro.active.v1"
        static let isDeveloperMode = "developer.mode.shared.v1"
    }

    public init(defaults: UserDefaults, historyDirectory: URL) {
        self.defaults = defaults
        self.historyDirectory = historyDirectory
    }

    // MARK: 최신 스냅샷

    public func snapshots() -> [UsageSnapshot] {
        lock.lock(); defer { lock.unlock() }
        // 숨긴 서비스의 예전 스냅샷은 화면과 위젯에 내보내지 않음.
        return loadSnapshots().filter { Provider.shown.contains($0.provider) }
    }

    /// 서비스별 최신 스냅샷을 바꿔 넣고, 간격이 지났으면 기록에도 추가함.
    /// 더미 값은 `recordsHistory`를 false로 넘겨 기록에 넣지 않음.
    public func save(_ snapshot: UsageSnapshot, recordsHistory: Bool = true) {
        lock.lock(); defer { lock.unlock() }
        var all = loadSnapshots().filter { $0.provider != snapshot.provider }
        all.append(snapshot)
        all.sort { Self.order($0.provider) < Self.order($1.provider) }
        if let data = try? Self.encoder.encode(all) {
            defaults.set(data, forKey: Key.snapshots)
        }
        if recordsHistory {
            appendHistory(snapshot)
        }
    }

    public func removeSnapshot(for provider: Provider) {
        lock.lock(); defer { lock.unlock() }
        let all = loadSnapshots().filter { $0.provider != provider }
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

    public func history(for provider: Provider, since: Date = .distantPast) -> [UsageSample] {
        lock.lock(); defer { lock.unlock() }
        return loadHistory(provider).filter { $0.date >= since }
    }

    public func removeHistory(for provider: Provider) {
        lock.lock(); defer { lock.unlock() }
        try? FileManager.default.removeItem(at: historyURL(provider))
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

    private func historyURL(_ provider: Provider) -> URL {
        historyDirectory.appendingPathComponent("usage-history-\(provider.rawValue).json")
    }

    private func loadHistory(_ provider: Provider) -> [UsageSample] {
        guard let data = try? Data(contentsOf: historyURL(provider)),
              let samples = try? Self.decoder.decode([UsageSample].self, from: data) else { return [] }
        return samples
    }

    private func appendHistory(_ snapshot: UsageSnapshot) {
        var samples = loadHistory(snapshot.provider)
        if let last = samples.last, snapshot.fetchedAt.timeIntervalSince(last.date) < Self.historyInterval {
            return
        }
        samples.append(UsageSample(
            date: snapshot.fetchedAt,
            session: snapshot.session?.usedFraction,
            weekly: snapshot.weekly?.usedFraction,
            model: snapshot.model?.usedFraction
        ))
        let cutoff = snapshot.fetchedAt.addingTimeInterval(-Self.historyRetention)
        samples.removeAll { $0.date < cutoff }
        guard let data = try? Self.encoder.encode(samples) else { return }
        try? FileManager.default.createDirectory(at: historyDirectory, withIntermediateDirectories: true)
        try? data.write(to: historyURL(snapshot.provider), options: .atomic)
    }
}
