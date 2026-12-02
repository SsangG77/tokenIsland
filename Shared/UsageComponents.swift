import SwiftUI
import TokenIslandKit

/// 원형 사용률 표시.
struct RingGauge: View {
    let fraction: Double
    let tint: Color
    var lineWidth: CGFloat = 10
    var track: Color = Theme.track

    var body: some View {
        ZStack {
            Circle()
                .stroke(track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: CGFloat(min(max(fraction, 0), 1)))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
                .rotationEffect(.degrees(-90))
        }
        .padding(lineWidth / 2)
    }
}

/// 가로 사용률 막대. 세로 사각형 칸을 일정 간격으로 이어 그림.
/// 채운 칸은 서비스 색, 빈 칸은 회색.
struct UsageBar: View {
    let fraction: Double
    let tint: Color
    var height: CGFloat = 8
    var track: Color = Theme.track

    /// 넓은 막대의 칸 수.
    static let fullCount = 30

    var body: some View {
        Canvas { context, size in
            let count = Self.segmentCount(width: size.width)
            // 칸 너비와 간격의 비는 2:1.
            let step = size.width / (CGFloat(count) - 1.0 / 3.0)
            let segmentWidth = step * 2.0 / 3.0
            let filled = Self.filledCount(fraction: fraction, count: count)
            let radius: CGFloat = 0
            for index in 0..<count {
                let rect = CGRect(x: CGFloat(index) * step, y: 0, width: segmentWidth, height: size.height)
                let path = Path(roundedRect: rect, cornerRadius: radius)
                context.fill(path, with: .color(index < filled ? tint : track))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }

    /// 칸 하나가 3pt보다 좁아지지 않게 칸 수를 줄임.
    static func segmentCount(width: CGFloat) -> Int {
        guard width.isFinite, width > 0 else { return 1 }
        return max(1, min(fullCount, Int(width / 4.5)))
    }

    /// 채울 칸 수. 사용량이 조금이라도 있으면 1칸은 채움.
    static func filledCount(fraction: Double, count: Int) -> Int {
        let value = min(max(fraction.isFinite ? fraction : 0, 0), 1)
        guard value > 0 else { return 0 }
        return min(count, max(1, Int((value * Double(count)).rounded())))
    }
}

/// 서비스 로고 배지. 로고가 없는 서비스는 짧은 글자를 씀.
struct ProviderBadge: View {
    let provider: Provider
    var size: CGFloat = 32

    var body: some View {
        ProviderLogo(provider: provider, size: size * 0.62)
            .foregroundStyle(Color.black)
            .frame(width: size, height: size)
            .background(provider.tint, in: RoundedRectangle(cornerRadius: size * 0.18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.18, style: .continuous)
                    .strokeBorder(Theme.ink, lineWidth: size >= 28 ? 2 : 1.5)
            )
            .accessibilityLabel(provider.displayName)
    }
}

/// 서비스 로고 한 개. 바깥에서 준 색으로 칠함.
struct ProviderLogo: View {
    let provider: Provider
    let size: CGFloat

    var body: some View {
        if let data = provider.logoPath {
            // 바깥에서 준 색(foregroundStyle)으로 칠함. 구멍이 있는 로고는 even-odd로 뚫음.
            LogoShape(data: data)
                .fill(style: FillStyle(eoFill: true))
                .frame(width: size, height: size)
        } else {
            Text(provider.logoFallback)
                .font(.system(size: size * 0.72, weight: .heavy))
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .frame(width: size, height: size)
        }
    }
}
