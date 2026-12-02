import StoreKit
import SwiftUI
import TokenIslandKit

/// 페이월. Pro 혜택만 그림으로 보여 줌. 무료와 비교하지 않음.
struct ProView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Paywall(store: model.purchases, isPro: model.isPro)
    }
}

private struct Paywall: View {
    @ObservedObject var store: PurchaseStore
    let isPro: Bool

    @Environment(\.dismiss) private var dismiss
    @State private var selectedPlan = ProPlan.yearly
    @State private var isWorking = false
    @State private var message: String?

    private static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!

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
                    ForEach(ProPlan.allCases) { plan in
                        PlanRow(plan: plan, product: store.products[plan], isOn: plan == selectedPlan) {
                            selectedPlan = plan
                        }
                    }

                    Button(buttonTitle) {
                        Task { await buy() }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(isPro || isWorking || store.products[selectedPlan] == nil)
                    .padding(.top, 4)

                    if store.didFailLoading {
                        Button("가격 다시 불러오기") {
                            Task { await store.loadProducts() }
                        }
                        .font(.system(size: 13, weight: .heavy))
                        .foregroundStyle(Theme.text)
                        .frame(minHeight: 44)
                    }

                    if selectedPlan.isSubscription {
                        Text("구독은 기간이 끝나기 24시간 전까지 해지하지 않으면 같은 가격으로 자동 갱신됨. 해지는 App Store 계정의 구독에서 함.")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Theme.text4)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text("한 번 결제하면 계속 사용함.")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Theme.text4)
                    }

                    HStack(spacing: 18) {
                        Button("구매 복원") {
                            Task { await restore() }
                        }
                        .disabled(isWorking)
                        Link("이용약관", destination: Self.termsURL)
                    }
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(Theme.text)
                    .frame(minHeight: 44)
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .background(Theme.background.ignoresSafeArea())
        .task { await store.loadProducts() }
        .alert("Pro", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("확인") {}
        } message: {
            Text(message ?? "")
        }
    }

    private var buttonTitle: String {
        if isPro { return "Pro 사용 중" }
        if isWorking { return "처리 중" }
        if store.products[selectedPlan] == nil {
            return store.didFailLoading ? "가격을 불러오지 못함" : "가격 불러오는 중"
        }
        return "Pro 시작"
    }

    private func buy() async {
        isWorking = true
        defer { isWorking = false }
        switch await store.purchase(selectedPlan) {
        case .success:
            dismiss()
        case .pending:
            message = "승인을 기다리는 중. 승인되면 Pro가 켜짐."
        case .cancelled:
            break
        case .failed(let reason):
            message = reason
        }
    }

    private func restore() async {
        isWorking = true
        defer { isWorking = false }
        if await store.restore() {
            dismiss()
        } else {
            message = "복원할 구매가 없음."
        }
    }
}

/// 상품 한 줄. 이름과 가격.
private struct PlanRow: View {
    let plan: ProPlan
    let product: Product?
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Text(plan.title)
                    .font(.system(size: 15, weight: .heavy))
                Spacer()
                if let product {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(product.displayPrice + plan.unit)
                            .font(.system(size: 15, weight: .black))
                        if let monthly {
                            Text("월 \(monthly)")
                                .font(.system(size: 11, weight: .heavy))
                                .foregroundStyle(Theme.text3)
                        }
                    }
                } else {
                    Text("…")
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(Theme.text3)
                }
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 16)
            .frame(height: 52)
            .brutalPanel(fill: isOn ? Theme.accent : Theme.card, shadow: isOn ? 3 : 0)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// 연간 상품의 한 달 가격.
    private var monthly: String? {
        guard plan == .yearly, let product else { return nil }
        return (product.price / 12).formatted(product.priceFormatStyle)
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
