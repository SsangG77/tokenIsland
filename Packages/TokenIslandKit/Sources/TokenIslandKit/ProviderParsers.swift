import Foundation

/// 서비스별 사용량 응답 해석. 전부 공개 문서가 없는 형식이라 관대하게 읽음.
/// 가정한 형식은 docs/data-sources.md 참고. 실제 계정 응답으로 확인 필요.
enum JSONRead {
    static func object(_ data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    static func dict(_ value: Any?) -> [String: Any]? {
        value as? [String: Any]
    }

    /// 숫자. Bool은 숫자로 보지 않음.
    static func number(_ value: Any?) -> Double? {
        if let n = value as? NSNumber {
            if CFGetTypeID(n) == CFBooleanGetTypeID() { return nil }
            let d = n.doubleValue
            return d.isFinite ? d : nil
        }
        if let s = value as? String, let d = Double(s.trimmingCharacters(in: .whitespaces)), d.isFinite { return d }
        return nil
    }

    static func string(_ value: Any?) -> String? {
        guard let s = value as? String else { return nil }
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// 유닉스 시각. 초와 밀리초를 모두 읽음.
    static func unixDate(_ value: Any?) -> Date? {
        guard let raw = number(value), raw > 0 else { return nil }
        return Date(timeIntervalSince1970: raw > 100_000_000_000 ? raw / 1000 : raw)
    }

    /// ISO 8601 시각 또는 "YYYY-MM-DD" 날짜.
    static func isoDate(_ value: Any?) -> Date? {
        guard let s = string(value) else { return nil }
        if let date = ClaudeUsageParser.parseDate(s) { return date }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: String(s.prefix(10)))
    }

    /// 사용량 / 한도. 한도가 0 이하면 nil.
    static func fraction(used: Double, limit: Double) -> Double? {
        guard limit > 0 else { return nil }
        return min(max(used / limit, 0), 1)
    }

    /// 플랜 이름 표기. "pro_plus" -> "Pro Plus".
    static func planName(_ value: Any?) -> String? {
        guard let s = string(value) else { return nil }
        let words = s.replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "-", with: " ")
            .split(separator: " ")
            .map { $0.prefix(1).uppercased() + String($0.dropFirst()) }
        return words.isEmpty ? nil : words.joined(separator: " ")
    }
}

/// ChatGPT. `GET chatgpt.com/backend-api/wham/usage` (Codex 한도).
/// 가정한 형식:
/// `{"plan_type":"plus","rate_limit":{"primary_window":{"used_percent":12,"limit_window_seconds":18000,"reset_at":1764500000},"secondary_window":{...}}}`
public enum ChatGPTUsageParser {
    /// `GET chatgpt.com/api/auth/session` 응답에서 접근 토큰을 꺼냄.
    public static func accessToken(_ data: Data) -> String? {
        guard let root = JSONRead.object(data), let token = JSONRead.string(root["accessToken"]) else { return nil }
        return token.rangeOfCharacter(from: .whitespacesAndNewlines.union(.controlCharacters)) == nil ? token : nil
    }

    public static func parseUsage(_ data: Data, now: Date = Date()) throws -> UsageSnapshot {
        guard let root = JSONRead.object(data) else { throw UsageError.unexpectedResponse }
        guard let limits = JSONRead.dict(root["rate_limit"]) else { throw UsageError.noQuota }
        var session: LimitWindow?
        var weekly: LimitWindow?
        for key in ["primary_window", "secondary_window"] {
            guard let item = window(limits[key], now: now) else { continue }
            // 하루보다 긴 창은 주간 자리에 둠.
            if (item.length ?? 0) > 86_400 || session != nil {
                if weekly == nil { weekly = item }
            } else {
                session = item
            }
        }
        guard session != nil || weekly != nil else { throw UsageError.noQuota }

        // 모델별 한도와 코드 리뷰 한도. 응답에 있을 때만 추가함.
        var extras: [ExtraWindow] = []
        for entry in root["additional_rate_limits"] as? [Any] ?? [] {
            guard let item = JSONRead.dict(entry), let rate = JSONRead.dict(item["rate_limit"]) else { continue }
            let name = JSONRead.string(item["limit_name"]) ?? JSONRead.string(item["metered_feature"]) ?? L("추가 한도")
            for key in ["primary_window", "secondary_window"] {
                guard let extra = window(rate[key], now: now) else { continue }
                let span = extra.length.flatMap { LimitSpan.title($0) } ?? (key == "primary_window" ? L("한도") : L("두 번째 한도"))
                extras.append(ExtraWindow(name: "\(name) \(span)", window: extra))
            }
        }
        if let review = JSONRead.dict(root["code_review_rate_limit"]),
           let extra = window(review["primary_window"], now: now) {
            extras.append(ExtraWindow(name: L("코드 리뷰"), window: extra))
        }
        return UsageSnapshot(
            provider: .chatgpt, plan: JSONRead.planName(root["plan_type"]),
            session: session, weekly: weekly, fetchedAt: now, extras: extras.isEmpty ? nil : extras
        )
    }

