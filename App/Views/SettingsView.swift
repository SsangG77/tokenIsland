import SwiftUI
import TokenIslandKit
import UIKit

/// 설정: 서비스 연결, 알림, Pro, 확인용 화면.
struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var isShowingClaudeLogin = false
    @State private var isConfirmingDisconnect = false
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
                        ServiceRow(
                            provider: .claude,
                            status: claudeStatus,
                            statusColor: model.isClaudeConnected ? Theme.good : Theme.text3,
                            buttonTitle: model.isClaudeConnected ? "연결 해제" : "로그인",
                            isPrimary: !model.isClaudeConnected,
                            isEnabled: true
                        ) {
                            if model.isClaudeConnected {
                                isConfirmingDisconnect = true
                            } else {
                                isShowingClaudeLogin = true
                            }
                        }
                        ServiceRow(
                            provider: .chatgpt, status: "Plus, Pro 지원 준비 중", statusColor: Theme.text3,
                            buttonTitle: "준비 중", isPrimary: false, isEnabled: false
                        ) {}
                        ServiceRow(
                            provider: .gemini, status: "Google AI Pro, Ultra 지원 준비 중", statusColor: Theme.text3,
                            buttonTitle: "준비 중", isPrimary: false, isEnabled: false
                        ) {}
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
                            Divider().overlay(Theme.cardBorder)
                            Button {
                                isShowingPro = true
                            } label: {
                                MenuRow(icon: "sparkles", title: "Pro", detail: "출시 준비 중")
                            }
                            Divider().overlay(Theme.cardBorder)
                            NavigationLink {
                                RawResponseView(text: model.lastClaudeResponse)
                            } label: {
                                MenuRow(icon: "doc.text.magnifyingglass", title: "Claude 사용량 응답 원문", detail: "확인용")
                            }
                        }
                        .buttonStyle(.plain)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(Theme.cardBorder, lineWidth: 1)
                        )
                    }

                    Text("TokenIsland \(appVersion)")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.text4)
                        .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
            .background(Theme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $isShowingClaudeLogin) {
                ClaudeLoginSheet()
            }
            .sheet(isPresented: $isShowingPro) {
                ProView()
            }
            .confirmationDialog(
                "Claude 연결을 해제하고 저장된 사용 기록을 지움",
                isPresented: $isConfirmingDisconnect,
                titleVisibility: .visible
            ) {
                Button("연결 해제", role: .destructive) { model.disconnectClaude() }
            }
        }
    }

    private var claudeStatus: String {
        guard model.isClaudeConnected else { return "Pro, Max 지원" }
        if let plan = model.snapshot(for: .claude)?.plan { return "연결됨, \(plan)" }
        return "연결됨"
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
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Theme.text)
                Text(status)
                    .font(.system(size: 12))
                    .foregroundStyle(statusColor)
            }
            Spacer(minLength: 8)
            Button(action: action) {
                Text(buttonTitle)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(isPrimary ? Theme.background : Theme.text)
                    .padding(.horizontal, 16)
                    .frame(height: 44)
                    .background(isPrimary ? Theme.text : Color.clear, in: Capsule())
                    .overlay(Capsule().stroke(isPrimary ? Theme.text : Color(hex: 0x3A3A44), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(!isEnabled)
            .opacity(isEnabled ? 1 : 0.45)
        }
        .padding(.leading, 16)
        .padding(.trailing, 14)
        .padding(.vertical, 14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Theme.cardBorder, lineWidth: 1)
        )
    }
}

private struct PrivacyBox: View {
    private let lines = [
        "비밀번호는 저장하지 않음",
        "로그인 세션은 기기 Keychain에 암호화 저장",
        "사용량 조회에만 사용. 서버로 보내지 않음",
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "lock.shield")
                    .foregroundStyle(Color(hex: 0x9AB4FF))
                Text("로그인 정보 보호")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.text)
            }
            VStack(alignment: .leading, spacing: 6) {
                ForEach(lines, id: \.self) { line in
                    HStack(alignment: .top, spacing: 8) {
                        Text("•")
                        Text(line)
                    }
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.text2)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: 0x13161F), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color(hex: 0x252B3B), lineWidth: 1)
        )
    }
}

private struct MenuRow: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundStyle(Theme.text2)
                .frame(width: 24)
            Text(title)
                .font(.system(size: 15))
                .foregroundStyle(Theme.text)
            Spacer()
            Text(detail)
                .font(.system(size: 13))
                .foregroundStyle(Theme.text3)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.text4)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }
}

/// 실제 계정 응답의 필드를 확인하는 화면. 사용량 수치만 들어 있음.
private struct RawResponseView: View {
    let text: String?

    var body: some View {
        ScrollView {
            Text(text ?? "아직 응답 없음. Claude를 연결하고 사용량 탭에서 새로고침.")
                .font(.system(.footnote, design: .monospaced))
                .foregroundStyle(Theme.text2)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("응답 원문")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.background, for: .navigationBar)
        .toolbar {
            if let text {
                Button("복사") { UIPasteboard.general.string = text }
            }
        }
    }
}
