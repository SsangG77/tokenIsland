import SwiftUI
import WebKit

/// claude.ai 로그인 화면. 로그인되면 세션 쿠키를 받아 연결함.
struct ClaudeLoginSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var isConnecting = false
    @State private var manualKey = ""
    @State private var isShowingManualEntry = false
    @State private var failureMessage: String?

    var body: some View {
        NavigationStack {
            ClaudeWebLoginView { sessionKey in
                connect(sessionKey)
            }
            .ignoresSafeArea(edges: .bottom)
            .overlay {
                if isConnecting {
                    ProgressView("연결 중")
                        .padding(24)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
            .navigationTitle("Claude 로그인")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("닫기") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("직접 입력") { isShowingManualEntry = true }
                }
            }
            .alert("세션 값 직접 입력", isPresented: $isShowingManualEntry) {
                SecureField("sessionKey", text: $manualKey)
                Button("연결") { connect(manualKey) }
                Button("취소", role: .cancel) { manualKey = "" }
            } message: {
                Text("앱 안 로그인이 막힐 때만 사용. 브라우저에서 claude.ai 쿠키의 sessionKey 값을 붙여 넣음.")
            }
            .alert("연결 실패", isPresented: .constant(failureMessage != nil)) {
                Button("확인") { failureMessage = nil }
            } message: {
                Text(failureMessage ?? "")
            }
        }
    }

    private func connect(_ sessionKey: String) {
        guard !isConnecting else { return }
        isConnecting = true
        Task {
            let saved = await model.connectClaude(sessionKey: sessionKey)
            isConnecting = false
            manualKey = ""
            if saved {
                dismiss()
            } else {
                failureMessage = "세션 값을 저장하지 못함. 값을 다시 확인."
            }
        }
    }
}

/// 로그인 정보가 앱에 남지 않게 임시 저장소를 쓰는 웹 화면.
private struct ClaudeWebLoginView: UIViewRepresentable {
    let onSessionKey: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onSessionKey: onSessionKey)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        configuration.websiteDataStore.httpCookieStore.add(context.coordinator)
        if let url = URL(string: "https://claude.ai/login") {
            webView.load(URLRequest(url: url))
        }
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.configuration.websiteDataStore.httpCookieStore.remove(coordinator)
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKHTTPCookieStoreObserver {
        private let onSessionKey: (String) -> Void
        private var isDelivered = false

        init(onSessionKey: @escaping (String) -> Void) {
            self.onSessionKey = onSessionKey
        }

        func cookiesDidChange(in cookieStore: WKHTTPCookieStore) {
            check(cookieStore)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            check(webView.configuration.websiteDataStore.httpCookieStore)
        }

        private func check(_ cookieStore: WKHTTPCookieStore) {
            cookieStore.getAllCookies { [weak self] cookies in
                guard let self, !self.isDelivered,
                      let cookie = cookies.first(where: { $0.name == "sessionKey" && $0.domain.hasSuffix("claude.ai") }),
                      !cookie.value.isEmpty else { return }
                self.isDelivered = true
                self.onSessionKey(cookie.value)
            }
        }
    }
}