    static func window(_ value: Any?, now: Date) -> LimitWindow? {
        guard let dict = JSONRead.dict(value), let percent = JSONRead.number(dict["used_percent"]) else { return nil }
        var reset = JSONRead.unixDate(dict["reset_at"]) ?? JSONRead.unixDate(dict["resets_at"])
        if reset == nil, let after = JSONRead.number(dict["reset_after_seconds"]), after > 0 {
            reset = now.addingTimeInterval(after)
        }
        return LimitWindow(usedFraction: percent / 100, resetsAt: reset, length: JSONRead.number(dict["limit_window_seconds"]))
    }
}

/// Gemini 앱. `gemini.google.com` 사용량 화면의 조회.
/// 가정한 형식: `)]}'` 접두사 뒤에 `[{"data":{"viewer":{"rpcs":{"getUsageInfo":{"pools":[{"poolType":"GXU_FIVE_HOURLY","percentageUsed":0.12,"gxu":{"windowRefreshesAt":"2026-12-01T05:00:00Z"}}]}}}}}]`
public enum GeminiUsageParser {
    public static func parseUsage(_ data: Data, now: Date = Date()) throws -> UsageSnapshot {
        guard var text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) else {
            throw UsageError.unexpectedResponse
        }
        // 로그인 화면(HTML)이 오면 세션 만료로 봄.
        if text.hasPrefix("<") { throw UsageError.notSignedIn }
        if text.hasPrefix(")]}'") { text = String(text.dropFirst(4)) }
        guard let results = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [Any] else {
            throw UsageError.unexpectedResponse
        }
        let payloads = results.compactMap { JSONRead.dict(JSONRead.dict($0)?["data"]) }
        guard let payload = payloads.first(where: { $0["viewer"] != nil }) else { throw UsageError.unexpectedResponse }
        guard let viewer = JSONRead.dict(payload["viewer"]) else { throw UsageError.notSignedIn }
        // 구형은 viewer.rpcs, 신형(2026-12 확인)은 viewer.if_can_see_usage_limits.rpcs 아래에 있음.
        let usage = JSONRead.dict(JSONRead.dict(viewer["rpcs"])?["getUsageInfo"])
            ?? JSONRead.dict(JSONRead.dict(JSONRead.dict(viewer["if_can_see_usage_limits"])?["rpcs"])?["getUsageInfo"])
        guard let usage, let pools = usage["pools"] as? [Any] else { throw UsageError.unexpectedResponse }

        func window(_ type: String) -> LimitWindow? {
            guard let pool = pools.compactMap({ JSONRead.dict($0) }).first(where: { JSONRead.string($0["poolType"]) == type }),
                  let used = JSONRead.number(pool["percentageUsed"]), used >= 0 else { return nil }
            let reset = JSONRead.isoDate(JSONRead.dict(pool["gxu"])?["windowRefreshesAt"])
            return LimitWindow(usedFraction: used, resetsAt: reset)
        }
        let session = window("GXU_FIVE_HOURLY")
        let weekly = window("GXU_WEEKLY")
        guard session != nil || weekly != nil else { throw UsageError.noQuota }

