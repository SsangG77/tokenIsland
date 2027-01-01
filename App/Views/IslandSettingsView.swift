import SwiftUI
import TokenIslandKit

/// 다이나믹 아일랜드 왼쪽, 오른쪽에 보여 줄 AI, 한도 종류, 표시 값을 따로 고름.
struct IslandSettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var isShowingPro = false
    /// 꾹 눌렀을 때 화면에서 고르고 있는 칸 (0 왼쪽, 1 가운데, 2 오른쪽).
    @State private var expandedIndex = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ScreenTitle(title: String(localized: "다이나믹 아일랜드"), subtitle: String(localized: "쪽마다 AI, 한도 종류, 표시 값 개별 선택"))

                SectionHeading(title: String(localized: "접혀 있을 때 표시 항목"))

                VStack(spacing: 10) {
                    IslandPreview(config: model.islandConfig, snapshots: model.snapshots, accounts: model.displayAccounts, isRightLocked: !model.isPro)
                    Text(summary)
                        .scaledFont(12, .medium)
                        .foregroundStyle(Theme.onAccent)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 20)
                .padding(.bottom, 14)
                .brutalPanel(fill: Theme.accent)

                // 무료 사용자에게만 보이는 광고. 미리보기 판 바로 아래.
                NativeAdCard(placement: .island)

                // 왼쪽, 오른쪽 설정을 두 열로 나란히 둠.
                HStack(alignment: .top, spacing: 12) {
                    SlotPicker(
                        title: String(localized: "왼쪽"), providers: Provider.shown, connected: model.available, accounts: model.displayAccounts,
                        fallback: model.islandConfig.valueMode, slot: $model.islandConfig.leading
                    )
                    .frame(maxWidth: .infinity, alignment: .top)
                    // 무료도 오른쪽 목록이 그대로 보임. 누르는 순간 페이월을 띄움.
                    SlotPicker(
                        title: String(localized: "오른쪽"), providers: Provider.shown, connected: model.available, accounts: model.displayAccounts,
                        fallback: model.islandConfig.valueMode, slot: $model.islandConfig.trailing,
                        isProOnly: !model.isPro
                    )
                    .frame(maxWidth: .infinity, alignment: .top)
                    .overlay {
                        if !model.isPro {
                            Color.clear
                                .contentShape(Rectangle())
                                .onTapGesture { isShowingPro = true }
                                .accessibilityLabel("오른쪽 설정, Pro 필요")
                                .accessibilityAddTraits(.isButton)
                        }
                    }
                }

                expandedSection

                Toggle(isOn: $model.autoStartIsland) {
                    Text(String(localized: "한도 70% 초과 시 자동 시작"))
                        .scaledFont(14, .medium)
                        .foregroundStyle(Theme.text)
                }
                .tint(Theme.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .brutalPanel()
                .padding(.top, 6)

                Button(model.isLiveActivityRunning ? String(localized: "Live Activity 종료") : String(localized: "Live Activity 시작")) {
                    Task { await model.toggleLiveActivity() }
                }
                .buttonStyle(PrimaryButtonStyle())

                if model.isShowingSampleData {
                    Text("서비스 연결 전 예시 값으로 시작")
                        .scaledFont(12, .medium)
                        .foregroundStyle(Theme.text4)
                } else if model.islandHasEmptySlot {
                    Text("사용량이 없는 쪽은 --로 표시. 사용량 발생 시 자동 반영")
                        .scaledFont(12, .medium)
                        .foregroundStyle(Theme.text4)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .background(Theme.background.ignoresSafeArea())
        .tabBarBottomInset()
        .sheet(isPresented: $isShowingPro) {
            ProView()
        }
    }

    // MARK: 꾹 눌렀을 때 보일 항목

    /// 꾹 눌러 펼쳤을 때 보일 3칸 설정. 무료는 왼쪽 칸만 고를 수 있음.
    private var expandedSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(title: String(localized: "꾹 눌렀을 때 보일 항목"))
                .padding(.top, 10)

            VStack(spacing: 10) {
                ExpandedIslandPreview(
                    slots: model.islandConfig.expandedSlots, snapshots: model.snapshots, accounts: model.displayAccounts,
                    isLocked: !model.isPro, selected: expandedIndex
                ) { index in
                    select(index)
                }
                Text(model.isPro ? String(localized: "AI 3개를 원형 그래프로 표시") : String(localized: "가운데, 오른쪽은 Pro 전용. 무료는 왼쪽만 표시"))
                    .scaledFont(12, .medium)
                    .foregroundStyle(Theme.onAccent)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 16)
            .padding(.bottom, 14)
            .brutalPanel(fill: Theme.accent)

            // 칸 고르기: 왼쪽, 가운데, 오른쪽. 무료는 가운데, 오른쪽에 잠금.
            HStack(spacing: 8) {
                ForEach(0..<IslandConfig.expandedCount, id: \.self) { index in
                    ExpandedTab(
                        title: Self.expandedTitles[index],
                        isOn: expandedIndex == index,
                        isLocked: !model.isPro && index > 0
                    ) {
                        select(index)
                    }
                }
            }

            SlotPicker(
                title: String(localized: "\(Self.expandedTitles[expandedIndex]) 칸"), providers: Provider.shown, connected: model.available,
                accounts: model.displayAccounts, fallback: model.islandConfig.valueMode, slot: expandedBinding(expandedIndex),
                showsMode: false
            )
        }
    }

    static let expandedTitles = [String(localized: "왼쪽"), String(localized: "가운데"), String(localized: "오른쪽")]

    /// 무료가 잠긴 칸을 누르면 페이월.
    private func select(_ index: Int) {
        if !model.isPro && index > 0 {
            isShowingPro = true
        } else {
            expandedIndex = index
        }
    }

    private func expandedBinding(_ index: Int) -> Binding<IslandSlot> {
        Binding(
            get: { model.islandConfig.expandedSlots[index] },
            set: { model.islandConfig.setExpanded($0, at: index) }
        )
    }

    private var summary: String {
        let config = model.islandConfig
        if !model.isPro { return String(localized: "오른쪽은 Pro 전용. 무료는 왼쪽만 표시") }
        let accounts = model.displayAccounts
        let left = accounts.resolve(config.leading)?.id, right = accounts.resolve(config.trailing)?.id
        if config.leading.provider == config.trailing.provider, left != right { return String(localized: "같은 AI의 두 계정을 나란히 표시") }
        if config.leading.provider == config.trailing.provider, config.leading.kind == config.trailing.kind,
           config.valueMode(for: config.leading) == config.valueMode(for: config.trailing) { return String(localized: "양쪽 같은 값. 한쪽 변경 권장") }
        if config.leading.provider == config.trailing.provider { return String(localized: "같은 AI의 두 한도를 나란히 표시") }
        return String(localized: "서로 다른 AI를 나란히 표시")
    }
}

