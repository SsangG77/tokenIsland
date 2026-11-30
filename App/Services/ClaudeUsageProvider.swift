import Foundation
import TokenIslandKit

/// claude.ai 웹 로그인 세션으로 구독 한도를 조회함.
/// 공개 문서가 없는 경로임. docs/data-sources.md 참고.
struct ClaudeUsageProvider: UsageProvider {
    static let keychainKey = "claude.sessionKey"

    let provider = Provider.claude
    let sessionKey: String

    struct Result {
        var snapshot: UsageSnapshot
        /// 사용량 응답 원문. 필드 확인용.
        var rawUsage: Data
    }

    func fetchUsage() async throws -> UsageSnapshot {
        try await fetch().snapshot
    }

    func fetch() async throws -> Result {
        let organization = try ClaudeUsageParser.pickOrganization(try await get("/api/organizations"))
        let raw = try await get("/api/organizations/\(organization.id)/usage")
        var snapshot = try ClaudeUsageParser.parseUsage(raw)
        snapshot.plan = organization.plan
        return Result(snapshot: snapshot, rawUsage: raw)
    }

    /// 쿠키 값으로 쓸 수 있는 문자열인지 확인. 헤더에 다른 값이 끼어드는 것을 막음.
    static func sanitize(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let allowed = CharacterSet(charactersIn: "!#$%&'()*+-./:<=>?@[]^_`{|}~")
            .union(.alphanumerics)
        guard !trimmed.isEmpty, trimmed.unicodeScalars.allSatisfy({ $0.isASCII && allowed.contains($0) }) else { return nil }
        return trimmed
    }

    private func get(_ path: String) async throws -> Data {
        guard let url = URL(string: "https://claude.ai" + path) else { throw UsageError.unexpectedResponse }
        var request = URLRequest(url: url)
        request.httpShouldHandleCookies = false
        request.setValue("sessionKey=\(sessionKey)", forHTTPHeaderField: "Cookie")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 20

        let (data, response) = try await Self.session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw UsageError.unexpectedResponse }
        switch http.statusCode {
        case 200: return data
        case 401: throw UsageError.notSignedIn
        default: throw UsageError.http(status: http.statusCode)
        }
    }

    private static let session = URLSession(configuration: .ephemeral)
}
