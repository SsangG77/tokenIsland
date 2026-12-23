import Foundation

/// claude.ai 웹 응답 해석. 공개 문서가 없는 형식이라 관대하게 읽음.
///
/// 가정한 형식 (실제 계정 응답으로 확인 필요):
/// `{"five_hour": {"utilization": 72.0, "resets_at": "2026-11-30T09:30:00.123456+00:00"}, "seven_day": {...}}`
/// `utilization` 은 0~100 퍼센트.
/// `seven_day_*` 항목은 응답에 있는 만큼 추가 한도로 읽음. `extra_usage`는 월 추가 사용량.
/// 모델별 주간 한도(Fable)는 `limits[]`의 `kind: "weekly_scoped"` 줄(`scope.model.display_name`, `percent`, `resets_at`)에서 읽음.
/// 그 줄이 없으면 `seven_day_fable`, `seven_day_overage_included` 키를 봄. (Claude Code CLI가 같은 이름을 씀.)
public enum ClaudeUsageParser {
    public static func parseUsage(_ data: Data, now: Date = Date()) throws -> UsageSnapshot {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw UsageError.unexpectedResponse
        }
        // `five_hour`, `seven_day`가 비어 있는 계정(무료 요금제 등)은 `limits[]`의 session, weekly 줄을 씀.
        let session = window(root["five_hour"]) ?? limitRow(root, kinds: ["session", "five_hour"])
        // 전체 주간 한도가 없으면 앱 연동용 주간 한도를 씀.
        let weekly = window(root["seven_day"]) ?? window(root["seven_day_oauth_apps"])
            ?? limitRow(root, kinds: ["weekly", "seven_day"])
        guard session != nil || weekly != nil else {
            // 한도 항목은 있는데 값이 비어 있으면 한도가 없는 계정(무료 요금제 등)이거나 한도를 안 쓰는 조직임.
            let hasLimitKeys = root.keys.contains { $0 == "five_hour" || $0.hasPrefix("seven_day") }
            throw hasLimitKeys ? UsageError.noQuota : UsageError.unexpectedResponse
        }

        let scopedModel = modelWindow(root)