private struct SlotPicker: View {
    let title: String
    /// 목록에 보여 줄 AI. 로그인 여부와 상관없이 전부 보여 줌.
    let providers: [Provider]
    /// 값을 보여 줄 수 있는 AI. 나머지에 로그인 필요 표시를 붙임.
    let connected: Set<Provider>
    /// 화면에 보여 줄 계정. 계정이 2개 이상인 AI는 계정마다 한 줄로 나옴.
    let accounts: [Account]
    /// 쪽별 선택이 없을 때 켜진 것으로 보여 줄 값.
    let fallback: IslandValueMode
    @Binding var slot: IslandSlot
    /// 유료에서만 실제로 표시되는 쪽. 제목 옆에 PRO 표시를 붙임.
    var isProOnly = false
    /// 표시 값(사용률, 남은 시간) 선택을 보여 줌. 원형 그래프 칸은 사용률만 써서 숨김.
    var showsMode = true

    private var mode: IslandValueMode { slot.mode ?? fallback }

    /// AI 목록의 한 줄. 계정이 여러 개인 AI는 계정마다 한 줄.
    private struct Choice: Identifiable {
        let provider: Provider
        /// 계정이 여러 개일 때만 있음.
        let account: Account?

        var id: String { account?.id ?? provider.rawValue }
        var title: String { account.map { "\(provider.displayName) (\($0.name))" } ?? provider.displayName }
    }

    private var choices: [Choice] {
        providers.flatMap { provider -> [Choice] in
            let list = accounts.of(provider)
            guard list.count > 1 else { return [Choice(provider: provider, account: nil)] }
            return list.map { Choice(provider: provider, account: $0) }
        }
    }

