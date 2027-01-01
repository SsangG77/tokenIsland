import Foundation

/// 지원하는 AI 서비스. 화면에 보이는 것과 순서는 `shown`이 정함.
public enum Provider: String, Codable, CaseIterable, Sendable, Identifiable {
    case claude, chatgpt, gemini, perplexity, grok, copilot, elevenlabs, manus, cursor, t3chat

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .claude: "Claude"
        case .chatgpt: "Codex"
        case .gemini: "Gemini"
        case .perplexity: "Perplexity"
        case .grok: "Grok"
        case .copilot: "Copilot"
        case .elevenlabs: "ElevenLabs"
        case .manus: "Manus"
        case .cursor: "Cursor"
        case .t3chat: "T3 Chat"
        }
    }

    /// 다이나믹 아일랜드에 쓰는 한 글자 표시.
    public var initial: String {
        switch self {
        case .claude: "C"
        case .chatgpt: "O"
        case .gemini: "G"
        case .perplexity: "P"
        case .grok: "X"
        case .copilot: "H"
        case .elevenlabs: "E"
        case .manus: "M"
        case .cursor: "R"
        case .t3chat: "T"
        }
    }

    /// 화면에 보여 주는 서비스와 순서. 나머지는 코드만 남기고 숨김.
    /// `.chatgpt`는 Codex 한도를 뜻함 (ChatGPT 계정으로 로그인).
    public static let shown: [Provider] = [.claude, .gemini, .chatgpt, .grok, .cursor]

    /// 연결 전 예시 화면에 쓰는 서비스.
    public static let sampleSet: [Provider] = [.claude, .gemini, .chatgpt]

    /// 이 서비스가 주는 한도 창. 첫 번째가 대표 한도.
    public var kinds: [LimitKind] {
        switch self {
        case .claude: [.session, .weekly, .model]
        case .chatgpt, .gemini, .copilot, .manus, .t3chat: [.session, .weekly]
        case .perplexity, .grok, .elevenlabs, .cursor: [.session]
        }
    }

    /// 한도 창의 화면 이름. 예: "5시간 세션".
    public func title(_ kind: LimitKind) -> String {
        switch (self, kind) {
        case (.claude, .model): L("주간 Fable")
        case (_, .model): L("모델별 한도")
        case (.claude, .session), (.chatgpt, .session), (.gemini, .session): L("5시간 세션")
        case (.claude, .weekly), (.chatgpt, .weekly), (.gemini, .weekly): L("주간 한도")
        case (.perplexity, _): L("월 크레딧")
        case (.grok, _): L("사용 한도")
        case (.copilot, .session): L("프리미엄 요청")
        case (.copilot, .weekly): L("채팅")
        case (.elevenlabs, _): L("월 글자 수")
        case (.manus, .session): L("월 크레딧")
        case (.manus, .weekly): L("일일 충전")
        case (.cursor, _): L("월 플랜 사용량")
        case (.t3chat, .session): L("4시간 한도")
        case (.t3chat, .weekly): L("월 한도")
        }
    }

    /// 한도 창의 짧은 표시. 다이나믹 아일랜드와 위젯에 씀.
    public func tag(_ kind: LimitKind) -> String {
        switch (self, kind) {
        case (.claude, .model): "Fable"
        case (_, .model): L("모델")
        case (.claude, .session), (.chatgpt, .session), (.gemini, .session): "5h"
        case (.claude, .weekly), (.chatgpt, .weekly), (.gemini, .weekly): "7d"
        case (.perplexity, _), (.elevenlabs, _), (.cursor, _): L("월")
        case (.grok, _): L("한도")
        case (.copilot, .session): L("월")
        case (.copilot, .weekly): L("채팅")
        case (.manus, .session): L("월")
        case (.manus, .weekly): L("일")
        case (.t3chat, .session): "4h"
        case (.t3chat, .weekly): L("월")
        }
    }

    /// 한도 창의 기본 길이(초). 응답에 길이가 있으면 그 값이 먼저임.
    public func length(_ kind: LimitKind) -> TimeInterval {
        switch (self, kind) {
        case (_, .model): 7 * 86_400
        case (.claude, .session), (.chatgpt, .session), (.gemini, .session): 5 * 3600
        case (.claude, .weekly), (.chatgpt, .weekly), (.gemini, .weekly): 7 * 86_400
        case (.grok, _): 7 * 86_400
        case (.manus, .weekly): 86_400
        case (.t3chat, .session): 4 * 3600
        case (.perplexity, _), (.elevenlabs, _), (.cursor, _), (.copilot, _), (.manus, .session), (.t3chat, .weekly): 30 * 86_400
        }
    }
}