        // 5시간, 주간 외의 한도 묶음. 응답에 있을 때만 추가함.
        var extras: [ExtraWindow] = []
        for pool in pools.compactMap({ JSONRead.dict($0) }) {
            guard let type = JSONRead.string(pool["poolType"]), type != "GXU_FIVE_HOURLY", type != "GXU_WEEKLY",
                  let used = JSONRead.number(pool["percentageUsed"]), used >= 0 else { continue }
            let reset = JSONRead.isoDate(JSONRead.dict(pool["gxu"])?["windowRefreshesAt"])
            extras.append(ExtraWindow(name: poolName(type), window: LimitWindow(usedFraction: used, resetsAt: reset)))
        }
        let plan: String? = JSONRead.string(usage["subscriptionTier"]) == "TIER1" ? "Pro" : nil
        return UsageSnapshot(
            provider: .gemini, plan: plan, session: session, weekly: weekly, fetchedAt: now,
            extras: extras.isEmpty ? nil : extras
        )
    }

    /// 한도 묶음 이름. 예: "GXU_DAILY" -> "일일 한도".
    static func poolName(_ type: String) -> String {
        let key = type.hasPrefix("GXU_") ? String(type.dropFirst(4)) : type
        switch key {
        case "HOURLY": return L("시간 한도")
        case "DAILY": return L("일일 한도")
        case "MONTHLY": return L("월 한도")
        default: return key.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }
}

/// Perplexity. `GET www.perplexity.ai/rest/billing/credits`.
/// 가정한 형식: `{"balance_cents":..,"renewal_date_ts":1764500000,"total_usage_cents":120,"credit_grants":[{"type":"recurring","amount_cents":1000}]}`
public enum PerplexityUsageParser {
    public static func parseUsage(_ data: Data, now: Date = Date()) throws -> UsageSnapshot {
        guard let root = JSONRead.object(data) else { throw UsageError.unexpectedResponse }
        guard let grants = (root["credit_grants"] ?? root["creditGrants"]) as? [Any] else {
            throw UsageError.unexpectedResponse
        }
        var recurring = 0.0
        var other = 0.0
        for case let grant as [String: Any] in grants {
            let amount = JSONRead.number(grant["amount_cents"] ?? grant["amountCents"]) ?? 0
            if JSONRead.string(grant["type"]) == "recurring" { recurring += amount } else { other += amount }
        }
        let used = max(0, JSONRead.number(root["total_usage_cents"] ?? root["totalUsageCents"]) ?? 0)
        let reset = JSONRead.unixDate(root["renewal_date_ts"] ?? root["renewalDateTs"])
        let total = recurring > 0 ? recurring : other
        guard let fraction = JSONRead.fraction(used: min(used, total), limit: total) else { throw UsageError.noQuota }
        let plan: String? = recurring <= 0 ? nil : (recurring < 5000 ? "Pro" : "Max")
        return UsageSnapshot(
            provider: .perplexity, plan: plan,
            session: LimitWindow(usedFraction: fraction, resetsAt: recurring > 0 ? reset : nil),
            weekly: nil, fetchedAt: now
        )
    }
}

/// Grok. `GET cli-chat-proxy.grok.com/v1/billing?format=credits` (Grok CLI OAuth 토큰).
/// 형식: `{"config":{"creditUsagePercent":12.5,"currentPeriod":{"type":"USAGE_PERIOD_TYPE_WEEKLY","start":"...","end":"..."},
/// "billingPeriodEnd":"...","onDemandCap":{"val":1000},"onDemandUsed":{"val":250}},"subscriptionTier":"SuperGrok"}`
/// 형식 출처는 CodexBar 문서와 테스트, xai-org/grok-build `extensions/billing.rs`.
/// 무료 계정의 grok.com 웹 응답(`/rest/grok/credits`)으로 확인함 (2026-12-14). 유료 계정과 CLI 주소 응답은 미확인.
public enum GrokUsageParser {
    /// `plan`은 `/v1/settings`의 `subscription_tier_display`. 없으면 응답의 `subscriptionTier`를 씀.
    public static func parseCredits(_ data: Data, plan: String? = nil, now: Date = Date(), zeroWhenMissing: Bool = true) throws -> UsageSnapshot {
        guard let root = JSONRead.object(data) else { throw UsageError.unexpectedResponse }
        let config = JSONRead.dict(root["config"]) ?? root
        let period = JSONRead.dict(config["currentPeriod"])
        let end = JSONRead.isoDate(period?["end"]) ?? JSONRead.isoDate(config["billingPeriodEnd"])
        let start = JSONRead.isoDate(period?["start"]) ?? JSONRead.isoDate(config["billingPeriodStart"])
        var length: TimeInterval?
        if let start, let end, end > start, start <= now { length = end.timeIntervalSince(start) }

        var fraction: Double?
        if let percent = JSONRead.number(config["creditUsagePercent"]) {
            fraction = min(max(percent / 100, 0), 1)
        } else if let used = JSONRead.number(JSONRead.dict(config["onDemandUsed"])?["val"]),
                  let cap = JSONRead.number(JSONRead.dict(config["onDemandCap"])?["val"]) {
            fraction = JSONRead.fraction(used: used, limit: cap)
        }
        if fraction == nil, let products = config["productUsage"] as? [[String: Any]] {
            // 사용률 합계 값이 없고 제품별 사용률만 오는 경우 (GrokChat, GrokBuild 등)는 합산함.
            let shares = products.compactMap { JSONRead.number($0["usagePercent"]) }
            if !shares.isEmpty { fraction = min(max(shares.reduce(0, +) / 100, 0), 1) }
        }
        if fraction == nil, let found = percentValue(in: root) { fraction = min(max(found / 100, 0), 1) }
        let tier = plan.flatMap { JSONRead.string($0) }
            ?? JSONRead.string(root["subscriptionTier"]) ?? JSONRead.string(config["subscriptionTier"])
        if fraction == nil, zeroWhenMissing, let start, let end, start <= now, now < end {
            // xAI 응답은 값이 0이면 필드를 생략함(protobuf JSON). 진행 중인 주기에 사용률이 없으면 0%로 봄.
            // 무료 계정도 같은 응답을 받으므로 Limits 앱처럼 0%와 초기화 시각을 보여 줌.
            fraction = 0
        }
        guard let fraction else {
            if config["currentPeriod"] != nil || root["config"] != nil { throw UsageError.noQuota }
            throw UsageError.unexpectedResponse
        }
        return UsageSnapshot(
            provider: .grok, plan: tier,
            session: LimitWindow(usedFraction: fraction, resetsAt: end, length: length),
            weekly: nil, fetchedAt: now
        )
    }

