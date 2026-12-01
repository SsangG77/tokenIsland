import SwiftUI
import TokenIslandKit

/// 다이나믹 아일랜드 왼쪽, 오른쪽에 보여 줄 AI, 한도 종류, 표시 값을 따로 고름.
struct IslandSettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var isAskingPro = false
    @State private var isShowingPro = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ScreenTitle(title: "다이나믹 아일랜드", subtitle: "쪽마다 AI, 한도 종류, 표시 값을 따로 선택")

                VStack(spacing: 10) {
                    IslandPreview(config: model.islandConfig, snapshots: model.snapshots, isRightLocked: !model.isPro)
                    Text(summary)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.text3)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 20)
                .padding(.bottom, 14)
                .brutalPanel(fill: Theme.accent)

                // 왼쪽, 오른쪽 설정을 두 열로 나란히 둠.
                HStack(alignment: .top, spacing: 12) {
                    SlotPicker(
                        title: "왼쪽", providers: Provider.shown, connected: model.connected,
                        fallback: model.islandConfig.valueMode, slot: $model.islandConfig.leading
                    )
                    .frame(maxWidth: .infinity, alignment: .top)
                    // 무료도 오른쪽을 똑같이 고르고 미리보기로 봄. 시작할 때 Pro를 안내함.
                    SlotPicker(
                        title: "오른쪽", providers: Provider.shown, connected: model.connected,
                        fallback: model.islandConfig.valueMode, slot: $model.islandConfig.trailing,
                        isProOnly: !model.isPro
                    )
                    .frame(maxWidth: .infinity, alignment: .top)
                }

                Toggle(isOn: $model.autoStartIsland) {
                    Text("한도 70% 넘으면 자동 시작")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Theme.text)
                }
                .tint(Theme.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .brutalPanel()
                .padding(.top, 6)

                Button(model.isLiveActivityRunning ? "Live Activity 종료" : "Live Activity 시작") {
                    if !model.isPro && !model.isLiveActivityRunning {
                        isAskingPro = true
                    } else {
                        Task { await model.toggleLiveActivity() }
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!model.canStartLiveActivity && !model.isLiveActivityRunning)

                if !model.canStartLiveActivity {
                    Text("고른 서비스의 사용량이 아직 없음. 서비스를 연결하거나 다른 서비스를 선택.")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.text4)
                } else if model.isShowingSampleData {
                    Text("서비스 연결 전에는 예시 값으로 시작함.")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.text4)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .background(Theme.background.ignoresSafeArea())
        .alert("오른쪽까지 쓰려면 Pro 필요", isPresented: $isAskingPro) {
            Button("Pro 보기") { isShowingPro = true }
            Button("왼쪽만 시작") { Task { await model.toggleLiveActivity() } }
            Button("취소", role: .cancel) {}
        } message: {
            Text("오른쪽 설정은 저장됨. 무료는 왼쪽 한 개만 표시함.")
        }
        .sheet(isPresented: $isShowingPro) {
            ProView()
        }
    }

    private var summary: String {
        let config = model.islandConfig
        if !model.isPro { return "오른쪽은 Pro에서 표시됨. 무료는 왼쪽만 나옴" }
        if config.leading == config.trailing { return "양쪽이 같은 값임. 한쪽을 바꾸기 권장" }
        if config.leading.provider == config.trailing.provider { return "같은 AI의 두 한도를 나란히 표시" }
        return "서로 다른 AI를 나란히 표시"
    }
}

private struct SlotPicker: View {
    let title: String
    /// 목록에 보여 줄 AI. 로그인 여부와 상관없이 전부 보여 줌.
    let providers: [Provider]
    /// 로그인된 AI. 목록에서 로그인 필요 표시에 씀.
    let connected: Set<Provider>
    /// 쪽별 선택이 없을 때 켜진 것으로 보여 줄 값.
    let fallback: IslandValueMode
    @Binding var slot: IslandSlot
    /// 유료에서만 실제로 표시되는 쪽. 제목 옆에 PRO 표시를 붙임.
    var isProOnly = false