        let prefix = "seven_day_"
        let modelKeys = ["fable", "overage_included"]
        let known = ["opus", "sonnet", "routines", "cowork"]
        let names = ["opus": L("주간 Opus"), "sonnet": L("주간 Sonnet"), "routines": L("주간 루틴"), "cowork": L("주간 Cowork")]
        let scoped = root.keys.filter { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) }
        // 주간 한도와 같은 값을 쓰는 항목은 뺌.
        let others = scoped.filter { key in
            !known.contains(key) && !modelKeys.contains(key) && key != "oauth_apps" && !key.contains("omelette") && !key.contains("design")
        }.sorted()
        var extras: [ExtraWindow] = []
        for key in known.filter({ scoped.contains($0) }) + others {
            guard let item = window(root[prefix + key]) else { continue }
            let name = names[key] ?? L("주간 \(key.replacingOccurrences(of: "_", with: " ").capitalized)")
            extras.append(ExtraWindow(name: name, window: item))
        }
        if let extra = window(root["extra_usage"]) {
            extras.append(ExtraWindow(name: L("추가 사용량 (월)"), window: extra))
        }
        return UsageSnapshot(
            provider: .claude, plan: nil, session: session, weekly: weekly, fetchedAt: now,
            extras: extras.isEmpty ? nil : extras,
            model: scopedModel?.window, modelName: scopedModel?.name
        )
    }

    /// `limits[]`에서 종류(`kind`, `group`)가 맞는 첫 줄의 한도. 형식은 `{"kind": "session", "percent": 10, "resets_at": ...}`.
    static func limitRow(_ root: [String: Any], kinds: [String]) -> LimitWindow? {
        guard let limits = root["limits"] as? [[String: Any]] else { return nil }
        for row in limits {
            let kind = (row["kind"] as? String) ?? (row["group"] as? String) ?? ""
            guard kinds.contains(kind),
                  let percent = number(row["percent_precise"]) ?? number(row["percent"]) ?? number(row["utilization"])
            else { continue }
            return LimitWindow(usedFraction: percent / 100, resetsAt: date(row["resets_at"]))
        }
        return nil
    }

    /// 응답의 최상위 키 이름. 값은 빼서 개인 정보가 없음. 형식 오류를 알릴 때 씀.
    public static func shape(_ data: Data) -> String {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return String(decoding: data.prefix(1), as: UTF8.self) == "<" ? L("웹 화면") : L("비JSON 응답")
        }
        let keys = root.keys.sorted().prefix(12).joined(separator: ", ")
        return keys.isEmpty ? L("빈 응답") : keys
    }

    /// 모델별 주간 한도. `limits[]`의 weekly_scoped 줄이 먼저, 없으면 예전 키.
    static func modelWindow(_ root: [String: Any]) -> (name: String, window: LimitWindow)? {
        if let limits = root["limits"] as? [[String: Any]] {
            let rows = limits.filter { ($0["kind"] as? String) == "weekly_scoped" }
            let named = rows.compactMap { row -> (name: String, window: LimitWindow)? in
                guard let scope = row["scope"] as? [String: Any],
                      let model = scope["model"] as? [String: Any],
                      let name = model["display_name"] as? String, !name.isEmpty,
                      let percent = number(row["percent_precise"]) ?? number(row["percent"]) ?? number(row["utilization"])
                else { return nil }
                return (name, LimitWindow(usedFraction: percent / 100, resetsAt: date(row["resets_at"])))
            }
            if let fable = named.first(where: { $0.name.lowercased().contains("fable") }) ?? named.first {
                return fable
            }
        }
        for key in ["seven_day_fable", "seven_day_overage_included"] {
            if let item = window(root[key]) { return ("Fable", item) }
        }
        return nil
    }

    /// 초기화 시각. ISO 8601 문자열이나 유닉스 초.
    static func date(_ value: Any?) -> Date? {
        if let s = value as? String { return parseDate(s) }
        if let n = value as? NSNumber { return Date(timeIntervalSince1970: n.doubleValue) }
        return nil
    }

    /// `/api/organizations` 응답에서 사용할 조직을 고름. 대화 기능이 있는 조직을 먼저 고름.
    public static func pickOrganization(_ data: Data) throws -> (id: String, plan: String?) {
        guard let first = try organizations(data).first else { throw UsageError.unexpectedResponse }
        return first
    }

    /// `/api/organizations` 응답의 조직을 조회해 볼 순서로 돌려줌.
    /// 구독(Max, Pro)이 있는 대화 조직, 그 밖의 대화 조직, 나머지 순서. 한 계정에 조직이 여러 개일 수 있음.
    public static func organizations(_ data: Data) throws -> [(id: String, plan: String?)] {
        guard let list = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else {
            throw UsageError.unexpectedResponse
        }
        let candidates = list.compactMap { org -> (id: String, capabilities: [String])? in
            guard let id = org["uuid"] as? String, !id.isEmpty else { return nil }
            return (id, org["capabilities"] as? [String] ?? [])
        }
        guard !candidates.isEmpty else { throw UsageError.unexpectedResponse }
        func rank(_ capabilities: [String]) -> Int {
            guard capabilities.contains("chat") else { return 2 }
            return plan(from: capabilities) == nil ? 1 : 0
        }
        // 같은 순위 안에서는 응답 순서를 지킴.
        let ordered = candidates.enumerated().sorted {
            let (a, b) = (rank($0.element.capabilities), rank($1.element.capabilities))
            return a != b ? a < b : $0.offset < $1.offset
        }
        return ordered.map { ($0.element.id, plan(from: $0.element.capabilities)) }
    }

    /// 플랜 이름 추정. 값 목록은 확인되지 않았고, 모르면 nil.
    static func plan(from capabilities: [String]) -> String? {
        if capabilities.contains("claude_max") { return "Max" }
        if capabilities.contains("claude_pro") { return "Pro" }
        return nil
    }

    static func window(_ value: Any?) -> LimitWindow? {
        guard let dict = value as? [String: Any], let percent = number(dict["utilization"]) else { return nil }
        let resetsAt = (dict["resets_at"] as? String).flatMap(parseDate)
        return LimitWindow(usedFraction: percent / 100, resetsAt: resetsAt)
    }

    static func number(_ value: Any?) -> Double? {
        if let n = value as? NSNumber { return n.doubleValue }
        if let s = value as? String { return Double(s) }
        return nil
    }

    /// ISO 8601 시각. 소수 초 자릿수가 달라도 읽음.
    public static func parseDate(_ string: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: string) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        if let date = formatter.date(from: string) { return date }
        if let range = string.range(of: #"\.\d+"#, options: .regularExpression) {
            var trimmed = string
            trimmed.removeSubrange(range)
            return formatter.date(from: trimmed)
        }
        return nil
    }
}
