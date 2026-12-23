import SwiftUI
import TokenIslandKit
import WebKit

/// 로그인 화면을 열 대상. `accountID`가 nil이면 새 계정 추가, 있으면 그 계정 다시 로그인.
struct LoginTarget: Identifiable {
    let provider: Provider
    var accountID: String?

    var id: String { accountID ?? "new.\(provider.rawValue)" }
}

/// 서비스 연결 화면. 웹 로그인이면 로그인 뒤 세션 쿠키를 받아 연결하고, API 키 방식이면 키를 입력받음. Grok은 OAuth 승인으로 토큰을 받음.
/// 로그인 화면은 매번 빈 세션으로 열려서, 같은 서비스의 다른 계정으로 바로 로그인할 수 있음.
struct ProviderLoginSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let provider: Provider
    /// 다시 로그인할 계정. nil이면 새 계정을 추가함.
    var accountID: String? = nil

    @State private var isConnecting = false
    @State private var manualText = ""
    @State private var isShowingManualEntry = false
    @State private var failureMessage: String?
    @State private var captureRequest = 0
    @State private var isShowingPro = false
    @State private var oauthAttempt = 0

    var body: some View {
        NavigationStack {
            content
                .overlay {
                    if isConnecting {
                        ProgressView("연결 중")
                            .padding(24)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                    }
                }
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("닫기") { dismiss() }
                    }
                    if isWeb {
                        ToolbarItemGroup(placement: .primaryAction) {
                            Button("직접 입력") { isShowingManualEntry = true }
                            Button("완료") { captureRequest += 1 }
                        }
                    }
                }
                .alert("쿠키 직접 입력", isPresented: $isShowingManualEntry) {
                    SecureField("Cookie", text: $manualText)
                    Button("연결") { connectManual() }
                    Button("취소", role: .cancel) { manualText = "" }
                } message: {
                    Text(manualHelp)
                }
                .alert("연결 실패", isPresented: .constant(failureMessage != nil)) {
                    Button("확인") { failureMessage = nil }
                } message: {
                    Text(failureMessage ?? "")
                }
        }
    }

    /// 이미 연결된 서비스에 계정을 더 넣는 중인지.
    private var isAdding: Bool { accountID == nil && model.isConnected(provider) }

    private var title: String {
        if let accountID {
            // 다른 기기에서 넘어온 계정은 이 기기에서 처음 로그인함.
            return model.pendingAccounts.find(accountID) != nil ? String(localized: "\(provider.displayName) 로그인") : String(localized: "\(provider.displayName) 다시 로그인")
        }
        return isAdding ? String(localized: "\(provider.displayName) 계정 추가") : String(localized: "\(provider.displayName) 연결")
    }

    /// 로그인 화면을 열 수 있는지. 다시 로그인은 항상 되고, 새 계정은 무료 계정 수 안에서만.
    private var canLogin: Bool { accountID != nil || model.canAddAccount(provider) }

    private var isWeb: Bool {
        guard canLogin else { return false }
        if case .web = provider.connectMethod { return true }
        return false
    }

    private var manualHelp: String {
        provider == .claude
            ? String(localized: "앱 안 로그인이 막힌 경우에만 사용. 브라우저에서 claude.ai 쿠키의 sessionKey 값 붙여넣기")
            : String(localized: "앱 안 로그인이 막힌 경우에만 사용. 브라우저에서 이 서비스로 가는 요청의 Cookie 헤더 값 붙여넣기")
    }

    @ViewBuilder
    private var content: some View {
        if canLogin {
            loginContent
        } else {
            // 연결 직전 화면. 한 단계만 남았다는 것을 보여 주고 Pro를 안내함.
            VStack(spacing: 16) {
                ProviderBadge(provider: provider, size: 72)
                    .padding(.top, 24)
                Text("\(provider.displayName) 연결까지 한 단계 전")
                    .scaledFont(22, .black)
                    .foregroundStyle(Theme.text)
                    .multilineTextAlignment(.center)
                Text("무료는 계정 \(AppModel.freeConnectionLimit)개까지 연결 가능. Pro는 \(provider.displayName)도 즉시 연결 가능")
                    .scaledFont(14, .medium)
                    .foregroundStyle(Theme.text2)
                    .multilineTextAlignment(.center)
                Button("Pro로 \(provider.displayName) 연결") { isShowingPro = true }
                    .buttonStyle(PrimaryButtonStyle())
                Text("또는 설정에서 연결 하나 해제 후 재시도")
                    .scaledFont(12, .medium)
                    .foregroundStyle(Theme.text4)
                Spacer()
            }
            .padding(20)
            .frame(maxWidth: .infinity)
            .background(Theme.background.ignoresSafeArea())
            .sheet(isPresented: $isShowingPro) {
                ProView()
            }
        }
    }

    @ViewBuilder
    private var loginContent: some View {
        switch provider.connectMethod {
        case .web(let login):
            VStack(spacing: 0) {
                Text(isAdding
                    ? String(localized: "추가할 계정으로 로그인. 이미 연결한 계정은 그대로 유지. 연결이 안 되면 로그인 뒤 오른쪽 위 완료 버튼 선택. 패스키는 앱 안에서 사용 불가")
                    : String(localized: "로그인 시 자동 연결. 연결이 안 되면 로그인 뒤 오른쪽 위 완료 버튼 선택. 패스키는 앱 안에서 사용 불가. 2단계 인증은 \"다른 방법 시도\" 선택"))
                    .scaledFont(12, .medium)
                    .foregroundStyle(Theme.onAccent)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Theme.accent)
                WebLoginView(login: login, captureRequest: captureRequest) { credential in
                    if let credential {
                        connect(credential)
                    } else {
                        failureMessage = String(localized: "로그인 쿠키 미확인. 로그인 완료 후 다시 완료 버튼 선택")
                    }
                }
            }
            .ignoresSafeArea(edges: .bottom)
        case .apiKey(let help):
            APIKeyForm(provider: provider, help: help) { key in
                connect(ProviderCredential(cookie: nil, token: key, userAgent: nil))
            }
        case .grokOAuth:
            VStack(spacing: 0) {
                Text("Grok 계정(X, Google, 이메일 등)으로 로그인 후 접근 허용 시 자동 연결. 받은 토큰은 이 기기 Keychain에만 저장하며 사용량 조회 전용. 패스키는 앱 안에서 사용 불가")
                    .scaledFont(12, .medium)
                    .foregroundStyle(Theme.onAccent)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Theme.accent)
                // 실패하면 새 로그인 요청으로 화면을 다시 엶.
                GrokOAuthLoginView { result in
                    switch result {
                    case .success(let credential): connect(credential)
                    case .failure(let error):
                        failureMessage = error.message
                        oauthAttempt += 1
                    }
                }
                .id(oauthAttempt)
            }
            .ignoresSafeArea(edges: .bottom)
        }
    }

    private func connectManual() {
        let text = manualText.trimmingCharacters(in: .whitespacesAndNewlines)
        manualText = ""
        // Claude는 sessionKey 값만 붙여 넣어도 됨.
        let header = provider == .claude && !text.contains("=") ? "sessionKey=\(text)" : text
        guard let cookie = CookieHeader.clean(header) else {
            failureMessage = String(localized: "쿠키 값 사용 불가. 값 재확인")
            return
        }
        connect(ProviderCredential(cookie: cookie, token: nil, userAgent: nil))
    }

    private func connect(_ credential: ProviderCredential) {
        guard !isConnecting else { return }
        isConnecting = true
        Task {
            let saved = await model.connect(provider, credential: credential, accountID: accountID)
            isConnecting = false
            if saved {
                dismiss()
            } else {
                failureMessage = String(localized: "연결 값 저장 실패. 재시도")
            }
        }
    }
}