    /// 응답 어딘가에 있는 사용률 값. 이름에 percent가 들어 있고 remaining, left가 없는 숫자 중 가장 큰 값(0~100).
    /// 이름에 remaining이 들어 있으면 100에서 뺌.
    static func percentValue(in value: Any, depth: Int = 0) -> Double? {
        guard depth < 6 else { return nil }
        var best: Double?
        func consider(_ v: Double) { best = max(best ?? v, v) }
        if let dict = value as? [String: Any] {
            for (key, item) in dict {
                let name = key.lowercased()
                if name.contains("percent"), let n = JSONRead.number(item), (0...100).contains(n) {
                    consider(name.contains("remaining") || name.contains("left") ? 100 - n : n)
                } else if item is [String: Any] || item is [Any], let nested = percentValue(in: item, depth: depth + 1) {
                    consider(nested)
                }
            }
        } else if let array = value as? [Any] {
            for item in array { if let nested = percentValue(in: item, depth: depth + 1) { consider(nested) } }
        }
        return best
    }

    /// 예전 결제 응답(`GET /v1/billing`): `{"monthlyLimit":..,"usage":{"totalUsed":..},"billingCycle":{"start":..,"end":..}}`.
    /// 값은 CodexBar 문서 기준. 한도와 사용량이 모두 있어야 읽음.
    public static func parseLegacy(_ data: Data, plan: String? = nil, now: Date = Date()) throws -> UsageSnapshot {
        guard let root = JSONRead.object(data) else { throw UsageError.unexpectedResponse }
        let usage = JSONRead.dict(root["usage"])
        let cycle = JSONRead.dict(root["billingCycle"])
        let limitDict = JSONRead.dict(root["monthlyLimit"])
        let limit = JSONRead.number(root["monthlyLimit"]) ?? JSONRead.number(limitDict?["val"])
        let usedDict = JSONRead.dict(usage?["totalUsed"])
        let used = JSONRead.number(usage?["totalUsed"]) ?? JSONRead.number(usedDict?["val"])
        guard let used, let limit, let fraction = JSONRead.fraction(used: used, limit: limit) else { throw UsageError.noQuota }
        let end = JSONRead.isoDate(cycle?["end"])
        let start = JSONRead.isoDate(cycle?["start"])
        var length: TimeInterval?
        if let start, let end, end > start, start <= now { length = end.timeIntervalSince(start) }
        return UsageSnapshot(
            provider: .grok, plan: plan.flatMap { JSONRead.string($0) },
            session: LimitWindow(usedFraction: fraction, resetsAt: end, length: length),
            weekly: nil, fetchedAt: now
        )
    }

