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
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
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
            let radius = min(1.5, segmentWidth / 3)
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

/// 서비스 한 글자 배지.
struct ProviderBadge: View {
    let provider: Provider
    var size: CGFloat = 32

    var body: some View {
        Text(provider.initial)
            .font(.system(size: size * 0.47, weight: .heavy))
            .foregroundStyle(Color.black)
            .frame(width: size, height: size)
            .background(provider.tint, in: RoundedRectangle(cornerRadius: size * 0.31, style: .continuous))
    }
}
