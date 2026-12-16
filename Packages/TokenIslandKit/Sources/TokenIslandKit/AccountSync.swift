import Foundation

/// iCloud에 올리는 계정 한 줄. 이름표만 담고 로그인 값은 담지 않음.
/// 서비스는 문자열로 둠. 새 버전에서 추가한 서비스가 있어도 예전 버전이 목록을 읽고 그대로 보존함.
public struct CloudAccount: Codable, Hashable, Sendable {
    public var id: String
    public var provider: String
    public var name: String

    public init(id: String, provider: String, name: String) {
        self.id = id
        self.provider = provider
        self.name = name
    }

    public init(_ account: Account) {
        self.init(id: account.id, provider: account.provider.rawValue, name: account.name)
    }

    /// 이 버전이 아는 서비스면 계정으로 바꿈.
    public var account: Account? {
        guard let provider = Provider(rawValue: provider) else { return nil }
        return Account(id: id, provider: provider, name: name)
    }
}

/// iCloud에 올리는 계정 목록.
public struct CloudAccounts: Codable, Equatable, Sendable {
    /// 어느 기기에서든 로그인한 계정.
    public var accounts: [CloudAccount]
    /// 사용자가 연결을 해제하거나 목록에서 지운 계정 ID.
    /// 로그인하지 않은 기기에서는 이 계정을 보여 주지 않음. 아직 로그인한 기기는 그대로 씀.
    public var removed: [String]

    public init(accounts: [CloudAccount] = [], removed: [String] = []) {
        self.accounts = accounts
        self.removed = removed
    }

    /// 순서를 빼고 내용이 같은지.
    public func hasSameContent(as other: CloudAccounts) -> Bool {
        Set(accounts) == Set(other.accounts) && Set(removed) == Set(other.removed)
    }
}

/// 기기의 계정 목록과 iCloud 목록을 맞춤.
/// 로그인 값(쿠키, 토큰)은 기기마다 따로 두므로, 다른 기기에서 온 계정은 "로그인 필요"로만 보여 줌.
public enum AccountSync {
    public struct Merge: Equatable, Sendable {
        /// 이 기기에 로그인한 계정. iCloud의 이름을 따름.
        public var local: [Account]
        /// 다른 기기에서 연결한 계정. 이 기기에서는 로그인이 필요함.
        public var pending: [Account]
        /// iCloud에 둘 목록.
        public var cloud: CloudAccounts
        /// `cloud`가 받은 값과 달라 다시 올려야 함.
        public var needsPush: Bool
    }

    /// iCloud에서 받은 목록을 기기 목록에 합침. 이름은 iCloud 값을 따름.
    public static func merge(local: [Account], cloud: CloudAccounts?) -> Merge {
        guard let cloud else {
            let fresh = CloudAccounts(accounts: local.map(CloudAccount.init))
            return Merge(local: local, pending: [], cloud: fresh, needsPush: !local.isEmpty)
        }
        var names: [String: String] = [:]
        for item in cloud.accounts { names[item.id] = item.name }
        let renamed = local.map { account -> Account in
            var account = account
            if let name = names[account.id], Account.cleanName(name) != nil { account.name = name }
            return account
        }
        let merged = upsert(renamed, into: cloud)
        return Merge(
            local: renamed,
            pending: pending(local: renamed, cloud: merged),
            cloud: merged,
            needsPush: !merged.hasSameContent(as: cloud)
        )
    }

    /// 기기에서 바꾼 내용(연결, 이름 변경, 해제)을 iCloud 목록에 반영함. 이름은 기기 값을 따름.
    /// - Parameters:
    ///   - removed: 연결을 해제하거나 목록에서 지운 계정 ID.
    ///   - restored: 새로 로그인한 계정 ID. 지운 표시를 없앰.
    public static func write(local: [Account], cloud: CloudAccounts?, removed: [String] = [], restored: [String] = []) -> CloudAccounts {
        var next = cloud ?? CloudAccounts()
        next.removed.removeAll { restored.contains($0) }
        for id in removed where !next.removed.contains(id) { next.removed.append(id) }
        next.accounts.removeAll { removed.contains($0.id) }
        return upsert(local, into: next)
    }

    /// 이 기기에서 로그인이 필요한 계정. 지운 표시가 있거나 모르는 서비스면 뺌.
    public static func pending(local: [Account], cloud: CloudAccounts?) -> [Account] {
        guard let cloud else { return [] }
        let localIDs = Set(local.map(\.id))
        let removed = Set(cloud.removed)
        var seen = Set<String>()
        let list = cloud.accounts.compactMap { item -> Account? in
            guard !localIDs.contains(item.id), !removed.contains(item.id), seen.insert(item.id).inserted else { return nil }
            guard let account = item.account, Provider.shown.contains(account.provider) else { return nil }
            return account
        }
        return Provider.shown.flatMap { list.of($0) }
    }

    /// 기기 계정을 목록에 넣거나 이름을 바꿈. 목록에만 있는 계정은 그대로 둠.
    private static func upsert(_ local: [Account], into cloud: CloudAccounts) -> CloudAccounts {
        var next = cloud
        for account in local {
            let item = CloudAccount(account)
            if let index = next.accounts.firstIndex(where: { $0.id == account.id }) {
                next.accounts[index] = item
            } else {
                next.accounts.append(item)
            }
        }
        return next
    }
}
