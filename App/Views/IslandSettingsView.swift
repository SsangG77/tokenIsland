import SwiftUI
import TokenIslandKit

/// 다이나믹 아일랜드 왼쪽, 오른쪽에 보여 줄 AI, 한도 종류, 표시 값을 따로 고름.
struct IslandSettingsView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ScreenTitle(title: "다이나믹 아일랜드", subtitle: "쪽마다 AI, 한도 종류, 표시 값을 따로 선택")

                VStack(spacing: 10) {
                    IslandPreview(config: model.islandConfig, snapshots: model.snapshots, single: !model.isPro)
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
                        title: "왼쪽", providers: model.visibleProviders,
                        fallback: model.islandConfig.valueMode, slot: $model.islandConfig.leading
                    )
                    .frame(maxWidth: .infinity, alignment: .top)
                    if model.isPro {
                        SlotPicker(
                            title: "오른쪽", providers: model.visibleProviders,
                            fallback: model.islandConfig.valueMode, slot: $model.islandConfig.trailing
                        )
                        .frame(maxWidth: .infinity, alignment: .top)
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("오른쪽")
                                .font(.system(size: 13, weight: .heavy))
                                .foregroundStyle(Theme.text2)
                            ProLockNote(text: "Pro에서 사용 가능")
                            Text("무료는 왼쪽 한 개만 표시함.")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Theme.text3)
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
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
                    Task { await model.toggleLiveActivity() }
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
    }

    private var summary: String {
        let config = model.islandConfig
        if !model.isPro { return "무료는 왼쪽 한 개만 표시" }
        if config.leading == config.trailing { return "양쪽이 같은 값임. 한쪽을 바꾸기 권장" }
        if config.leading.provider == config.trailing.provider { return "같은 AI의 두 한도를 나란히 표시" }
        return "서로 다른 AI를 나란히 표시"
    }
}

private struct SlotPicker: View {
    let title: String
    let providers: [Provider]
    /// 쪽별 선택이 없을 때 켜진 것으로 보여 줄 값.
    let fallback: IslandValueMode
    @Binding var slot: IslandSlot

    private var mode: IslandValueMode { slot.mode ?? fallback }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .heavy))
                .foregroundStyle(Theme.text2)
            // 열 너비가 좁아서 선택지를 세로로 쌓음.
            VStack(spacing: 8) {
                ForEach(providers) { provider in
                    providerButton(provider)
                }
            }
            Text("한도 종류")
                .font(.system(size: 12, weight: .heavy))
                .foregroundStyle(Theme.text3)
                .padding(.top, 4)
            VStack(spacing: 8) {
                ForEach(slot.provider.kinds, id: \.self) { kind in
                    OptionButton(
                        title: "\(slot.provider.title(kind)) (\(slot.provider.tag(kind)))",
                        isOn: slot.kind == kind,
                        fillsWhenOn: true
                    ) {
                        slot.kind = kind
                    }
                }
            }
            Text("표시 값")
                .font(.system(size: 12, weight: .heavy))
                .foregroundStyle(Theme.text3)
                .padding(.top, 4)
            VStack(spacing: 8) {
                OptionButton(title: "사용률 %", isOn: mode == .percent) {
                    slot.mode = .percent
                }
                OptionButton(title: "남은 시간", isOn: mode == .remaining) {
                    slot.mode = .remaining
                }
            }
        }
    }

    private func providerButton(_ provider: Provider) -> some View {
        OptionButton(title: provider.displayName, isOn: slot.provider == provider, accent: provider.tint) {
            // 고른 서비스에 없는 한도 종류면 대표 한도로 바꿈.
            let kind = provider.kinds.contains(slot.kind) ? slot.kind : .session
            slot = IslandSlot(provider: provider, kind: kind, mode: slot.mode)
        }
    }
}

private struct IslandPreview: View {
    let config: IslandConfig
    let snapshots: [UsageSnapshot]
    let single: Bool

    var body: some View {
        HStack {
            side(config.leading, badgeFirst: true)
            Spacer(minLength: 24)
            if !single {
                side(config.trailing, badgeFirst: false)
            }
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