    /// 무료 계정의 요청 수 한도. `POST grok.com/rest/rate-limits` (grok.com 웹 세션).
    /// 형식: `{"windowSizeSeconds":7200,"remainingQueries":8,"totalQueries":10,"waitTimeSeconds":1200}`
    /// 토큰 방식 모델은 `remainingTokens`, `totalTokens`도 줌. 있으면 그 값을 먼저 씀.
    /// 무료 계정 실제 응답 (2026-12-14): `{"windowSizeSeconds":86400,"remainingQueries":30,"totalQueries":30,"lowEffortRateLimits":null,"highEffortRateLimits":null}`
    /// (`grok-3` 하루 30회, `grok-4` 하루 7회).
    public static func parseRateLimits(_ data: Data, plan: String? = nil, now: Date = Date()) throws -> UsageSnapshot {
        guard let root = JSONRead.object(data) else { throw UsageError.unexpectedResponse }
        func used(_ remainingKey: String, _ totalKey: String) -> Double? {
            guard let total = JSONRead.number(root[totalKey]), total > 0,
                  let remaining = JSONRead.number(root[remainingKey]) else { return nil }
            return JSONRead.fraction(used: min(max(total - remaining, 0), total), limit: total)
        }
        func positive(_ key: String) -> Double? {
            JSONRead.number(root[key]).flatMap { $0 > 0 ? $0 : nil }
        }
        guard let fraction = used("remainingTokens", "totalTokens") ?? used("remainingQueries", "totalQueries") else {
            throw root["windowSizeSeconds"] != nil ? UsageError.noQuota : UsageError.unexpectedResponse
        }
        return UsageSnapshot(
            provider: .grok, plan: plan.flatMap { JSONRead.string($0) } ?? "Free",
            // 리셋 시각은 한도를 다 썼을 때만 옴 (`waitTimeSeconds`).
            session: LimitWindow(
                usedFraction: fraction,
                resetsAt: positive("waitTimeSeconds").map { now.addingTimeInterval($0) },
                length: positive("windowSizeSeconds")
            ),
            weekly: nil, fetchedAt: now
        )
    }

    /// `POST grok.com/grok_api_v2.GrokBuildBilling/GetGrokCreditsConfig` 응답 (gRPC-web 틀 + protobuf).
    /// 사용률(0~100 float)은 필드 1.1, 주기 시작과 끝(초)은 1.8.2.1, 1.8.3.1, 예전 리셋 시각은 1.5.1. 필드 번호는 CodexBar 기준.
    public static func parseCreditsProto(_ data: Data, plan: String? = nil, now: Date = Date()) throws -> UsageSnapshot {
        var bytes = [UInt8](data)
        // 틀: 표시 1바이트(0) + 길이 4바이트. protobuf는 0으로 시작하지 않으므로 틀 없는 응답과 구분됨.
        if bytes.count >= 5, bytes[0] == 0 {
            let length = bytes[1...4].reduce(0) { $0 << 8 | Int($1) }
            guard 5 + length <= bytes.count else { throw UsageError.unexpectedResponse }
            bytes = Array(bytes[5..<(5 + length)])
        }
        guard !bytes.isEmpty else { throw UsageError.unexpectedResponse }
        var percent: Double?
        var numbers: [[UInt64]: Double] = [:]
        let messages: Set<[UInt64]> = [[1], [1, 5], [1, 8], [1, 8, 2], [1, 8, 3]]
        func walk(_ part: ArraySlice<UInt8>, _ path: [UInt64]) -> Bool {
            var index = part.startIndex
            func varint() -> UInt64? {
                var value: UInt64 = 0
                var shift: UInt64 = 0
                while index < part.endIndex, shift < 64 {
                    let byte = part[index]
                    index += 1
                    value |= UInt64(byte & 0x7f) << shift
                    if byte & 0x80 == 0 { return value }
                    shift += 7
                }
                return nil
            }
            while index < part.endIndex {
                guard let key = varint(), key >> 3 > 0 else { return false }
                let field = path + [key >> 3]
                switch key & 7 {
                case 0:
                    guard let value = varint() else { return false }
                    numbers[field] = Double(value)
                case 1:
                    guard part.endIndex - index >= 8 else { return false }
                    index += 8
                case 2:
                    guard let count = varint(), count <= UInt64(part.endIndex - index) else { return false }
                    let end = index + Int(count)
                    if messages.contains(field), !walk(part[index..<end], field) { return false }
                    index = end
                case 5:
                    guard part.endIndex - index >= 4 else { return false }
                    if field == [1, 1] {
                        let raw = part[index..<(index + 4)].reversed().reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
                        percent = Double(Float(bitPattern: raw))
                    }
                    index += 4
                default:
                    return false
                }
            }
            return true
        }
        guard walk(bytes[...], []) else { throw UsageError.unexpectedResponse }
        func date(_ path: [UInt64]) -> Date? {
            numbers[path].flatMap { (1_700_000_000...2_100_000_000).contains($0) ? Date(timeIntervalSince1970: $0) : nil }
        }
        guard let percent, percent.isFinite, (0...100).contains(percent) else { throw UsageError.noQuota }
        let end = date([1, 8, 3, 1]) ?? date([1, 5, 1])
        let length = date([1, 8, 2, 1]).flatMap { start in date([1, 8, 3, 1]).map { $0.timeIntervalSince(start) } }
        return UsageSnapshot(
            provider: .grok, plan: plan.flatMap { JSONRead.string($0) },
            session: LimitWindow(usedFraction: percent / 100, resetsAt: end, length: length.flatMap { $0 > 0 ? $0 : nil }),
            weekly: nil, fetchedAt: now
        )
    }

