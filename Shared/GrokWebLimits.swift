import Foundation
import TokenIslandKit
import WebKit

/// 무료 Grok 계정의 요청 수 한도. `POST grok.com/rest/rate-limits`는 grok.com 웹 세션으로만 읽힘.
/// 쿠키만 든 URLSession 요청은 401(WKE)로 막혀서, 보이지 않는 웹 화면 안에서 읽음.
/// 근거와 미확인 항목은 docs/data-sources.md의 "Grok 무료 계정" 참고.
@MainActor
final class GrokWebLimits: NSObject, WKScriptMessageHandler {
    static let host = "grok.com"
    /// 로그인 화면에 남은 x.ai 세션으로 grok.com 세션을 만드는 주소.
    static let sessionStart = URL(string: "https://accounts.x.ai/sign-in?redirect=grok-com")!

    private static let handlerName = "grokLimits"
    private static let home = URL(string: "https://grok.com/")!

    /// grok.com 화면이 스스로 부르는 한도 요청의 응답을 앱에 알림. 화면이 붙이는 헤더가 있어도 그대로 따라감.
    private static let hookScript = """
    (function () {
      var originalFetch = window.fetch;
      if (!originalFetch) { return; }
      window.fetch = function (input) {
        var pending = originalFetch.apply(this, arguments);
        try {
          var address = (typeof Request !== "undefined" && input instanceof Request) ? input.url : String(input);
          if (address.indexOf("/rest/rate-limits") !== -1) {
            pending.then(function (response) {
              var copy = response.clone();
              return copy.text().then(function (text) {
                window.webkit.messageHandlers.\(handlerName).postMessage({ status: copy.status, body: text });
              });
            }).catch(function () {});
          }
        } catch (e) {}
        return pending;
      };
    })();
    """

    /// 화면이 한도를 스스로 부르지 않을 때 직접 부름. 응답은 위 스크립트가 알림.
    private static let askScript = """
    var models = ["grok-3", "grok-4"];
    for (var i = 0; i < models.length; i++) {
      try {
        var response = await fetch("/rest/rate-limits", {
          method: "POST", credentials: "include",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ requestKind: "DEFAULT", modelName: models[i] })
        });
        if (response.ok || response.status === 401) { break; }
      } catch (e) {}
    }
    return true;
    """

    private var captured: Data?
    private var isSignedOut = false

    /// 저장한 grok.com 쿠키로 한도 응답 원문을 읽음. 세션이 끊겼으면 `notSignedIn`.
    static func fetch(cookie: String, userAgent: String?) async throws -> Data {
        try await GrokWebLimits().run(cookie: cookie, userAgent: userAgent)
    }

    private func run(cookie: String, userAgent: String?) async throws -> Data {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.applicationNameForUserAgent = WebIdentity.safariSuffix
        let controller = configuration.userContentController
        controller.addUserScript(WKUserScript(source: Self.hookScript, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        controller.add(self, name: Self.handlerName)
        for item in Self.cookies(from: cookie) {
            await configuration.websiteDataStore.httpCookieStore.setCookie(item)
        }
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844), configuration: configuration)
        webView.customUserAgent = userAgent
        defer {
            webView.stopLoading()
            controller.removeScriptMessageHandler(forName: Self.handlerName)
        }
        webView.load(URLRequest(url: Self.home))

        let deadline = Date().addingTimeInterval(12)
        var loadedAt: Date?
        var didAsk = false
        while Date() < deadline {
            try await Task.sleep(nanoseconds: 400_000_000)
            if let captured { return captured }
            if isSignedOut { throw UsageError.notSignedIn }
            if !webView.isLoading, loadedAt == nil { loadedAt = Date() }
            if let loadedAt, !didAsk, Date().timeIntervalSince(loadedAt) > 2.5 {
                didAsk = true
                // 세션이 없으면 grok.com이 로그인 화면(accounts.x.ai)으로 넘김.
                guard webView.url?.host == Self.host else { throw UsageError.notSignedIn }
                _ = try? await webView.callAsyncJavaScript(Self.askScript, arguments: [:], in: nil, contentWorld: .page)
            }
        }
        throw URLError(.timedOut)
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let report = message.body as? [String: Any], let body = report["body"] as? String else { return }
        let data = Data(body.utf8)
        if GrokUsageParser.isRateLimits(data) {
            captured = data
        } else if (report["status"] as? NSNumber)?.intValue == 401 {
            isSignedOut = true
        }
    }

    /// Cookie 헤더 값을 grok.com 쿠키로 바꿈.
    private static func cookies(from header: String) -> [HTTPCookie] {
        header.split(separator: ";").compactMap { part in
            let pair = part.split(separator: "=", maxSplits: 1)
            guard pair.count == 2 else { return nil }
            let name = pair[0].trimmingCharacters(in: .whitespaces)
            return HTTPCookie(properties: [
                .name: name,
                .value: pair[1].trimmingCharacters(in: .whitespaces),
                // `__Host-` 쿠키는 호스트 전용이어야 함.
                .domain: name.hasPrefix("__Host-") ? host : "." + host,
                .path: "/",
                .secure: "TRUE",
            ])
        }
    }
}
