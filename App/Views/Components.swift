import SwiftUI
import TokenIslandKit

/// 카드. 흰 바탕, 굵은 검정 테두리, 하드 섀도.
struct Card<Content: View>: View {
    private let padding: CGFloat
    private let content: Content

    /// `radius`는 예전 호출과 맞추려고 받기만 함. 모서리는 `Brutal.radius`로 통일함.
    init(radius: CGFloat = 20, padding: CGFloat = 16, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .brutalPanel()
    }
}

/// 노란 경고 줄.
struct WarnBanner: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .heavy))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .brutalPanel(fill: Theme.warnBackground, shadow: 0, border: 2)
    }
}

/// 안내 줄.
struct NoticeBanner: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "info.circle.fill")
            Text(text)
        }
        .font(.system(size: 12, weight: .bold))
        .foregroundStyle(Theme.text2)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .brutalPanel(shadow: 0, border: 2)
    }
}

/// 화면 아래의 노란 주 버튼. 누르면 그림자 쪽으로 내려앉음.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        return configuration.label
            .font(.system(size: 16, weight: .black))
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .brutalPanel(fill: isEnabled ? Theme.accent : Theme.track, shadow: pressed ? 0 : Brutal.shadow)
            .offset(x: pressed ? Brutal.shadow : 0, y: pressed ? Brutal.shadow : 0)
            .opacity(isEnabled ? 1 : 0.6)
    }
}

/// 선택 버튼. 고른 것은 색을 채우고 그림자를 붙임.
struct OptionButton: View {
    let title: String
    let isOn: Bool
    var accent: Color = Theme.accent
    var fillsWhenOn = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .black))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .brutalPanel(fill: isOn ? accent : Theme.card, shadow: isOn ? 3 : 0)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// 화면 큰 제목과 설명.
struct ScreenTitle: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 32, weight: .black))
                .foregroundStyle(Theme.ink)
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.text3)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 묶음 제목.
struct SectionLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .black))
            .foregroundStyle(Theme.ink)
            .padding(.leading, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 서비스 선택 탭. 고른 탭은 서비스 색으로 채움. 서비스가 많으면 옆으로 넘김.
struct ProviderTabs: View {
    var providers: [Provider] = Provider.shown
    @Binding var selection: Provider

    var body: some View {
        Group {
            if providers.count <= 3 {
                HStack(spacing: 6) {
                    ForEach(providers) { provider in
                        tab(provider, fills: true)
                    }
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(providers) { provider in
                            tab(provider, fills: false)
                        }
                    }
                }
            }
        }
        .padding(5)
        .brutalPanel(shadow: 0)
    }

    private func tab(_ provider: Provider, fills: Bool) -> some View {
        let isOn = provider == selection
        return Button {
            selection = provider
        } label: {
            Text(provider.displayName)
                .font(.system(size: 14, weight: .black))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, fills ? 0 : 14)
                .frame(maxWidth: fills ? .infinity : nil)
                .frame(height: 40)
                .background(isOn ? provider.tint : Color.clear, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(isOn ? Theme.ink : Color.clear, lineWidth: 2)
                )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// 로그인 전 서비스의 예시 화면을 흐리게 하고 "로그인" 버튼을 겹침.
struct LoginLock: ViewModifier {
    var alignment: Alignment = .center
    var topPadding: CGFloat = 0
    let action: () -> Void

    func body(content: Content) -> some View {
        content
            .opacity(0.45)
            .blur(radius: 1.2)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .overlay(alignment: alignment) {
                Button(action: action) {
                    Text("로그인")
                        .font(.system(size: 16, weight: .black))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 28)
                        .frame(height: 48)
                        .brutalPanel(fill: Theme.accent, shadow: 4)
                }
                .buttonStyle(.plain)
                .padding(.top, topPadding)
            }
    }
}

extension View {
    func loginLock(alignment: Alignment = .center, topPadding: CGFloat = 0, action: @escaping () -> Void) -> some View {
        modifier(LoginLock(alignment: alignment, topPadding: topPadding, action: action))
    }
}

/// 유료 기능 안내 한 줄.
struct ProLockNote: View {
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "lock.fill")
                .font(.system(size: 13, weight: .heavy))
            Text(text)
                .font(.system(size: 13, weight: .heavy))
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .brutalPanel(fill: Color(hex: 0xD0BFFF), shadow: 0)
    }
}

/// 유료 기능의 내용을 흐리게 보여 주고 Pro 버튼을 겹침. 내용이 보여야 아쉬움이 생김.
struct ProLock: ViewModifier {
    let isLocked: Bool
    let title: String
    let action: () -> Void

    func body(content: Content) -> some View {
        if isLocked {
            content
                .blur(radius: 4)
                .opacity(0.6)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .overlay {
                    Button(action: action) {
                        HStack(spacing: 6) {
                            Image(systemName: "lock.open.fill")
                            Text(title)
                        }
                        .font(.system(size: 14, weight: .black))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 16)
                        .frame(height: 44)
                        .brutalPanel(fill: Color(hex: 0xD0BFFF), shadow: 3)
                    }
                    .buttonStyle(.plain)
                }
        } else {
            content
        }
    }
}

extension View {
    func proLock(_ isLocked: Bool, title: String, action: @escaping () -> Void) -> some View {
        modifier(ProLock(isLocked: isLocked, title: title, action: action))
    }
}

/// 작은 PRO 표시.
struct ProTag: View {
    var body: some View {
        Text("PRO")
            .font(.system(size: 10, weight: .black))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .brutalPanel(fill: Color(hex: 0xD0BFFF), radius: 4, shadow: 0, border: 2)
    }
}
