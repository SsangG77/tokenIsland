import SwiftUI
import TokenIslandKit

/// 설정: 서비스 연결, 알림, Pro.
struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var loginTarget: LoginTarget?
    @State private var disconnectAccount: Account?
    @State private var renameAccount: Account?
    @State private var renameText = ""
    @State private var isShowingPro = false
    @State private var versionTaps = 0
    @State private var isAskingCode = false
    @State private var isAskingDeveloperOff = false
    @State private var isCodeWrong = false
    @State private var code = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ScreenTitle(
                        title: String(localized: "AI 서비스 연결"),
                        subtitle: String(localized: "사용 중인 구독 계정 로그인 시 남은 한도 표시")
                    )

                    VStack(spacing: 10) {
                        ForEach(Provider.shown) { provider in
                            let accounts = model.accounts.of(provider)
                            // 다른 기기에서 연결한 계정. iCloud로 이름만 넘어옴.
                            let pending = model.pendingAccounts.of(provider)
                            if accounts.isEmpty && pending.isEmpty {
                                ServiceRow(
                                    provider: provider,
                                    status: provider.connectHint,
                                    statusColor: Theme.text3,
                                    buttonTitle: String(localized: "연결"),
                                    isPrimary: true,
                                    isEnabled: true
                                ) {
                                    addAccount(provider)
                                }
                            } else {
                                // 연결된 서비스는 계정을 줄로 나열하고 아래에 계정 추가를 둠.
                                AccountGroup(
                                    provider: provider,
                                    accounts: accounts,
                                    pending: pending,
                                    showsAdd: !model.isAccountLimitReached(provider),
                                    status: { status($0) },
                                    statusColor: { statusColor($0) },
                                    onAdd: { addAccount(provider) },
                                    onRename: { account in
                                        renameText = account.name
                                        renameAccount = account
                                    },
                                    onRelogin: { loginTarget = LoginTarget(provider: provider, accountID: $0.id) },
                                    onDisconnect: { disconnectAccount = $0 },
                                    onLogin: { loginPending($0) },
                                    onDismiss: { model.dismissPending($0) }
                                )
                            }
                        }
                    }

                    PrivacyBox()

                    VStack(spacing: 8) {
                        SectionLabel(text: String(localized: "앱"))
                        VStack(spacing: 0) {
                            NavigationLink {
                                AlertsView()
                            } label: {
                                MenuRow(icon: "bell", title: String(localized: "알림"), detail: alertSummary)
                            }
                            Rectangle().fill(Theme.ink).frame(height: 2)
                            Button {
                                isShowingPro = true
                            } label: {
                                MenuRow(icon: "sparkles", title: "Pro", detail: model.isPro ? String(localized: "사용 중") : String(localized: "무료 사용 중"))
                            }
                        }
                        .buttonStyle(.plain)
                        .brutalPanel()
                    }

                    Text(model.isDeveloperMode ? String(localized: "TokenIsland \(appVersion), 개발자 모드") : "TokenIsland \(appVersion)")
                        .scaledFont(12, .medium)
                        .foregroundStyle(Theme.text4)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                        .onTapGesture { versionTapped() }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
            .background(Theme.background.ignoresSafeArea())
            .tabBarBottomInset()
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $loginTarget) { target in
                ProviderLoginSheet(provider: target.provider, accountID: target.accountID)
            }
            .alert("계정 이름", isPresented: Binding(
                get: { renameAccount != nil },
                set: { if !$0 { renameAccount = nil } }
            )) {
                TextField("예: 개인, 회사", text: $renameText)
                Button("저장") {
                    if let account = renameAccount { model.rename(account, to: renameText) }
                    renameAccount = nil
                }
                Button("취소", role: .cancel) { renameAccount = nil }
            } message: {
                Text("\(Account.nameLimit)자 이내. 사용량, 분석, 아일랜드에서 이 이름으로 구분")
            }
            .sheet(isPresented: $isShowingPro) {
                ProView()
            }
            .alert("개발자 모드", isPresented: $isAskingCode) {
                SecureField("숫자 비밀번호", text: $code)
                    .keyboardType(.numberPad)
                Button("확인") { submitCode() }
                Button("취소", role: .cancel) { code = "" }
            } message: {
                Text("숫자 비밀번호 입력")
            }
            .alert("비밀번호 불일치", isPresented: $isCodeWrong) {
                Button("확인", role: .cancel) {}
            }
            .alert("개발자 모드 종료", isPresented: $isAskingDeveloperOff) {
                Button("끄기", role: .destructive) { model.turnOffDeveloperMode() }
                Button("취소", role: .cancel) {}
            } message: {
                Text("유료 기능 다시 잠금")
            }
            .confirmationDialog(
                "\(disconnectAccount.map { model.label($0) } ?? "") 연결 해제 및 저장된 사용 기록 삭제",
                isPresented: Binding(
                    get: { disconnectAccount != nil },
                    set: { if !$0 { disconnectAccount = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("연결 해제", role: .destructive) {
                    if let account = disconnectAccount { model.disconnect(account) }
                    disconnectAccount = nil
                }
            }
        }
    }

    /// 버전 문구를 5번 누르면 개발자 모드 입력을 엶. TestFlight 빌드에서만 동작함.
    private func versionTapped() {
        guard BuildChannel.isTestFlight else { return }
        versionTaps += 1
        guard versionTaps >= 5 else { return }
        versionTaps = 0
        if model.isDeveloperMode {
            isAskingDeveloperOff = true
        } else {
            code = ""
            isAskingCode = true
        }
    }

    private func submitCode() {
        // 숫자만 받음.
        let digits = code.filter { $0.isASCII && $0.isNumber }
        let isValid = !code.isEmpty && digits == code
        code = ""
        if !(isValid && model.unlockDeveloperMode(code: digits)) {
            isCodeWrong = true
        }
    }

    /// 계정을 새로 추가함. 무료 계정 수를 넘으면 바로 페이월을 띄움.
    private func addAccount(_ provider: Provider) {
        if model.canAddAccount(provider) {
            loginTarget = LoginTarget(provider: provider, accountID: nil)
        } else {
            isShowingPro = true
        }
    }

    /// 다른 기기에서 넘어온 계정에 로그인함. 무료 계정 수를 넘으면 페이월을 띄움.
    private func loginPending(_ account: Account) {
        if model.canAddAccount(account.provider) {
            loginTarget = LoginTarget(provider: account.provider, accountID: account.id)
        } else {
            isShowingPro = true
        }
    }

    private func status(_ account: Account) -> String {
        if model.errors[account.id] != nil { return String(localized: "연결 완료, 조회 실패") }
        if model.noQuotaAccounts.contains(account.id) { return String(localized: "연결 완료, 무료 계정은 서비스의 사용량 미제공으로 조회 불가") }
        if let plan = model.snapshot(account: account)?.plan { return String(localized: "연결 완료, \(plan)") }
        return String(localized: "연결 완료")
    }

    private func statusColor(_ account: Account) -> Color {
        model.errors[account.id] == nil && !model.noQuotaAccounts.contains(account.id) ? Theme.good : Theme.warn
    }

    private var alertSummary: String {
        let alerts = model.alerts
        if alerts.thresholdEnabled { return "\(alerts.threshold)%" }
        if alerts.resetEnabled { return String(localized: "초기화 알림") }
        return alerts.forecastEnabled && model.isPro ? String(localized: "예측 알림") : "OFF"
    }

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "-"
        let build = info?["CFBundleVersion"] as? String ?? "-"
        return "\(version) (\(build))"
    }
}

