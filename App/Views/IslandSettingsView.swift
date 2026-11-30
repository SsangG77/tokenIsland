import SwiftUI
import TokenIslandKit

/// 다이나믹 아일랜드 왼쪽, 오른쪽에 보여 줄 AI와 한도 종류를 따로 고름.
struct IslandSettingsView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ScreenTitle(title: "다이나믹 아일랜드", subtitle: "쪽마다 AI와 한도 종류를 따로 선택")

                VStack(spacing: 10) {
                    IslandPreview(config: model.islandConfig, snapshots: model.snapshots)
                    Text(summary)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.text3)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 20)
                .padding(.bottom, 14)
                .background(Color(hex: 0x1A1A20), in: RoundedRectangle(cornerRadius: 22, style: .continuous))

                SlotPicker(title: "왼쪽", slot: $model.islandConfig.leading)
                SlotPicker(title: "오른쪽", slot: $model.islandConfig.trailing)

                VStack(alignment: .leading, spacing: 8) {
                    pickerLabel("표시 값")
                    HStack(spacing: 8) {
                        OptionButton(title: "사용률 %", isOn: model.islandConfig.valueMode == .percent) {
                            model.islandConfig.mode = .percent
                        }
                        OptionButton(title: "초기화까지 남은 시간", isOn: model.islandConfig.valueMode == .remaining) {
                            model.islandConfig.mode = .remaining
                        }
                    }
                }

                Toggle(isOn: $model.autoStartIsland) {
                    Text("한도 70% 넘으면 자동 시작")
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.text)
                }
                .tint(Provider.chatgpt.tint)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Theme.cardBorder, lineWidth: 1)
                )
                .padding(.top, 6)

                Button(model.isLiveActivityRunning ? "Live Activity 종료" : "Live Activity 시작") {
                    Task { await model.toggleLiveActivity() }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!model.canStartLiveActivity && !model.isLiveActivityRunning)

                if !model.canStartLiveActivity {
                    Text("고른 서비스의 사용량이 아직 없음. 서비스를 연결하거나 다른 서비스를 선택.")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.text4)
                } else if model.isShowingSampleData {
                    Text("서비스 연결 전에는 예시 값으로 시작함.")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.text4)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .background(Theme.background.ignoresSafeArea())
    }

    private func pickerLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(Theme.text2)
    }

    private var summary: String {
        let config = model.islandConfig
        if config.leading == config.trailing { return "양쪽이 같은 값임. 한쪽을 바꾸기 권장" }
        if config.leading.provider == config.trailing.provider { return "같은 AI의 세션과 주간을 나란히 표시" }
        return "서로 다른 AI를 나란히 표시"
    }
}

private struct SlotPicker: View {
    let title: String
    @Binding var slot: IslandSlot

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.text2)
            HStack(spacing: 8) {
                ForEach(Provider.allCases) { provider in
                    OptionButton(title: provider.displayName, isOn: slot.provider == provider, accent: provider.tint) {
                        slot.provider = provider
                    }
                }
            }
            HStack(spacing: 8) {
                OptionButton(title: "현재 세션 (5h)", isOn: slot.kind == .session, fillsWhenOn: true) {
                    slot.kind = .session
                }
                OptionButton(title: "주간 (7d)", isOn: slot.kind == .weekly, fillsWhenOn: true) {
                    slot.kind = .weekly
                }
            }
        }
    }
}

private struct IslandPreview: View {
    let config: IslandConfig
    let snapshots: [UsageSnapshot]

    var body: some View {
        HStack {
            side(config.leading, badgeFirst: true)
            Spacer(minLength: 24)
            side(config.trailing, badgeFirst: false)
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
                tag(slot)
                value(slot)
            } else {
                value(slot)
                tag(slot)
                ProviderBadge(provider: slot.provider, size: 18)
            }
        }
    }

    private func tag(_ slot: IslandSlot) -> some View {
        Text(slot.kind.shortTag)
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(Theme.text2)
    }

    private func value(_ slot: IslandSlot) -> some View {
        Text(valueText(slot))
            .font(.system(size: 14, weight: .heavy))
            .foregroundStyle(slot.provider.tint)
    }

    private func valueText(_ slot: IslandSlot) -> String {
        guard let window = snapshots.first(where: { $0.provider == slot.provider })?.window(slot.kind) else { return "--" }
        switch config.valueMode {
        case .percent: return "\(window.usedPercent)%"
        case .remaining: return UsageText.resetShort(window.resetsAt)
        }
    }
}
