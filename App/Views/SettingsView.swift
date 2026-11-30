import SwiftUI
import TokenIslandKit

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var isShowingClaudeLogin = false
    @State private var isConfirmingDisconnect = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        serviceLabel(.claude, status: model.isClaudeConnected ? "연결됨" : "연결 안 됨")
                        Spacer()
                        if model.isClaudeConnected {
                            Button("연결 해제", role: .destructive) { isConfirmingDisconnect = true }
                        } else {
                            Button("로그인") { isShowingClaudeLogin = true }
                        }
                    }
                    serviceLabel(.chatgpt, status: "준비 중")
                    serviceLabel(.gemini, status: "준비 중")
                } header: {
                    Text("AI 서비스")
                } footer: {
                    Text("비밀번호는 저장하지 않음. 로그인 세션 값만 이 기기의 Keychain에 보관하고, 사용량 조회에만 씀.")
                }

                Section("확인용") {
                    NavigationLink("Claude 사용량 응답 원문") {
                        RawResponseView(text: model.lastClaudeResponse)
                    }
                }
            }
            .buttonStyle(.borderless)
            .navigationTitle("설정")
            .sheet(isPresented: $isShowingClaudeLogin) {
                ClaudeLoginSheet()
            }
            .confirmationDialog("Claude 연결을 해제하고 저장된 사용 기록을 지움", isPresented: $isConfirmingDisconnect, titleVisibility: .visible) {
                Button("연결 해제", role: .destructive) { model.disconnectClaude() }
            }
        }
    }

    private func serviceLabel(_ provider: Provider, status: String) -> some View {
        HStack(spacing: 12) {
            Text(provider.initial)
                .font(.headline)
                .foregroundStyle(.black)
                .frame(width: 34, height: 34)
                .background(provider.tint, in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(provider.displayName)
                Text(status).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

/// 실제 계정 응답의 필드를 확인하는 화면. 사용량 수치만 들어 있음.
private struct RawResponseView: View {
    let text: String?

    var body: some View {
        ScrollView {
            Text(text ?? "아직 응답 없음. Claude를 연결하고 사용량 탭에서 새로고침.")
                .font(.system(.footnote, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
        }
        .navigationTitle("응답 원문")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let text {
                Button("복사") { UIPasteboard.general.string = text }
            }
        }
    }
}