/// 한도 자리. 서비스마다 뜻이 다름. 이름과 길이는 `Provider.title`, `Provider.length` 참고.
/// Claude 기준으로 session은 5시간 창, weekly는 7일 창, model은 모델별 주간 창(Fable).
public enum LimitKind: String, Codable, CaseIterable, Sendable {
    case session, weekly, model
}

/// 한 한도 창의 현재 상태.
public struct LimitWindow: Codable, Hashable, Sendable {
    /// 사용률. 0.0 ~ 1.0.
    public var usedFraction: Double
    /// 한도가 초기화되는 시각. 서비스가 주지 않으면 nil.
    public var resetsAt: Date?
    /// 한도 창 길이(초). 서비스가 주지 않으면 nil.
    public var length: TimeInterval?

    public init(usedFraction: Double, resetsAt: Date?, length: TimeInterval? = nil) {
        self.usedFraction = min(max(usedFraction.isFinite ? usedFraction : 0, 0), 1)
        self.resetsAt = resetsAt
        self.length = length
    }

    public var usedPercent: Int { Int((usedFraction * 100).rounded()) }
}

extension LimitWindow {
    /// 초기화 시각이 지났는지.
    public func hasReset(at now: Date) -> Bool {
        guard let resetsAt else { return false }
        return resetsAt <= now
    }

    /// 초기화 시각이 지났으면 사용률 0으로 본 값. 초기화 시각은 그대로 둠(지난 시각 = 초기화 완료).
    /// 앱이 다시 조회하기 전에도 위젯, Live Activity가 초기화를 바로 보여 주게 함.
    public func resolved(at now: Date) -> LimitWindow {
        guard hasReset(at: now) else { return self }
        return LimitWindow(usedFraction: 0, resetsAt: resetsAt, length: length)
    }
}

/// 기본 두 창 외의 추가 한도. 예: Claude 주간 Opus.
public struct ExtraWindow: Codable, Hashable, Sendable {
    public var name: String
    public var window: LimitWindow

    public init(name: String, window: LimitWindow) {
        self.name = name
        self.window = window
    }
}

/// 서비스에 로그인한 계정 하나. 같은 서비스에 여러 개 둘 수 있음.
public struct Account: Codable, Hashable, Sendable, Identifiable {
    /// 계정 ID. 서비스의 첫 계정은 서비스 이름(`provider.rawValue`), 그 뒤는 UUID.
    /// 첫 계정 ID가 서비스 이름이라 예전(계정 구분 전) 저장 값을 그대로 씀.
    public var id: String
    public var provider: Provider
    /// 사용자가 붙인 이름. 예: "회사".
    public var name: String

    public init(id: String, provider: Provider, name: String) {
        self.id = id
        self.provider = provider
        self.name = name
    }

    /// 이름 최대 길이. 아일랜드와 위젯 공간에 맞춤.
    public static let nameLimit = 12

    /// 서비스의 첫 계정 ID.
    public static func primaryID(_ provider: Provider) -> String { provider.rawValue }

    /// 서비스의 첫 계정. 예전 저장 값과 더미 값에 씀.
    public static func primary(_ provider: Provider) -> Account {
        Account(id: primaryID(provider), provider: provider, name: L("계정 1"))
    }

    /// 언어별 기본 계정 이름의 앞부분. 기기 언어를 바꿔도 "계정 2"를 "2"로 표시하기 위함.
    /// 언어를 추가하면 여기에도 추가.
    private static let defaultNamePrefixes = ["계정 ", "Account ", "アカウント ", "账号 ", "帳號 ", "Cuenta ", "Konto ", "Compte "]

    /// 아일랜드에 쓰는 한 글자 표시. 이름 첫 글자. 기본 이름은 번호.
    public var initial: String {
        if let last = defaultNumber?.last { return String(last) }
        return name.trimmingCharacters(in: .whitespaces).first.map { String($0) } ?? "1"
    }

    /// 사용자가 정한 이름. 비었거나 기본 이름("계정 1")이면 nil.
    /// 위젯, 아일랜드의 AI 아이콘 옆에 씀. nil이면 AI 이름을 대신 씀 (상진 2027-01-01).
    public var customName: String? {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty || defaultNumber != nil ? nil : trimmed
    }

    /// 기본 이름("계정 2")의 번호 부분. 기본 이름이 아니면 nil.
    private var defaultNumber: Substring? {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        for prefix in Self.defaultNamePrefixes where trimmed.hasPrefix(prefix) {
            let number = trimmed.dropFirst(prefix.count)
            if !number.isEmpty, number.allSatisfy(\.isNumber) { return number }
        }
        return nil
    }