private struct APIKeyForm: View {
    let provider: Provider
    let help: String
    let onSubmit: (String) -> Void
    @State private var key = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(help)
                    .scaledFont(14, .medium)
                    .foregroundStyle(Theme.text2)
                SecureField("API 키", text: $key)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .scaledFont(15, design: .monospaced)
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 48)
                    .brutalPanel()
                Button("연결") {
                    onSubmit(trimmed)
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!isValid)
                Text("키는 이 기기 Keychain에만 저장하며 \(provider.displayName) 사용량 조회 전용")
                    .scaledFont(12, .medium)
                    .foregroundStyle(Theme.text3)
            }
            .padding(20)
        }
        .background(Theme.background.ignoresSafeArea())
    }

    private var trimmed: String { key.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// 헤더에 넣을 수 있는 문자만 허용.
    private var isValid: Bool {
        !trimmed.isEmpty && trimmed.unicodeScalars.allSatisfy { $0.isASCII && $0.value > 0x20 && $0.value != 0x7F }
    }
}

/// 로그인 정보가 앱에 남지 않게 임시 저장소를 쓰는 웹 화면.
private struct WebLoginView: UIViewRepresentable {
    let login: WebLogin
    /// 값이 바뀌면 지금 있는 쿠키로 바로 연결을 시도함.
    let captureRequest: Int
    let onCredential: (ProviderCredential?) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(login: login, onCredential: onCredential)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        // 일부 서비스는 앱 안 웹 화면의 기본 표시를 막음. 기기의 실제 표시에 Safari 표시만 붙임.
        // 버전을 고정해서 쓰면 실제 기기와 달라 로그인 검사에서 걸림.
        configuration.applicationNameForUserAgent = WebIdentity.safariSuffix
        // Google 로그인 같은 새 창 로그인을 허용함.
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        context.coordinator.webView = webView
        configuration.websiteDataStore.httpCookieStore.add(context.coordinator)
        if let url = URL(string: login.start) {
            webView.load(URLRequest(url: url))
        }
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        if context.coordinator.handledRequest != captureRequest {
            context.coordinator.handledRequest = captureRequest
            context.coordinator.check(force: true)
        }
    }

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.configuration.websiteDataStore.httpCookieStore.remove(coordinator)
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKHTTPCookieStoreObserver {
        private let login: WebLogin
        private let onCredential: (ProviderCredential?) -> Void
        private var isDelivered = false
        weak var webView: WKWebView?
        /// 로그인 중 사이트가 연 새 창.
        private weak var popup: WKWebView?
        var handledRequest = 0

        init(login: WebLogin, onCredential: @escaping (ProviderCredential?) -> Void) {
            self.login = login
            self.onCredential = onCredential
        }

        func cookiesDidChange(in cookieStore: WKHTTPCookieStore) {
            check(force: false)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            check(force: false)
        }

        /// 사이트가 새 창을 열면 같은 화면 위에 띄움. 새 창을 막으면 Google 로그인 등이 오류로 끝남.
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

        /// 로그인 쿠키가 있으면 연결 값을 넘김. `force`면 로그인 확인 없이 지금 쿠키로 시도함.
        func check(force: Bool) {
            guard let webView, !isDelivered else { return }
            let pageHost = (webView.url?.host ?? "").lowercased()
            let login = self.login
            webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { [weak self] cookies in
                guard let self, !self.isDelivered else { return }
                var matching = cookies.filter { CookieHeader.matches($0, host: login.host) }
                let hasSession = matching.contains { cookie in
                    !cookie.value.isEmpty && login.sessionCookies.contains { cookie.name.hasPrefix($0) }
                }
                let isOnSite = pageHost == login.host || pageHost.hasSuffix("." + login.host)
                if let keepOnly = login.keepOnly {
                    matching = matching.filter { keepOnly.contains($0.name) }
                }
                let header = CookieHeader.make(matching)
                let isReady = force ? !header.isEmpty : (hasSession && isOnSite && !header.isEmpty)
                guard isReady else {
                    if force { self.onCredential(nil) }
                    return
                }
                self.isDelivered = true
                self.popup?.removeFromSuperview()
                // 조회 요청도 로그인한 화면과 같은 표시를 씀.
                let deliver = self.onCredential
                webView.evaluateJavaScript("navigator.userAgent") { value, _ in
                    let agent = (value as? String).flatMap { $0.isEmpty ? nil : $0 } ?? WebIdentity.userAgent
                    deliver(ProviderCredential(cookie: header, token: nil, userAgent: agent))
                }
            }
        }
    }
}