private struct ServiceRow: View {
    let provider: Provider
    let status: String
    let statusColor: Color
    let buttonTitle: String
    let isPrimary: Bool
    let isEnabled: Bool
    let action: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            ProviderBadge(provider: provider, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(provider.displayName)
                    .scaledFont(16, .heavy)
                    .foregroundStyle(Theme.text)
                Text(status)
                    .scaledFont(12, .medium)
                    .foregroundStyle(statusColor)
            }
            Spacer(minLength: 8)
            Button(action: action) {
                Text(buttonTitle)
                    .scaledFont(14, .heavy)
                    .foregroundStyle(isPrimary ? Theme.onAccent : Theme.ink)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .brutalPanel(fill: isPrimary ? Theme.accent : Theme.card, shadow: isPrimary ? 3 : 0)
            }
            .buttonStyle(.plain)
            .disabled(!isEnabled)
            .opacity(isEnabled ? 1 : 0.45)
        }
        .padding(.leading, 16)
        .padding(.trailing, 14)
        .padding(.vertical, 14)
        .brutalPanel()
    }
}

/// 연결된 서비스 한 묶음. 계정 줄과 계정 추가 버튼.
private struct AccountGroup: View {
    let provider: Provider
    let accounts: [Account]
    /// 다른 기기에서 연결한 계정. 이 기기에서는 로그인이 필요함.
    let pending: [Account]
    /// 계정 수 상한에 닿으면 추가 버튼을 숨김.
    let showsAdd: Bool
    let status: (Account) -> String
    let statusColor: (Account) -> Color
    let onAdd: () -> Void
    let onRename: (Account) -> Void
    let onRelogin: (Account) -> Void
    let onDisconnect: (Account) -> Void
    let onLogin: (Account) -> Void
    let onDismiss: (Account) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                ProviderBadge(provider: provider, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(provider.displayName)
                        .scaledFont(16, .heavy)
                        .foregroundStyle(Theme.text)
                    Text("계정 \(accounts.count + pending.count)개")
                        .scaledFont(12, .medium)
                        .foregroundStyle(Theme.text3)
                }
                Spacer(minLength: 8)
            }
            .padding(.leading, 16)
            .padding(.trailing, 14)
            .padding(.vertical, 12)

            ForEach(accounts) { account in
                Rectangle().fill(Theme.ink).frame(height: 2)
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(account.name)
                            .scaledFont(15, .heavy)
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                        Text(status(account))
                            .scaledFont(12, .medium)
                            .foregroundStyle(statusColor(account))
                    }
                    Spacer(minLength: 8)
                    Menu {
                        Button("이름 바꾸기") { onRename(account) }
                        Button("다시 로그인") { onRelogin(account) }
                        Button("연결 해제", role: .destructive) { onDisconnect(account) }
                    } label: {
                        Text("관리")
                            .scaledFont(13, .heavy)
                            .foregroundStyle(Theme.ink)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 40)
                            .brutalPanel(fill: Theme.card, shadow: 0)
                    }
                    .accessibilityLabel("\(account.name) 관리")
                }
                .padding(.leading, 16)
                .padding(.trailing, 14)
                .padding(.vertical, 10)
            }

            ForEach(pending) { account in
                Rectangle().fill(Theme.ink).frame(height: 2)
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(account.name)
                            .scaledFont(15, .heavy)
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                        Text("다른 기기에서 연결한 계정, 로그인 필요")
                            .scaledFont(12, .medium)
                            .foregroundStyle(Theme.warn)
                    }
                    Spacer(minLength: 8)
                    Menu {
                        Button("로그인") { onLogin(account) }
                        Button("목록에서 지우기", role: .destructive) { onDismiss(account) }
                    } label: {
                        Text("관리")
                            .scaledFont(13, .heavy)
                            .foregroundStyle(Theme.ink)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 40)
                            .brutalPanel(fill: Theme.card, shadow: 0)
                    }
                    .accessibilityLabel("\(account.name) 관리")
                }
                .padding(.leading, 16)
                .padding(.trailing, 14)
                .padding(.vertical, 10)
            }

            if showsAdd {
                Rectangle().fill(Theme.ink).frame(height: 2)
                Button(action: onAdd) {
                    HStack(spacing: 6) {
                        Image(systemName: "plus")
                            .scaledFont(13, .black)
                        Text("계정 추가")
                            .scaledFont(14, .heavy)
                    }
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 46)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(provider.displayName) 계정 추가")
            }
        }
        .brutalPanel()
    }
}