    private func isOn(_ choice: Choice) -> Bool {
        guard slot.provider == choice.provider else { return false }
        guard let account = choice.account else { return true }
        return accounts.resolve(slot)?.id == account.id
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(title)
                    .scaledFont(15, .black)
                    .foregroundStyle(Theme.text)
                if isProOnly { ProTag() }
            }
            heading(String(localized: "AI"))
            PickList {
                ForEach(Array(choices.enumerated()), id: \.element.id) { index, choice in
                    let provider = choice.provider
                    if index > 0 { PickDivider() }
                    PickRow(
                        title: choice.title,
                        provider: provider,
                        needsLogin: !connected.contains(provider),
                        isOn: isOn(choice),
                        accent: provider.tint
                    ) {
                        // 고른 서비스에 없는 한도 종류면 대표 한도로 바꿈.
                        let kind = provider.kinds.contains(slot.kind) ? slot.kind : .session
                        slot = IslandSlot(provider: provider, kind: kind, mode: slot.mode, accountID: choice.account?.id)
                    }
                }
            }
            heading(String(localized: "한도"))
            PickList {
                ForEach(Array(slot.provider.kinds.enumerated()), id: \.element) { index, kind in
                    if index > 0 { PickDivider() }
                    PickRow(title: slot.provider.title(kind), isOn: slot.kind == kind) {
                        slot.kind = kind
                    }
                }
            }
            if showsMode {
                heading(String(localized: "표시 값"))
                PickList {
                    PickRow(title: String(localized: "사용률 %"), isOn: mode == .percent) {
                        slot.mode = .percent
                    }
                    PickDivider()
                    PickRow(title: String(localized: "남은 시간"), isOn: mode == .remaining) {
                        slot.mode = .remaining
                    }
                }
            }
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .scaledFont(12, .heavy)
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
                        .scaledFont(14, .black)
                        .foregroundStyle(isOn ? Theme.onAccent : (needsLogin ? Theme.text4 : Theme.ink))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    if needsLogin {
                        HStack(spacing: 3) {
                            Image(systemName: "lock.fill")
                                .scaledFont(9, .heavy)
                            Text("로그인 필요")
                                .scaledFont(10, .heavy)
                        }
                        .foregroundStyle(isOn ? Theme.onAccent : Theme.warn)
                    }
                }
                Spacer(minLength: 2)
                if isOn {
                    Image(systemName: "checkmark")
                        .scaledFont(13, .black)
                        .foregroundStyle(Theme.onAccent)
                }
            }
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 46)
            .background(isOn ? accent : Theme.card)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(needsLogin ? String(localized: "\(title), 로그인 필요") : title)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct IslandPreview: View {
    let config: IslandConfig
    let snapshots: [UsageSnapshot]
    let accounts: [Account]
    /// 무료. 오른쪽 값은 보이지만 자물쇠를 붙임.
    let isRightLocked: Bool

    var body: some View {
        HStack {
            side(config.leading, badgeFirst: true)
            Spacer(minLength: 24)
            if isRightLocked {
                Image(systemName: "lock.fill")
                    .scaledFont(10, .heavy)
                    .foregroundStyle(Color.white.opacity(0.7))
            }
            side(config.trailing, badgeFirst: false)
                .opacity(isRightLocked ? 0.6 : 1)
        }
        .padding(.horizontal, 12)
        .frame(width: 290, height: 37)
        .background(Color.black, in: Capsule())
        // 실제 다이나믹 아일랜드처럼 글자 크기를 고정함.
        .dynamicTypeSize(.large)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("미리보기")
    }

    private func side(_ slot: IslandSlot, badgeFirst: Bool) -> some View {
        // 실제 아일랜드와 같음: 값이 먼저, 자리가 모자라면 로고를 빼고 색으로만 구분.
        ViewThatFits(in: .horizontal) {
            row(slot, badgeFirst: badgeFirst, showLogo: true)
            row(slot, badgeFirst: badgeFirst, showLogo: false)
        }
    }

    private func row(_ slot: IslandSlot, badgeFirst: Bool, showLogo: Bool) -> some View {
        HStack(spacing: 5) {
            if badgeFirst {
                number(slot)
                if showLogo { ProviderBadge(provider: slot.provider, size: 18) }
                value(slot)
            } else {
                value(slot)
                if showLogo { ProviderBadge(provider: slot.provider, size: 18) }
                number(slot)
            }
        }
    }

    /// 양쪽이 같은 AI의 다른 계정이면 바깥 끝에 ①, ② 계정 번호 (실제 아일랜드와 같음).
    @ViewBuilder
    private func number(_ slot: IslandSlot) -> some View {
        if let number = accountNumber(slot) {
            Text(Self.circled(number))
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(slot.provider.tint)
                .fixedSize()
        }
    }

    private func accountNumber(_ slot: IslandSlot) -> Int? {
        guard !isRightLocked, config.leading.provider == config.trailing.provider,
              let left = accounts.resolve(config.leading), let right = accounts.resolve(config.trailing),
              left.id != right.id, let account = accounts.resolve(slot) else { return nil }
        return accounts.of(slot.provider).firstIndex { $0.id == account.id }.map { $0 + 1 }
    }

    private static func circled(_ number: Int) -> String {
        guard (1...20).contains(number), let scalar = UnicodeScalar(0x2460 + number - 1) else { return "\(number)" }
        return String(Character(scalar))
    }

    private func value(_ slot: IslandSlot) -> some View {
        Text(valueText(slot))
            .scaledFont(14, .black)
            .foregroundStyle(slot.provider.tint)
            .lineLimit(1)
            .fixedSize()
            .layoutPriority(1)
    }

    private func valueText(_ slot: IslandSlot) -> String {
        let account = accounts.resolve(slot)
        let snapshot = account.flatMap { item in snapshots.first { $0.account == item.id } } ?? snapshots.first { $0.provider == slot.provider }
        guard let window = snapshot?.window(slot.kind) else { return "--" }
        switch config.valueMode(for: slot) {
        case .percent: return "\(window.usedPercent)%"
        case .remaining: return UsageText.resetShort(window.resetsAt)
        }
    }
}

