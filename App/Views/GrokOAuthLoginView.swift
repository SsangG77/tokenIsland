import SwiftUI
import WebKit

/// Grok CLI OAuth 로그인 화면. xAI 로그인 페이지에서 승인하면 돌아오는 주소를 가로채 승인 코드를 받음.
/// 로그인 정보가 앱에 남지 않게 임시 저장소를 씀.
struct GrokOAuthLoginView: UIViewRepresentable {
    /// 성공하면 연결 값, 실패하면 화면에 보여 줄 문구.
    let onResult: (Result<ProviderCredential, GrokOAuthLoginError>) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(attempt: GrokOAuth.begin(), onResult: onResult)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.applicationNameForUserAgent = WebIdentity.safariSuffix
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
        // 승인 페이지가 돌아오는 주소를 페이지 이동 대신 요청으로 부를 때도 받음.
        configuration.userContentController.addUserScript(
            WKUserScript(source: Coordinator.hookScript, injectionTime: .atDocumentStart, forMainFrameOnly: false)
        )
        configuration.userContentController.add(WeakHandler(context.coordinator), name: Coordinator.handlerName)
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        context.coordinator.webView = webView
        webView.load(URLRequest(url: context.coordinator.attempt.url))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.configuration.userContentController.removeScriptMessageHandler(forName: Coordinator.handlerName)
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
        static let handlerName = "grokOAuth"
        /// 돌아오는 주소로 가는 fetch, XMLHttpRequest를 앱에 알림. 이 기기에는 그 주소의 서버가 없음.
        static let hookScript = """
        (function () {
          var prefix = "\(GrokOAuth.redirectURI)";
          function report(address) {
            try { window.webkit.messageHandlers.\(handlerName).postMessage(String(address)); } catch (e) {}
          }
          var originalFetch = window.fetch;
          if (originalFetch) {
            window.fetch = function (input) {
              var address = (typeof Request !== "undefined" && input instanceof Request) ? input.url : String(input);
              if (address.indexOf(prefix) === 0) {
                report(address);
                return Promise.resolve(new Response("ok", { status: 200, headers: { "Content-Type": "text/html" } }));
              }
              return originalFetch.apply(this, arguments);
            };
          }
          var originalOpen = XMLHttpRequest.prototype.open;
          XMLHttpRequest.prototype.open = function (method, address) {
            if (String(address).indexOf(prefix) === 0) { report(address); }
            return originalOpen.apply(this, arguments);
          };
        })();
        """

        let attempt: GrokOAuth.Attempt
        private let onResult: (Result<ProviderCredential, GrokOAuthLoginError>) -> Void
        private var isFinished = false
        private weak var popup: WKWebView?
        weak var webView: WKWebView?

        init(attempt: GrokOAuth.Attempt, onResult: @escaping (Result<ProviderCredential, GrokOAuthLoginError>) -> Void) {
            self.attempt = attempt
            self.onResult = onResult
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let address = message.body as? String else { return }
            handle(address)
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            if let address = navigationAction.request.url?.absoluteString, handle(address) {
                decisionHandler(.cancel)
            } else {
                decisionHandler(.allow)
            }
        }

        /// 로그인 중 사이트가 연 새 창을 같은 화면 위에 띄움.
        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            popup?.removeFromSuperview()
            let child = WKWebView(frame: webView.bounds, configuration: configuration)
            child.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            child.navigationDelegate = self
            child.uiDelegate = self
            webView.addSubview(child)
            popup = child
            return child
        }

        func webViewDidClose(_ webView: WKWebView) {
            webView.removeFromSuperview()
            if popup === webView { popup = nil }
        }

        /// 돌아오는 주소면 처리하고 true를 돌려줌.
        @discardableResult
        private func handle(_ address: String) -> Bool {
            guard let result = GrokOAuth.callback(from: address, state: attempt.state) else { return false }
            guard !isFinished else { return true }
            isFinished = true
            popup?.removeFromSuperview()
            switch result {
            case .failed(let message):
                onResult(.failure(GrokOAuthLoginError(message: message)))
            case .code(let code):
                let verifier = attempt.verifier
                let deliver = onResult
                Task { @MainActor [weak self] in
                    do {
                        var credential = try await GrokOAuth.exchange(code: code, verifier: verifier)
                        if let session = await self?.webSession() {
                            credential.cookie = session.cookie
                            credential.userAgent = session.userAgent
                        }
                        deliver(.success(credential))
                    } catch {
                        deliver(.failure(GrokOAuthLoginError(message: String(localized: "토큰 수신 실패. 재시도 (\(error.localizedDescription))"))))
                    }
                }
            }
            return true
        }

        /// 방금 로그인한 x.ai 세션으로 grok.com 세션 쿠키를 받음. 무료 계정의 요청 수 한도 조회에 씀.
        /// 몇 초 안에 세션이 안 생기면 nil. 그래도 토큰 연결은 그대로 됨.
        @MainActor
        private func webSession() async -> (cookie: String, userAgent: String)? {
            guard let webView else { return nil }
            webView.alpha = 0
            webView.load(URLRequest(url: GrokWebLimits.sessionStart))
            let store = webView.configuration.websiteDataStore.httpCookieStore
            for _ in 0..<16 {
                try? await Task.sleep(nanoseconds: 500_000_000)
                let cookies = await store.allCookies().filter { CookieHeader.matches($0, host: GrokWebLimits.host) }
                guard cookies.contains(where: { $0.name == "sso" && !$0.value.isEmpty }) else { continue }
                let header = CookieHeader.make(cookies)
                guard !header.isEmpty else { return nil }
                let agent = (try? await webView.evaluateJavaScript("navigator.userAgent")) as? String
                return (header, agent.flatMap { $0.isEmpty ? nil : $0 } ?? WebIdentity.userAgent)
            }
            return nil
        }
    }
}

struct GrokOAuthLoginError: Error {
    let message: String
}

/// 웹 화면이 메시지 처리기를 강하게 잡아서 생기는 순환 참조를 끊음.
private final class WeakHandler: NSObject, WKScriptMessageHandler {
    private weak var target: WKScriptMessageHandler?

    init(_ target: WKScriptMessageHandler) {
        self.target = target
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(userContentController, didReceive: message)
    }
}