    /// 입력한 이름을 다듬음. 비어 있으면 nil.
    public static func cleanName(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return String(trimmed.prefix(nameLimit))
    }
}

extension Array where Element == Account {
    /// 서비스의 계정들. 추가한 순서.
    public func of(_ provider: Provider) -> [Account] { filter { $0.provider == provider } }

    public func find(_ id: String) -> Account? { first { $0.id == id } }

    /// 화면에 쓰는 이름. 계정이 하나인 서비스는 서비스 이름만, 여러 개면 "Claude (회사)".
    public func label(_ account: Account) -> String {
        of(account.provider).count > 1 ? "\(account.provider.displayName) (\(account.name))" : account.provider.displayName
    }

    /// 같은 서비스에 계정이 여러 개일 때만 계정 이름. 아니면 nil.
    public func shortName(_ account: Account) -> String? {
        of(account.provider).count > 1 ? account.name : nil
    }

    /// 같은 서비스에 계정이 여러 개일 때만 계정 번호(추가한 순서, 1부터). 아니면 nil.
    /// AI 아이콘 오른쪽 아래에 보여 줌 (상진 2027-01-01).
    public func number(_ account: Account) -> Int? {
        let same = of(account.provider)
        guard same.count > 1 else { return nil }
        return same.firstIndex { $0.id == account.id }.map { $0 + 1 }
    }

    /// 새 계정의 기본 이름. 예: "계정 2".
    public func nextName(_ provider: Provider) -> String {
        let used = Set(of(provider).map(\.name))
        var number = of(provider).count + 1
        while used.contains(L("계정 \(number)")) { number += 1 }
        return L("계정 \(number)")
    }

    /// 아일랜드 한쪽이 가리키는 계정. 지정이 없거나 지워졌으면 그 서비스의 첫 계정.
    public func resolve(_ slot: IslandSlot) -> Account? {
        if let id = slot.accountID, let account = find(id), account.provider == slot.provider { return account }
        return of(slot.provider).first
    }
}

/// 한 서비스 계정의 사용량 스냅샷.
public struct UsageSnapshot: Codable, Hashable, Sendable {
    public var provider: Provider
    /// 계정 ID. 예전 저장 값에는 없고, 없으면 서비스의 첫 계정.
    public var accountID: String?
    /// 계정 이름. 같은 서비스에 계정이 여러 개일 때만 앱이 넣음. 위젯도 이 값으로 구분함.
    public var accountName: String?
    /// 계정 번호(1부터). 같은 서비스에 계정이 여러 개일 때만 있음.
    /// 저장소가 읽을 때 계정 목록을 보고 넣으므로 저장된 값은 쓰지 않음.
    public var accountNumber: Int?
    /// 사용자가 정한 계정 이름. 계정 번호처럼 저장소가 읽을 때 넣음.
    public var customAccountName: String?
    public var plan: String?
    public var session: LimitWindow?
    public var weekly: LimitWindow?
    public var fetchedAt: Date
    /// 추가 한도. 없으면 nil.
    public var extras: [ExtraWindow]?
    /// 모델별 주간 한도. 예: Claude Fable. 요금제에 없으면 nil.
    public var model: LimitWindow?
    /// 모델별 한도의 모델 이름(서비스가 준 값). 예: "Fable".
    public var modelName: String?

    public init(provider: Provider, plan: String? = nil, session: LimitWindow?, weekly: LimitWindow?, fetchedAt: Date, extras: [ExtraWindow]? = nil, model: LimitWindow? = nil, modelName: String? = nil) {
        self.provider = provider
        self.plan = plan
        self.session = session
        self.weekly = weekly
        self.fetchedAt = fetchedAt
        self.extras = extras
        self.model = model
        self.modelName = modelName
    }

    /// 이 값이 속한 계정 ID.
    public var account: String { accountID ?? Account.primaryID(provider) }

    /// 초기화 시각이 지난 한도를 0으로 본 값. 화면 표시용이며 저장하지 않음.
    public func resolved(at now: Date) -> UsageSnapshot {
        var copy = self
        copy.session = session?.resolved(at: now)
        copy.weekly = weekly?.resolved(at: now)
        copy.model = model?.resolved(at: now)
        copy.extras = extras?.map { ExtraWindow(name: $0.name, window: $0.window.resolved(at: now)) }
        return copy
    }

