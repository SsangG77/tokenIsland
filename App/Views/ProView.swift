import SwiftUI
import TokenIslandKit

/// 페이월. Pro 혜택만 그림으로 보여 줌. 무료와 비교하지 않음. 결제는 아직 연결하지 않음.
struct ProView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var selectedPlan = "연간"

    private let plans = ["연간", "월간", "평생 이용"]

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                HStack {
                    Text("PRO")
                        .font(.system(size: 34, weight: .black))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 12)
                        .brutalPanel(fill: Color(hex: 0xD0BFFF), shadow: 3)
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .heavy))
                            .foregroundStyle(Theme.text)
                            .frame(width: 44, height: 44)
                            .brutalPanel(shadow: 0)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("닫기")
                }

                BenefitCard(value: "양쪽", title: "아일랜드 표시") {
                    IslandArt()
                }
                BenefitCard(value: "전부", title: "AI \(Provider.shown.count)개 모두 연결") {
                    BadgesArt()
                }
                BenefitCard(value: "90일", title: "사용 기록 보기") {
                    BarsArt()
                }

                VStack(spacing: 10) {
                    ForEach(plans, id: \.self) { plan in
                        let isOn = plan == selectedPlan
                        Button {
                            selectedPlan = plan
                        } label: {
                            HStack {
                                Text(plan)
                                    .font(.system(size: 15, weight: .heavy))
                                Spacer()
                                Text("가격 미정")
                                    .font(.system(size: 14, weight: .heavy))
                                    .foregroundStyle(Theme.text3)
                            }
                            .foregroundStyle(Theme.text)
                            .padding(.horizontal, 16)
                            .frame(height: 52)
                            .brutalPanel(fill: isOn ? Theme.accent : Theme.card, shadow: isOn ? 3 : 0)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                    }

                    Button("출시 준비 중") {}
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(true)
                        .padding(.top, 4)
                    Text("가격과 결제는 출시 전에 확정함.")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.text4)
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .background(Theme.background.ignoresSafeArea())
    }
}

/// Pro 혜택 한 개. 왼쪽은 그림, 오른쪽은 큰 값과 이름.
private struct BenefitCard<Art: View>: View {
    let value: String
    let title: String
    @ViewBuilder let art: Art

    var body: some View {
        HStack(spacing: 14) {
            art
                .frame(height: 40)
                .padding(10)
                .frame(maxWidth: .infinity)
                .brutalPanel(fill: Theme.accent, shadow: 3)
            VStack(alignment: .leading, spacing: 2) {
                Text(value)
                    .font(.system(size: 26, weight: .black))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(title)
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(Theme.text3)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: 112, alignment: .leading)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .brutalPanel()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title): \(value)")
    }
}

/// 다이나믹 아일랜드 그림. 양쪽에 값이 보임.
private struct IslandArt: View {
    var body: some View {
        HStack(spacing: 3) {
            ProviderBadge(provider: .claude, size: 16)
            Text("72%")
                .foregroundStyle(Provider.claude.tint)
            Spacer(minLength: 2)
            Text("35%")
                .foregroundStyle(Provider.chatgpt.tint)
            ProviderBadge(provider: .chatgpt, size: 16)
        }
        .font(.system(size: 11, weight: .black))
        .lineLimit(1)
        .padding(.horizontal, 7)
        .frame(height: 28)
        .frame(maxWidth: .infinity)
        .background(Color.black, in: Capsule())
    }
}

/// AI 로고 줄. 표시하는 AI 전부.
private struct BadgesArt: View {
    var body: some View {
        HStack(spacing: 3) {
            ForEach(Provider.shown, id: \.self) { provider in
                ProviderBadge(provider: provider, size: 22)
            }
        }
    }
}

/// 사용 기록 막대 그림.
private struct BarsArt: View {
    private static let heights: [CGFloat] = [0.35, 0.6, 0.45, 0.8, 0.55, 0.9, 0.4, 0.7, 0.5, 0.85, 0.65, 0.95, 0.45, 0.75]

    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(0..<Self.heights.count, id: \.self) { index in
                Rectangle()
                    .fill(Theme.ink)
                    .frame(maxWidth: .infinity)
                    .frame(height: 38 * Self.heights[index])
            }
        }
        .frame(height: 38, alignment: .bottom)
    }
}