private struct PrivacyBox: View {
    private let lines = [
        String(localized: "비밀번호는 저장하지 않는 구조"),
        String(localized: "로그인 세션과 API 키는 기기 Keychain에 암호화 저장"),
        String(localized: "사용량 조회 전용. 서버 미전송"),
        String(localized: "계정 이름과 설정만 iCloud 동기화. 로그인은 기기별 개별 진행"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "lock.shield")
                    .foregroundStyle(Theme.onAccent)
                Text("로그인 정보 보호")
                    .scaledFont(14, .heavy)
                    .foregroundStyle(Theme.onAccent)
            }
            VStack(alignment: .leading, spacing: 6) {
                ForEach(lines, id: \.self) { line in
                    HStack(alignment: .top, spacing: 8) {
                        Text("•")
                        Text(line)
                    }
                    .scaledFont(13, .medium)
                    .foregroundStyle(Theme.onAccent)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .brutalPanel(fill: Theme.info)
    }
}

private struct MenuRow: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .scaledFont(16, .medium)
                .foregroundStyle(Theme.text2)
                .frame(width: 24)
            Text(title)
                .scaledFont(15, .medium)
                .foregroundStyle(Theme.text)
            Spacer()
            Text(detail)
                .scaledFont(13, .medium)
                .foregroundStyle(Theme.text3)
            Image(systemName: "chevron.right")
                .scaledFont(12, .bold)
                .foregroundStyle(Theme.text4)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }
}
