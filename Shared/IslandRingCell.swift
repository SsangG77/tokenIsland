import SwiftUI
import TokenIslandKit

/// 다이나믹 아일랜드를 꾹 눌러 펼쳤을 때의 한 칸. 원형 그래프 안에 사용률, 아래에 AI와 한도.
/// 위젯(실제 아일랜드)과 앱 설정 미리보기가 같이 씀. 바탕이 검정이라 밝은 색을 씀.
struct IslandRingCell: View {
    let provider: Provider
    /// 계정 번호. 같은 AI에 계정이 여러 개일 때만 있음.
    var accountNumber: Int?
    /// 아이콘 옆 이름. 계정 이름, 없으면 AI 이름.
    var name = ""
    /// 한도 이름. 예: "5h", "7d".
    let tag: String
    /// 사용률. 값이 없으면 nil이고 "--"로 보여 줌.
    let fraction: Double?
    /// 무료에서 잠긴 칸. 값 대신 자물쇠와 "프로 전용".
    var isLocked = false

    static let warningLevel = 0.9
    static let ringSize: CGFloat = 50

    private var isWarning: Bool { (fraction ?? 0) >= Self.warningLevel }
    private var tint: Color { isWarning ? Theme.warn : provider.tint }

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                if isLocked {
                    Circle()
                        .stroke(Color.white.opacity(0.25), style: StrokeStyle(lineWidth: 5, dash: [4, 4]))
                        .padding(2.5)
                    Image(systemName: "lock.fill")
                        .font(.system(size: 18, weight: .black))
                        .foregroundStyle(Theme.accent)
                } else {
                    RingGauge(fraction: fraction ?? 0, tint: tint, lineWidth: 5, track: provider.tint.opacity(0.25))
                    Text(fraction.map { "\(Int(($0 * 100).rounded()))%" } ?? "--")
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(fraction == nil ? Color.white.opacity(0.5) : Color.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .padding(.horizontal, 6)
                }
            }
            .frame(width: Self.ringSize, height: Self.ringSize)
            label
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    @ViewBuilder
    private var label: some View {
        if isLocked {
            Text("프로 전용")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Color.white.opacity(0.7))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(.horizontal, 4)
        } else {
            HStack(spacing: 3) {
                ProviderBadge(provider: provider, size: 13)
                    .accountNumberBadge(accountNumber, iconSize: 13)
                FittingText(["\(name) \(tag)"], size: 11, weight: .bold)
                    .foregroundStyle(provider.tint)
            }
            .padding(.horizontal, 4)
        }
    }

    private var accessibilityText: String {
        if isLocked { return String(localized: "프로 전용") }
        let value = fraction.map { "\(Int(($0 * 100).rounded()))%" } ?? String(localized: "사용량 미확인")
        let account = accountNumber.map { " " + String(localized: "계정 \($0)") } ?? ""
        let accountName = name.isEmpty || name == provider.displayName ? "" : " \(name)"
        return "\(provider.displayName)\(account)\(accountName) \(tag) \(value)"
    }
}

/// 펼친 화면 3칸을 나란히. 잠긴 칸은 누르면 Pro 화면(위젯에서만 링크).
struct IslandRingRow<Cell: View>: View {
    let count: Int
    @ViewBuilder let cell: (Int) -> Cell

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(0..<count, id: \.self) { index in
                cell(index)
            }
        }
    }
}
