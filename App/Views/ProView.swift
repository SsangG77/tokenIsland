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
                        .scaledFont(34, .black)
                        .foregroundStyle(Theme.onAccent)
                        .padding(.horizontal, 12)
                        .brutalPanel(fill: Theme.pro, shadow: 3)
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .scaledFont(15, .heavy)
                            .foregroundStyle(Theme.text)
                            .frame(width: 44, height: 44)
                            .brutalPanel(shadow: 0)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("닫기")
                }

                BenefitCard(value: String(localized: "양쪽"), title: String(localized: "아일랜드 표시")) {
                    IslandArt()
                }
                BenefitCard(value: String(localized: "전부"), title: String(localized: "AI \(Provider.shown.count)개 모두 연결")) {
                    BadgesArt()
                }
                BenefitCard(value: String(localized: "90일"), title: String(localized: "사용 기록 보기")) {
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
                        .scaledFont(13, .heavy)
                        .foregroundStyle(Theme.text)
                        .frame(minHeight: 44)
                    }

                    if selectedPlan.isSubscription {
                        Text("구독은 기간 종료 24시간 전까지 해지하지 않으면 같은 가격으로 자동 갱신. 해지는 App Store 계정의 구독 메뉴에서 가능")
                            .scaledFont(12, .medium)
                            .foregroundStyle(Theme.text4)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text("한 번 결제로 평생 사용")
                            .scaledFont(12, .medium)
                            .foregroundStyle(Theme.text4)
                    }

                    HStack(spacing: 18) {
                        Button("구매 복원") {
                            Task { await restore() }
                        }
                        .disabled(isWorking)
                        Link("이용약관", destination: Self.termsURL)
                    }
                    .scaledFont(13, .heavy)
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
        if isPro { return String(localized: "Pro 사용 중") }
        if isWorking { return String(localized: "처리 중") }
        if store.products[selectedPlan] == nil {
            return store.didFailLoading ? String(localized: "가격 불러오기 실패") : String(localized: "가격 불러오는 중")
        }
        return String(localized: "Pro 시작")
    }

    private func buy() async {
        isWorking = true
        defer { isWorking = false }
        switch await store.purchase(selectedPlan) {
        case .success:
            dismiss()
        case .pending:
            message = String(localized: "승인 대기 중. 승인 후 Pro 활성화")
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
            message = String(localized: "복원할 구매 내역 0건")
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
                    .scaledFont(15, .heavy)
                Spacer()
                if let product {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(product.displayPrice + plan.unit)
                            .scaledFont(15, .black)
                        if let monthly {
                            Text("월 \(monthly)")
                                .scaledFont(11, .heavy)
                                .foregroundStyle(isOn ? Theme.onAccent : Theme.text3)
                        }
                    }
                } else {
                    // 가격을 받기 전 자리. 글자 대신 빈 막대.
                    Text(verbatim: "0000000")
                        .scaledFont(15, .black)
                        .redacted(reason: .placeholder)
                        .accessibilityHidden(true)
                        .foregroundStyle(isOn ? Theme.onAccent : Theme.text3)
                }
            }
            .foregroundStyle(isOn ? Theme.onAccent : Theme.text)
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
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
                    .scaledFont(26, .black)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(title)
                    .scaledFont(13, .heavy)
                    .foregroundStyle(Theme.text3)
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
        .scaledFont(11, .black)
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
                    .fill(Theme.onAccent)
                    .frame(maxWidth: .infinity)
                    .frame(height: 38 * Self.heights[index])
            }
        }
        .frame(height: 38, alignment: .bottom)
    }
}
