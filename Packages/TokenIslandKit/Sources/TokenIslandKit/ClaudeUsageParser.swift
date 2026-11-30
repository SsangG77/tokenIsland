import Foundation

/// claude.ai 웹 응답 해석. 공개 문서가 없는 형식이라 관대하게 읽음.
///
/// 가정한 형식 (실제 계정 응답으로 확인 필요):
/// `{"five_hour": {"utilization": 72.0, "resets_at": "2026-11-30T09:30:00.123456+00:00"}, "seven_day": {...}}`
/// `utilization` 은 0~100 퍼센트.
public enum ClaudeUsageParser {
    public static func parseUsage(_ data: Data, now: Date = Date()) throws -> UsageSnapshot {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw UsageError.unexpectedResponse
        }
        let session = window(root["five_hour"])
        let weekly = window(root["seven_day"])
        guard session != nil || weekly != nil else { throw UsageError.unexpectedResponse }
        var extras: [ExtraWindow] = []
        if let opus = window(root["seven_day_opus"]) { extras.append(ExtraWindow(name: "주간 Opus", window: opus)) }
        if let sonnet = window(root["seven_day_sonnet"]) { extras.append(ExtraWindow(name: "주간 Sonnet", window: sonnet)) }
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