    /// 모든 한도의 초기화 시각.
    public var resetDates: [Date] {
        ([session, weekly, model] + (extras ?? []).map { $0.window }).compactMap { $0?.resetsAt }
    }

    /// 화면에 쓰는 이름. 계정이 여러 개인 서비스는 "Claude (회사)", 아니면 서비스 이름.
    public var displayName: String {
        guard let name = accountName, !name.isEmpty else { return provider.displayName }
        return "\(provider.displayName) (\(name))"
    }

    /// AI 아이콘 옆에 쓰는 이름. 계정 이름만 쓰고, 이름이 없을 때만 AI 이름.
    public var iconSideName: String { customAccountName ?? provider.displayName }

    public func window(_ kind: LimitKind) -> LimitWindow? {
        switch kind {
        case .session: session
        case .weekly: weekly
        case .model: model
        }
    }

    /// 한도 창 길이(초). 응답 값이 없으면 서비스 기본값.
    public func length(_ kind: LimitKind) -> TimeInterval {
        if let length = window(kind)?.length, length > 0 { return length }
        return provider.length(kind)
    }

    /// 응답의 창 길이로 이름을 정하는 서비스. 요금제마다 창 길이가 다름.
    private var namesByLength: Bool {
        switch provider {
        case .chatgpt, .grok: true
        default: false
        }
    }

    /// 한도 창의 화면 이름. 응답에 창 길이가 있으면 그 길이로 만듦. 예: "5시간 한도".
    public func title(_ kind: LimitKind) -> String {
        if kind == .model, let name = modelName, !name.isEmpty { return L("주간 \(name)") }
        if namesByLength, let length = window(kind)?.length, let name = LimitSpan.title(length) { return name }
        return provider.title(kind)
    }

    /// 한도 창의 짧은 표시. 응답에 창 길이가 있으면 그 길이로 만듦. 예: "5h".
    public func tag(_ kind: LimitKind) -> String {
        if kind == .model, let name = modelName, !name.isEmpty { return name }
        if namesByLength, let length = window(kind)?.length, let name = LimitSpan.tag(length) { return name }
        return provider.tag(kind)
    }
}

/// 한도 창 길이(초)를 화면 이름으로 바꿈.
public enum LimitSpan {
    public static func title(_ length: TimeInterval) -> String? {
        guard length.isFinite, length >= 60 else { return nil }
        if length < 3600 { return L("\(Int((length / 60).rounded()))분 한도") }
        if length < 86_400 { return L("\(Int((length / 3600).rounded()))시간 한도") }
        let days = Int((length / 86_400).rounded())
        if days == 1 { return L("일일 한도") }
        if days == 7 { return L("주간 한도") }
        if days >= 28 && days <= 31 { return L("월 한도") }
        return L("\(days)일 한도")
    }

    public static func tag(_ length: TimeInterval) -> String? {
        guard length.isFinite, length >= 60 else { return nil }
        if length < 3600 { return "\(Int((length / 60).rounded()))m" }
        if length < 86_400 { return "\(Int((length / 3600).rounded()))h" }
        let days = Int((length / 86_400).rounded())
        if days >= 28 && days <= 31 { return L("월") }
        return "\(days)d"
    }
}

/// 다이나믹 아일랜드 한쪽에 무엇을 보여 줄지. 양쪽이 같은 서비스여도 됨.
public struct IslandSlot: Codable, Hashable, Sendable {
    public var provider: Provider
    public var kind: LimitKind
    /// 이 쪽에 보여 줄 값(사용률 또는 남은 시간). nil이면 `IslandConfig.valueMode`를 따름.
    public var mode: IslandValueMode?
    /// 보여 줄 계정. nil이면 그 서비스의 첫 계정.
    public var accountID: String?

    public init(provider: Provider, kind: LimitKind, mode: IslandValueMode? = nil, accountID: String? = nil) {
        self.provider = provider
        self.kind = kind
        self.mode = mode
        self.accountID = accountID
    }
}

extension Array where Element == UsageSnapshot {
    /// 초기화 시각이 지난 한도를 0으로 본 값들.
    public func resolved(at now: Date) -> [UsageSnapshot] {
        map { $0.resolved(at: now) }
    }

    /// `now` 뒤 `within` 안에 오는 초기화 시각. 겹치지 않게 정렬함. 위젯 타임라인 항목 시각에 씀.
    public func upcomingResets(after now: Date, within: TimeInterval) -> [Date] {
        let end = now.addingTimeInterval(within)
        return Set(flatMap { $0.resetDates }.filter { $0 > now && $0 <= end }).sorted()
    }
}