    /// `rate-limits` 응답인지. 한도 수치 키가 있어야 함.
    public static func isRateLimits(_ data: Data) -> Bool {
        guard let root = JSONRead.object(data) else { return false }
        return root["totalQueries"] != nil || root["totalTokens"] != nil
    }

    /// `/v1/settings` 응답이 무료 계정인지. 무료는 `subscription_tier_display`가 "Free"이거나 빈 글자임 (xai-org/grok-build `tier.rs`).
    /// 키가 없으면 알 수 없으므로 무료로 보지 않음.
    public static func isFreeTier(settings data: Data) -> Bool {
        guard let tier = JSONRead.object(data)?["subscription_tier_display"] as? String else { return false }
        let name = tier.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return name.isEmpty || name == "free"
    }

    /// `GET cli-chat-proxy.grok.com/v1/settings` 응답에서 요금제 이름을 읽음.
    public static func planName(settings data: Data) -> String? {
        JSONRead.string(JSONRead.object(data)?["subscription_tier_display"])
    }
}

/// GitHub Copilot. `GET github.com/github-copilot/chat/entitlement`.
/// 가정한 형식 1 (웹): `{"plan":"pro","quotas":{"remaining":{"premiumInteractionsPercentage":41.0,"chatPercentage":100.0},"resetDate":"2026-12-31"}}`
/// 가정한 형식 2 (API): `{"copilot_plan":"individual","quota_reset_date":"2026-12-31","quota_snapshots":{"premium_interactions":{"percent_remaining":41.0,"unlimited":false},"chat":{...}}}`
public enum CopilotUsageParser {
    public static func parseUsage(_ data: Data, now: Date = Date()) throws -> UsageSnapshot {
        guard let root = JSONRead.object(data) else { throw UsageError.unexpectedResponse }
        var premium: Double?
        var chat: Double?
        var reset: Date?
        var plan: String?

        if let quotas = JSONRead.dict(root["quotas"]) {
            let remaining = JSONRead.dict(quotas["remaining"])
            premium = JSONRead.number(remaining?["premiumInteractionsPercentage"])
            chat = JSONRead.number(remaining?["chatPercentage"])
            reset = JSONRead.isoDate(quotas["resetDate"])
            plan = JSONRead.planName(root["plan"])
        } else if let snapshots = JSONRead.dict(root["quota_snapshots"]) {
            premium = remainingPercent(snapshots["premium_interactions"])
            chat = remainingPercent(snapshots["chat"])
            reset = JSONRead.isoDate(root["quota_reset_date"])
            plan = JSONRead.planName(root["copilot_plan"])
        } else {
            throw UsageError.unexpectedResponse
        }
        guard premium != nil || chat != nil else { throw UsageError.noQuota }
        func window(_ remaining: Double?) -> LimitWindow? {
            guard let remaining else { return nil }
            return LimitWindow(usedFraction: 1 - remaining / 100, resetsAt: reset)
        }
        return UsageSnapshot(
            provider: .copilot, plan: plan, session: window(premium), weekly: window(chat), fetchedAt: now
        )
    }

