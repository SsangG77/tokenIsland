import Foundation
import StoreKit

/// Pro 상품. 순서는 페이월에 보이는 순서.
enum ProPlan: String, CaseIterable, Identifiable {
    case yearly = "com.ssangg77.tokenisland.pro.yearly"
    case monthly = "com.ssangg77.tokenisland.pro.monthly"
    case lifetime = "com.ssangg77.tokenisland.pro.lifetime"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .yearly: return String(localized: "연간")
        case .monthly: return String(localized: "월간")
        case .lifetime: return String(localized: "평생 이용")
        }
    }

    /// 가격 뒤에 붙는 기간 표기.
    var unit: String {
        switch self {
        case .yearly: return String(localized: " / 년")
        case .monthly: return String(localized: " / 월")
        case .lifetime: return ""
        }
    }

    var isSubscription: Bool { self != .lifetime }
}

enum PurchaseOutcome: Equatable {
    case success
    /// 승인 대기 (가족 공유의 구매 요청 등).
    case pending
    case cancelled
    case failed(String)
}

/// StoreKit 2 결제. 상품 조회, 구매, 복원, 구매 상태 확인.
@MainActor
final class PurchaseStore: ObservableObject {
    @Published private(set) var products: [ProPlan: Product] = [:]
    /// Pro 구매 또는 구독이 유효함.
    @Published private(set) var isEntitled: Bool
    @Published private(set) var isLoadingProducts = false
    /// 상품 조회를 끝냈는데 상품이 없음.
    @Published private(set) var didFailLoading = false

    /// 구매 상태가 바뀌면 부름.
    var onChange: ((Bool) -> Void)?

    private static let cacheKey = "pro.entitled.v1"
    private var updates: Task<Void, Never>?

    init() {
        // 앱을 켠 직후에는 마지막 확인 값을 쓰고, 바로 다시 확인함.
        isEntitled = UserDefaults.standard.bool(forKey: Self.cacheKey)
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let transaction) = result {
                    await transaction.finish()
                }
                await self?.refreshEntitlement()
            }
        }
        Task { [weak self] in
            await self?.refreshEntitlement()
            await self?.loadProducts()
        }
    }

    func loadProducts() async {
        guard !isLoadingProducts, products.count < ProPlan.allCases.count else { return }
        isLoadingProducts = true
        defer { isLoadingProducts = false }
        do {
            let loaded = try await Product.products(for: ProPlan.allCases.map(\.rawValue))
            var result: [ProPlan: Product] = [:]
            for product in loaded {
                if let plan = ProPlan(rawValue: product.id) {
                    result[plan] = product
                }
            }
            products = result
            didFailLoading = result.isEmpty
        } catch {
            didFailLoading = products.isEmpty
        }
    }

    func purchase(_ plan: ProPlan) async -> PurchaseOutcome {
        guard let product = products[plan] else {
            return .failed(String(localized: "상품 정보 불러오기 실패. 잠시 후 재시도 필요"))
        }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                guard case .verified(let transaction) = verification else {
                    return .failed(String(localized: "구매 확인 실패"))
                }
                await transaction.finish()
                await refreshEntitlement()
                return .success
            case .pending:
                return .pending
            case .userCancelled:
                return .cancelled
            @unknown default:
                return .cancelled
            }
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    /// App Store와 맞춘 뒤 구매 상태를 다시 확인함. 유효한 구매가 있으면 true.
    func restore() async -> Bool {
        try? await AppStore.sync()
        await refreshEntitlement()
        return isEntitled
    }

    func refreshEntitlement() async {
        var entitled = false
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  transaction.revocationDate == nil,
                  ProPlan(rawValue: transaction.productID) != nil else { continue }
            entitled = true
        }
        guard entitled != isEntitled else { return }
        isEntitled = entitled
        UserDefaults.standard.set(entitled, forKey: Self.cacheKey)
        onChange?(entitled)
    }
}
