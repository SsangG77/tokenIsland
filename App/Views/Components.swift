import SwiftUI
import TokenIslandKit

/// 시안의 카드. 어두운 배경에 얇은 테두리.
struct Card<Content: View>: View {
    private let radius: CGFloat
    private let padding: CGFloat
    private let content: Content

    init(radius: CGFloat = 20, padding: CGFloat = 16, @ViewBuilder content: () -> Content) {
        self.radius = radius
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(Theme.cardBorder, lineWidth: 1)
            )
    }
}

/// 주황 경고 줄.
struct WarnBanner: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(Theme.warn)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.warnBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// 회색 안내 줄.
struct NoticeBanner: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "info.circle")
            Text(text)
        }
        .font(.system(size: 12))
        .foregroundStyle(Theme.text3)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// 화면 아래의 흰색 주 버튼.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .bold))
            .foregroundStyle(Theme.background)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(Theme.text, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
    }
}

/// 테두리로 선택을 보여 주는 선택 버튼.
struct OptionButton: View {
    let title: String
    let isOn: Bool
    var accent: Color = Theme.text
    var fillsWhenOn = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(
                    isOn && fillsWhenOn ? Theme.track : Theme.card,
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(isOn ? accent : Theme.track, lineWidth: 2)
                )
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
                .font(.system(size: 28, weight: .heavy))
                .foregroundStyle(Theme.text)
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 13))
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
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(Theme.text3)
            .padding(.leading, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 서비스 선택 탭. 고른 탭은 서비스 색으로 채움. 서비스가 많으면 옆으로 넘김.
struct ProviderTabs: View {
    var providers: [Provider] = Provider.allCases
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
        .padding(4)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func tab(_ provider: Provider, fills: Bool) -> some View {
        let isOn = provider == selection
        return Button {
            selection = provider
        } label: {
            Text(provider.displayName)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(isOn ? Theme.background : Theme.text2)
                .padding(.horizontal, fills ? 0 : 14)
                .frame(maxWidth: fills ? .infinity : nil)
                .frame(height: 40)
                .background(isOn ? provider.tint : Color.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