    /// 무제한 한도는 표시하지 않음.
    static func remainingPercent(_ value: Any?) -> Double? {
        guard let dict = JSONRead.dict(value), (dict["unlimited"] as? Bool) != true else { return nil }
        return JSONRead.number(dict["percent_remaining"])
    }
}

/// ElevenLabs. `GET api.elevenlabs.io/v1/user/subscription` (공식 API).
/// 형식: `{"tier":"creator","character_count":1200,"character_limit":100000,"next_character_count_reset_unix":1764500000}`
public enum ElevenLabsUsageParser {
    public static func parseUsage(_ data: Data, now: Date = Date()) throws -> UsageSnapshot {
        guard let root = JSONRead.object(data),
              let used = JSONRead.number(root["character_count"]),
              let limit = JSONRead.number(root["character_limit"]) else { throw UsageError.unexpectedResponse }
        guard let fraction = JSONRead.fraction(used: used, limit: limit) else { throw UsageError.noQuota }
        return UsageSnapshot(
            provider: .elevenlabs, plan: JSONRead.planName(root["tier"]),
            session: LimitWindow(usedFraction: fraction, resetsAt: JSONRead.unixDate(root["next_character_count_reset_unix"])),
            weekly: nil, fetchedAt: now
        )
    }
}

/// Manus. `POST api.manus.im/user.v1.UserService/GetAvailableCredits`.
/// 가정한 형식: `{"totalCredits":900,"proMonthlyCredits":1900,"periodicCredits":600,"refreshCredits":300,"maxRefreshCredits":300,"nextRefreshTime":"2026-12-02T00:00:00Z"}`
public enum ManusUsageParser {
    public static func parseUsage(_ data: Data, now: Date = Date()) throws -> UsageSnapshot {
        guard let root = JSONRead.object(data) else { throw UsageError.unexpectedResponse }
        let body = JSONRead.dict(root["data"]) ?? JSONRead.dict(root["result"]) ?? JSONRead.dict(root["response"])
            ?? JSONRead.dict(root["availableCredits"]) ?? root
        let keys = ["totalCredits", "freeCredits", "periodicCredits", "refreshCredits", "maxRefreshCredits", "proMonthlyCredits"]
        guard keys.contains(where: { body[$0] != nil }) else { throw UsageError.unexpectedResponse }
        func value(_ key: String) -> Double { JSONRead.number(body[key]) ?? 0 }

        var monthly: LimitWindow?
        if let fraction = JSONRead.fraction(used: value("proMonthlyCredits") - value("periodicCredits"), limit: value("proMonthlyCredits")) {
            monthly = LimitWindow(usedFraction: fraction, resetsAt: nil)
        }
        var daily: LimitWindow?
        if let fraction = JSONRead.fraction(used: value("maxRefreshCredits") - value("refreshCredits"), limit: value("maxRefreshCredits")) {
            // 숫자로 오는 초기화 시각은 2001년 기준 초임.
            var reset = JSONRead.isoDate(body["nextRefreshTime"])
            if reset == nil, let raw = JSONRead.number(body["nextRefreshTime"]), raw > 0 {
                reset = Date(timeIntervalSinceReferenceDate: raw)
            }
            daily = LimitWindow(usedFraction: fraction, resetsAt: reset)
        }
        guard monthly != nil || daily != nil else { throw UsageError.noQuota }
        return UsageSnapshot(provider: .manus, plan: nil, session: monthly, weekly: daily, fetchedAt: now)
    }
}

