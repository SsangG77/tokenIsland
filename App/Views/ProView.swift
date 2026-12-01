import SwiftUI
import TokenIslandKit

/// 페이월. 혜택을 무료와 Pro의 그림 비교로 보여 줌. 결제는 아직 연결하지 않음.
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

                BenefitCard(
                    title: "아일랜드 양쪽",
                    freeLabel: "한쪽", proLabel: "양쪽",
                    freeArt: AnyView(IslandArt(showsBoth: false)),
                    proArt: AnyView(IslandArt(showsBoth: true))
                )
                BenefitCard(
                    title: "AI 연결",
                    freeLabel: "2개", proLabel: "전부",
                    freeArt: AnyView(BadgesArt(count: 2)),
                    proArt: AnyView(BadgesArt(count: Provider.shown.count))
                )
                BenefitCard(
                    title: "사용 기록",
                    freeLabel: "3일", proLabel: "90일",
                    freeArt: AnyView(BarsArt(filled: 2)),
                    proArt: AnyView(BarsArt(filled: BarsArt.heights.count))
                )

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

/// 혜택 한 개. 왼쪽은 무료, 오른쪽은 Pro의 그림.
private struct BenefitCard: View {
    let title: String
    let freeLabel: String
    let proLabel: String
    let freeArt: AnyView
    let proArt: AnyView

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 17, weight: .black))
                .foregroundStyle(Theme.ink)
            HStack(spacing: 8) {
                side(label: freeLabel, tag: "무료", art: freeArt, fill: Theme.inset, isPro: false)
                Image(systemName: "arrow.right")
                    .font(.system(size: 16, weight: .black))
                    .foregroundStyle(Theme.ink)
                side(label: proLabel, tag: "PRO", art: proArt, fill: Theme.accent, isPro: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .brutalPanel()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title): 무료 \(freeLabel), Pro \(proLabel)")
    }

    private func side(label: String, tag: String, art: AnyView, fill: Color, isPro: Bool) -> some View {
        VStack(spacing: 8) {
            art
                .frame(height: 40)
                .opacity(isPro ? 1 : 0.7)
            HStack(spacing: 6) {
                Text(tag)
                    .font(.system(size: 10, weight: .black))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .brutalPanel(fill: isPro ? Color(hex: 0xD0BFFF) : Theme.card, radius: 4, shadow: 0, border: 2)
                Text(label)
                    .font(.system(size: 20, weight: .black))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .brutalPanel(fill: fill, shadow: isPro ? 3 : 0)
    }
}

/// 다이나믹 아일랜드 그림. 한쪽 또는 양쪽.
private struct IslandArt: View {
    let showsBoth: Bool

    var body: some View {
        HStack(spacing: 3) {
            ProviderBadge(provider: .claude, size: 16)
            Text("72%")
                .foregroundStyle(Provider.claude.tint)
            Spacer(minLength: 2)
            if showsBoth {
                Text("35%")
                    .foregroundStyle(Provider.chatgpt.tint)
                ProviderBadge(provider: .chatgpt, size: 16)
            }
        }
        .font(.system(size: 11, weight: .black))
        .lineLimit(1)
        .padding(.horizontal, 7)
        .frame(height: 28)
        .frame(maxWidth: .infinity)
        .background(Color.black, in: Capsule())
    }
}

/// AI 로고 줄. 앞에서 `count`개만 켜짐.
private struct BadgesArt: View {
    let count: Int

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(Provider.shown.enumerated()), id: \.element) { index, provider in
                ProviderBadge(provider: provider, size: 22)
                    .opacity(index < count ? 1 : 0.18)
            }
        }
    }
}

/// 사용 기록 막대 그림. 뒤에서 `filled`개만 채움.
private struct BarsArt: View {
    static let heights: [CGFloat] = [0.35, 0.6, 0.45, 0.8, 0.55, 0.9, 0.4, 0.7, 0.5, 0.85, 0.65, 0.95, 0.45, 0.75]
    let filled: Int

    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(0..<Self.heights.count, id: \.self) { index in
                Rectangle()
                    .fill(index >= Self.heights.count - filled ? Theme.ink : Theme.track)
                    .frame(maxWidth: .infinity)
                    .frame(height: 38 * Self.heights[index])
            }
        }
        .frame(height: 38, alignment: .bottom)
    }
}