/// 설정 화면 구역 제목.
private struct SectionHeading: View {
    let title: String

    var body: some View {
        Text(title)
            .scaledFont(17, .black)
            .foregroundStyle(Theme.text)
            .accessibilityAddTraits(.isHeader)
    }
}

/// 꾹 눌렀을 때 칸 고르기 버튼. 잠긴 칸은 자물쇠와 "프로 전용".
private struct ExpandedTab: View {
    let title: String
    let isOn: Bool
    let isLocked: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(title)
                    .scaledFont(14, .black)
                    .foregroundStyle(isOn ? Theme.onAccent : (isLocked ? Theme.text4 : Theme.ink))
                if isLocked {
                    HStack(spacing: 3) {
                        Image(systemName: "lock.fill")
                            .scaledFont(9, .heavy)
                        Text("프로 전용")
                            .scaledFont(10, .heavy)
                    }
                    .foregroundStyle(Theme.text3)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: 46)
            .background(isOn ? Theme.accent : Theme.card)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .brutalPanel(shadow: 0)
        .accessibilityLabel(isLocked ? String(localized: "\(title) 칸, 프로 전용") : String(localized: "\(title) 칸"))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// 꾹 눌러 펼친 다이나믹 아일랜드 미리보기. 실제 아일랜드와 같은 원형 그래프 칸.
/// 칸을 누르면 그 칸을 고름.
private struct ExpandedIslandPreview: View {
    let slots: [IslandSlot]
    let snapshots: [UsageSnapshot]
    let accounts: [Account]
    /// 무료. 가운데, 오른쪽 칸을 자물쇠로 그림.
    let isLocked: Bool
    let selected: Int
    let onSelect: (Int) -> Void

    var body: some View {
        VStack(spacing: 10) {
            // 카메라 자리
            Capsule()
                .fill(Color.white.opacity(0.08))
                .frame(width: 90, height: 22)
            IslandRingRow(count: slots.count) { index in
                let slot = slots[index]
                let locked = isLocked && index > 0
                Button {
                    onSelect(index)
                } label: {
                    IslandRingCell(provider: slot.provider, tag: tag(slot), fraction: locked ? nil : fraction(slot), isLocked: locked)
                        .padding(.vertical, 6)
                        .background {
                            if index == selected {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(Theme.accent, lineWidth: 2)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
        }
        .padding(.top, 10)
        .padding(.bottom, 12)
        .frame(width: 300)
        .background(Color.black, in: RoundedRectangle(cornerRadius: 42, style: .continuous))
        // 실제 다이나믹 아일랜드처럼 글자 크기를 고정함.
        .dynamicTypeSize(.large)
        .accessibilityLabel("꾹 눌렀을 때 미리보기")
    }

    private func snapshot(_ slot: IslandSlot) -> UsageSnapshot? {
        let account = accounts.resolve(slot)
        return account.flatMap { item in snapshots.first { $0.account == item.id } } ?? snapshots.first { $0.provider == slot.provider }
    }

    private func fraction(_ slot: IslandSlot) -> Double? {
        snapshot(slot)?.window(slot.kind)?.usedFraction
    }

    /// 한도 이름. 같은 AI 계정이 여럿이면 계정 이름도 붙임 (실제 아일랜드와 같음).
    private func tag(_ slot: IslandSlot) -> String {
        let kind = slot.provider.tag(slot.kind)
        guard let name = accounts.resolve(slot).flatMap({ accounts.shortName($0) }), !name.isEmpty else { return kind }
        return "\(name) \(kind)"
    }
}