/// Cursor. `GET cursor.com/api/usage-summary`.
/// 가정한 형식: `{"billingCycleStart":"..","billingCycleEnd":"..","membershipType":"pro","individualUsage":{"plan":{"used":812,"limit":2000,"totalPercentUsed":40.6,"autoPercentUsed":10.1,"apiPercentUsed":30.5}}}`
public enum CursorUsageParser {
    public static func parseUsage(_ data: Data, now: Date = Date()) throws -> UsageSnapshot {
        guard let root = JSONRead.object(data) else { throw UsageError.unexpectedResponse }
        let individual = JSONRead.dict(root["individualUsage"])
        let plan = JSONRead.dict(individual?["plan"])
        let overall = JSONRead.dict(individual?["overall"])
        let pooled = JSONRead.dict(JSONRead.dict(root["teamUsage"])?["pooled"])

        func ratio(_ dict: [String: Any]?) -> Double? {
            guard let dict, let used = JSONRead.number(dict["used"]), let limit = JSONRead.number(dict["limit"]) else { return nil }
            return JSONRead.fraction(used: used, limit: limit)
        }
        // 퍼센트 필드는 이미 % 단위임. 0.36은 0.36%.
        let fraction = JSONRead.number(plan?["totalPercentUsed"]).map { $0 / 100 }
            ?? ratio(plan) ?? ratio(overall) ?? ratio(pooled)
        guard let fraction else {
            if root["billingCycleEnd"] != nil || individual != nil { throw UsageError.noQuota }
            throw UsageError.unexpectedResponse
        }
        let start = JSONRead.isoDate(root["billingCycleStart"])
        let end = JSONRead.isoDate(root["billingCycleEnd"])
        var length: TimeInterval?
        if let start, let end, end > start { length = end.timeIntervalSince(start) }

        var extras: [ExtraWindow] = []
        if let auto = JSONRead.number(plan?["autoPercentUsed"]) {
            extras.append(ExtraWindow(name: "Auto", window: LimitWindow(usedFraction: auto / 100, resetsAt: end)))
        }
        if let api = JSONRead.number(plan?["apiPercentUsed"]) {
            extras.append(ExtraWindow(name: "API", window: LimitWindow(usedFraction: api / 100, resetsAt: end)))
        }
        return UsageSnapshot(
            provider: .cursor, plan: JSONRead.planName(root["membershipType"]),
            session: LimitWindow(usedFraction: fraction, resetsAt: end, length: length),
            weekly: nil, fetchedAt: now, extras: extras.isEmpty ? nil : extras
        )
    }
}

/// T3 Chat. `GET t3.chat/api/trpc/getCustomerData`. 응답은 줄마다 JSON임.
/// 가정한 필드: `usageFourHourPercentage`(0~100), `usageFourHourNextResetAt`, `usageMonthPercentage`, `subscription.currentPeriodEnd`.
public enum T3ChatUsageParser {
    public static func parseUsage(_ data: Data, now: Date = Date()) throws -> UsageSnapshot {
        guard let text = String(data: data, encoding: .utf8) else { throw UsageError.unexpectedResponse }
        var found: [String: Any]?
        for line in text.split(whereSeparator: \.isNewline) {
            guard let value = try? JSONSerialization.jsonObject(with: Data(line.utf8)) else { continue }
            if let match = find(value, depth: 0) {
                found = match
                break
            }
        }
        guard let body = found else { throw UsageError.unexpectedResponse }
        let subscription = JSONRead.dict(body["subscription"])

        var base: LimitWindow?
        if let percent = JSONRead.number(body["usageFourHourPercentage"]) {
            let reset = JSONRead.unixDate(body["usageFourHourNextResetAt"]) ?? JSONRead.unixDate(body["usageWindowNextResetAt"])
            base = LimitWindow(usedFraction: percent / 100, resetsAt: reset)
        }
        var month: LimitWindow?
        if let percent = JSONRead.number(body["usageMonthPercentage"]) ?? JSONRead.number(body["usagePeriodPercentage"]) {
            let reset = JSONRead.unixDate(subscription?["currentPeriodEnd"]) ?? JSONRead.unixDate(body["billingNextResetAt"])
            month = LimitWindow(usedFraction: percent / 100, resetsAt: reset)
        }
        guard base != nil || month != nil else { throw UsageError.noQuota }
        let plan = JSONRead.planName(subscription?["productName"]) ?? JSONRead.planName(body["subTier"])
        return UsageSnapshot(provider: .t3chat, plan: plan, session: base, weekly: month, fetchedAt: now)
    }

    /// 사용량 필드가 든 객체를 찾음.
    static func find(_ value: Any, depth: Int) -> [String: Any]? {
        guard depth < 12 else { return nil }
        if let dict = value as? [String: Any] {
            if dict["usageFourHourPercentage"] != nil || dict["usageMonthPercentage"] != nil
                || (dict["subscription"] != nil && dict["usageBand"] != nil) {
                return dict
            }
            for child in dict.values {
                if let match = find(child, depth: depth + 1) { return match }
            }
        } else if let list = value as? [Any] {
            for child in list {
                if let match = find(child, depth: depth + 1) { return match }
            }
        }
        return nil
    }
}
