import Foundation

/// claude.ai 웹 응답 해석. 공개 문서가 없는 형식이라 관대하게 읽음.
///
/// 가정한 형식 (실제 계정 응답으로 확인 필요):
/// `{"five_hour": {"utilization": 72.0, "resets_at": "2026-11-30T09:30:00.123456+00:00"}, "seven_day": {...}}`
/// `utilization` 은 0~100 퍼센트.
/// `seven_day_*` 항목은 응답에 있는 만큼 추가 한도로 읽음. `extra_usage`는 월 추가 사용량.
public enum ClaudeUsageParser {
    public static func parseUsage(_ data: Data, now: Date = Date()) throws -> UsageSnapshot {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw UsageError.unexpectedResponse
        }
        let session = window(root["five_hour"])
        // 전체 주간 한도가 없으면 앱 연동용 주간 한도를 씀.
        let weekly = window(root["seven_day"]) ?? window(root["seven_day_oauth_apps"])
        guard session != nil || weekly != nil else { throw UsageError.unexpectedResponse }

        let prefix = "seven_day_"
        let known = ["opus", "sonnet", "routines", "cowork"]
        let names = ["opus": "주간 Opus", "sonnet": "주간 Sonnet", "routines": "주간 루틴", "cowork": "주간 Cowork"]
        let scoped = root.keys.filter { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) }
        // 주간 한도와 같은 값을 쓰는 항목은 뺌.
        let others = scoped.filter { key in
            !known.contains(key) && key != "oauth_apps" && !key.contains("omelette") && !key.contains("design")
        }.sorted()
        var extras: [ExtraWindow] = []
        for key in known.filter({ scoped.contains($0) }) + others {
            guard let item = window(root[prefix + key]) else { continue }
            let name = names[key] ?? "주간 " + key.replacingOccurrences(of: "_", with: " ").capitalized
            extras.append(ExtraWindow(name: name, window: item))
        }
        if let extra = window(root["extra_usage"]) {
            extras.append(ExtraWindow(name: "추가 사용량 (월)", window: extra))
        }
        return UsageSnapshot(
            provider: .claude, plan: nil, session: session, weekly: weekly, fetchedAt: now,
            extras: extras.isEmpty ? nil : extras
        )
    }

    /// `/api/organizations` 응답에서 사용할 조직을 고름. 대화 기능이 있는 조직을 먼저 고름.
    public static func pickOrganization(_ data: Data) throws -> (id: String, plan: String?) {
        guard let list = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else {
            throw UsageError.unexpectedResponse
        }
        let candidates = list.compactMap { org -> (id: String, capabilities: [String])? in
            guard let id = org["uuid"] as? String, !id.isEmpty else { return nil }
            return (id, org["capabilities"] as? [String] ?? [])
        }
        guard let chosen = candidates.first(where: { $0.capabilities.contains("chat") }) ?? candidates.first else {
            throw UsageError.unexpectedResponse
        }
        return (chosen.id, plan(from: chosen.capabilities))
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
