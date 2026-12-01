import SwiftUI
import TokenIslandKit

/// 설정: 서비스 연결, 알림, Pro.
struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var loginProvider: Provider?
    @State private var disconnectProvider: Provider?
    @State private var isShowingPro = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ScreenTitle(
                        title: "AI 서비스 연결",
                        subtitle: "사용 중인 구독 계정에 로그인하면 남은 한도를 보여 줌."
                    )

                    VStack(spacing: 10) {
                        ForEach(Provider.shown) { provider in
                            let isOn = model.isConnected(provider)
                            ServiceRow(
                                provider: provider,
                                status: status(provider),
                                statusColor: statusColor(provider),
                                buttonTitle: isOn ? "연결 해제" : "연결",
                                isPrimary: !isOn,
                                isEnabled: true
                            ) {
                                if isOn {
                                    disconnectProvider = provider
                                } else {
                                    loginProvider = provider
                                }
                            }
                        }
                    }

                    PrivacyBox()

                    VStack(spacing: 8) {
                        SectionLabel(text: "앱")
                        VStack(spacing: 0) {
                            NavigationLink {
                                AlertsView()
                            } label: {
                                MenuRow(icon: "bell", title: "알림", detail: alertSummary)
                            }
                            Rectangle().fill(Theme.ink).frame(height: 2)
                            Button {
                                isShowingPro = true
                            } label: {
                                MenuRow(icon: "sparkles", title: "Pro", detail: "출시 준비 중")
                            }
                        }
                        .buttonStyle(.plain)
                        .brutalPanel()
                    }

                    Text("TokenIsland \(appVersion)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.text4)
                        .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
            .background(Theme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $loginProvider) { provider in
                ProviderLoginSheet(provider: provider)
            }
            .sheet(isPresented: $isShowingPro) {
                ProView()
            }
            .confirmationDialog(
                "\(disconnectProvider?.displayName ?? "") 연결을 해제하고 저장된 사용 기록을 지움",
                isPresented: Binding(
                    get: { disconnectProvider != nil },
                    set: { if !$0 { disconnectProvider = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("연결 해제", role: .destructive) {
                    if let provider = disconnectProvider { model.disconnect(provider) }
                    disconnectProvider = nil
                }
            }
        }
    }

    private func status(_ provider: Provider) -> String {
        guard model.isConnected(provider) else { return provider.connectHint }
        if model.errors[provider] != nil { return "연결됨, 조회 실패" }
        if let plan = model.snapshot(for: provider)?.plan { return "연결됨, \(plan)" }
        return "연결됨"
    }

    private func statusColor(_ provider: Provider) -> Color {
        guard model.isConnected(provider) else { return Theme.text3 }
        return model.errors[provider] == nil ? Theme.good : Theme.warn
    }

    private var alertSummary: String {
        let alerts = model.alerts
        if alerts.thresholdEnabled { return "\(alerts.threshold)%" }
        return alerts.resetEnabled ? "초기화 알림" : "꺼짐"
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
                    .font(.system(size: 16, weight: .heavy))
                    .foregroundStyle(Theme.text)
                Text(status)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(statusColor)
            }
            Spacer(minLength: 8)
            Button(action: action) {
                Text(buttonTitle)
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 16)
                    .frame(height: 44)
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

private struct PrivacyBox: View {
    private let lines = [
        "비밀번호는 저장하지 않음",
        "로그인 세션과 API 키는 기기 Keychain에 암호화 저장",
        "사용량 조회에만 사용. 서버로 보내지 않음",
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "lock.shield")
                    .foregroundStyle(Theme.ink)
                Text("로그인 정보 보호")
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundStyle(Theme.text)
            }
            VStack(alignment: .leading, spacing: 6) {
                ForEach(lines, id: \.self) { line in
                    HStack(alignment: .top, spacing: 8) {
                        Text("•")
                        Text(line)
                    }
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.text2)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .brutalPanel(fill: Color(hex: 0xA5D8FF))
    }
}

private struct MenuRow: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Theme.text2)
                .frame(width: 24)
            Text(title)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Theme.text)
            Spacer()
            Text(detail)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.text3)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Theme.text4)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }
}
