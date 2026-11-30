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

/// 가로 사용률 막대.
struct UsageBar: View {
    let fraction: Double
    let tint: Color
    var height: CGFloat = 8
    var track: Color = Theme.track

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule()
                    .fill(tint)
                    .frame(width: proxy.size.width * CGFloat(min(max(fraction, 0), 1)))
            }
        }
        .frame(height: height)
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
