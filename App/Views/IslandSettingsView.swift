import SwiftUI
import TokenIslandKit

/// 다이나믹 아일랜드 왼쪽, 오른쪽에 보여 줄 AI와 한도 종류를 따로 고름.
struct IslandSettingsView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    IslandPreview(config: model.islandConfig, snapshots: model.snapshots)
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                } footer: {
                    Text(summary)
                }

                SlotSection(title: "왼쪽", slot: $model.islandConfig.leading)
                SlotSection(title: "오른쪽", slot: $model.islandConfig.trailing)

                Section {
                    Button(model.isLiveActivityRunning ? "Live Activity 종료" : "Live Activity 시작") {
                        Task { await model.toggleLiveActivity() }
                    }
                    .disabled(!canStart && !model.isLiveActivityRunning)
                } footer: {
                    if !canStart {
                        Text("고른 서비스의 사용량이 아직 없음. 서비스를 연결하거나 다른 서비스를 선택.")
                    }
                }
            }
            .navigationTitle("다이나믹 아일랜드")
        }
    }

    private var canStart: Bool {
        LiveActivityController.contentState(snapshots: model.snapshots, config: model.islandConfig) != nil
    }

    private var summary: String {
        let config = model.islandConfig
        if config.leading == config.trailing { return "양쪽이 같은 값임. 한쪽을 바꾸기 권장." }
        if config.leading.provider == config.trailing.provider { return "같은 AI의 세션과 주간을 나란히 표시." }
        return "서로 다른 AI를 나란히 표시."
    }
}

private struct SlotSection: View {
    let title: String
    @Binding var slot: IslandSlot

    var body: some View {
        Section(title) {
            Picker("AI", selection: $slot.provider) {
                ForEach(Provider.allCases) { provider in
                    Text(provider.displayName).tag(provider)
                }
            }
            .pickerStyle(.segmented)

            Picker("한도 종류", selection: $slot.kind) {
                Text("현재 세션 (5h)").tag(LimitKind.session)
                Text("주간 (7d)").tag(LimitKind.weekly)
            }
            .pickerStyle(.segmented)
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
        .background(.black, in: Capsule())
        .overlay(Capsule().stroke(.white.opacity(0.15)))
        .accessibilityElement(children: .combine)
    }

    private func side(_ slot: IslandSlot, badgeFirst: Bool) -> some View {
        let window = snapshots.first { $0.provider == slot.provider }?.window(slot.kind)
        return HStack(spacing: 5) {
            if badgeFirst { badge(slot.provider) }
            Text(slot.kind.shortTag)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.secondary)
            Text(window.map { "\($0.usedPercent)%" } ?? "--")
                .font(.system(size: 14, weight: .heavy))
                .foregroundStyle(slot.provider.tint)
            if !badgeFirst { badge(slot.provider) }
        }
    }

    private func badge(_ provider: Provider) -> some View {
        Text(provider.initial)
            .font(.system(size: 10, weight: .heavy))
            .foregroundStyle(.black)
            .frame(width: 18, height: 18)
            .background(provider.tint, in: RoundedRectangle(cornerRadius: 6))
    }
}