    private var mode: IslandValueMode { slot.mode ?? fallback }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 15, weight: .black))
                    .foregroundStyle(Theme.text)
                if isProOnly { ProTag() }
            }
            heading("AI")
            PickList {
                ForEach(Array(providers.enumerated()), id: \.element) { index, provider in
                    if index > 0 { PickDivider() }
                    PickRow(
                        title: provider.displayName,
                        provider: provider,
                        needsLogin: !connected.contains(provider),
                        isOn: slot.provider == provider,
                        accent: provider.tint
                    ) {
                        // 고른 서비스에 없는 한도 종류면 대표 한도로 바꿈.
                        let kind = provider.kinds.contains(slot.kind) ? slot.kind : .session
                        slot = IslandSlot(provider: provider, kind: kind, mode: slot.mode)
                    }
                }
            }
            heading("한도")
            PickList {
                ForEach(Array(slot.provider.kinds.enumerated()), id: \.element) { index, kind in
                    if index > 0 { PickDivider() }
                    PickRow(title: slot.provider.title(kind), isOn: slot.kind == kind) {
                        slot.kind = kind
                    }
                }
            }
            heading("표시 값")
            PickList {
                PickRow(title: "사용률 %", isOn: mode == .percent) {
                    slot.mode = .percent
                }
                PickDivider()
                PickRow(title: "남은 시간", isOn: mode == .remaining) {
                    slot.mode = .remaining
                }
            }
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .heavy))
            .foregroundStyle(Theme.text3)
            .padding(.top, 4)
    }
}

/// 선택 목록의 테두리 상자.
private struct PickList<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            content
        }
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .brutalPanel(shadow: 0)
    }
}

private struct PickDivider: View {
    var body: some View {
        Rectangle().fill(Theme.ink).frame(height: 2)
    }
}

/// 선택 목록의 한 줄. 고른 줄은 색을 채우고 체크를 보여 줌.
private struct PickRow: View {
    let title: String
    var provider: Provider?
    /// 로그인 전인 AI. 자물쇠와 "로그인 필요"를 보여 줌.
    var needsLogin = false
    let isOn: Bool
    var accent: Color = Theme.accent
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let provider {
                    ProviderBadge(provider: provider, size: 22)
                        .opacity(needsLogin ? 0.45 : 1)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 14, weight: .black))
                        .foregroundStyle(needsLogin && !isOn ? Theme.text4 : Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if needsLogin {
                        HStack(spacing: 3) {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 9, weight: .heavy))
                            Text("로그인 필요")
                                .font(.system(size: 10, weight: .heavy))
                        }
                        .foregroundStyle(isOn ? Theme.ink : Theme.warn)
                    }
                }
                Spacer(minLength: 2)
                if isOn {
                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .black))
                        .foregroundStyle(Theme.ink)
                }
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(isOn ? accent : Theme.card)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(needsLogin ? "\(title), 로그인 필요" : title)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct IslandPreview: View {
    let config: IslandConfig
    let snapshots: [UsageSnapshot]
    /// 무료. 오른쪽 값은 보이지만 자물쇠를 붙임.
    let isRightLocked: Bool

    var body: some View {
        HStack {
            side(config.leading, badgeFirst: true)
            Spacer(minLength: 24)
            if isRightLocked {
                Image(systemName: "lock.fill")
                    .font(.system(size: 10, weight: .heavy))
                    .foregroundStyle(Color.white.opacity(0.7))
            }
            side(config.trailing, badgeFirst: false)
                .opacity(isRightLocked ? 0.6 : 1)
        }
        .padding(.horizontal, 12)
        .frame(width: 290, height: 37)
        .background(Color.black, in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("미리보기")
    }

    private func side(_ slot: IslandSlot, badgeFirst: Bool) -> some View {
        HStack(spacing: 5) {
            if badgeFirst {
                ProviderBadge(provider: slot.provider, size: 18)
                value(slot)
            } else {
                value(slot)
                ProviderBadge(provider: slot.provider, size: 18)
            }
        }
    }

    private func value(_ slot: IslandSlot) -> some View {
        Text(valueText(slot))
            .font(.system(size: 14, weight: .black))
            .foregroundStyle(slot.provider.tint)
    }

    private func valueText(_ slot: IslandSlot) -> String {
        guard let window = snapshots.first(where: { $0.provider == slot.provider })?.window(slot.kind) else { return "--" }
        switch config.valueMode(for: slot) {
        case .percent: return "\(window.usedPercent)%"
        case .remaining: return UsageText.resetShort(window.resetsAt)
        }
    }
}
