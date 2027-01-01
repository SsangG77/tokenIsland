import SwiftUI
import TokenIslandKit

/// 말줄임(…) 없이 한 줄로 보여 주는 글자.
/// 앞의 문구부터 크기를 줄여 가며 맞춰 보고, 그래도 넘치면 더 짧은 다음 문구를 씀.
struct FittingText: View {
    private struct Candidate: Hashable {
        let text: String
        let scale: CGFloat
    }

    private static let scales: [CGFloat] = [1, 0.85, 0.7]

    let texts: [String]
    let size: CGFloat
    let weight: Font.Weight

    /// `texts`는 긴 문구부터 짧은 문구 순서.
    init(_ texts: [String], size: CGFloat, weight: Font.Weight) {
        self.texts = texts
        self.size = size
        self.weight = weight
    }

    private var candidates: [Candidate] {
        texts.flatMap { text in Self.scales.map { Candidate(text: text, scale: $0) } }
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach(candidates, id: \.self) { candidate in
                Text(candidate.text)
                    .scaledFont(size * candidate.scale, weight)
                    .lineLimit(1)
                    // 위젯은 잰 너비보다 글자가 살짝 넓게 그려질 때가 있음. 그때 잘리지 않고 줄어들게 함.
                    .minimumScaleFactor(0.5)
            }
            // 모두 넘치면 가장 짧은 문구를 더 줄임.
            Text(texts.last ?? "")
                .scaledFont(size, weight)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
        }
    }
}

extension View {
    /// 숫자 값. 옆 글자보다 먼저 자리를 차지함.
    /// 그릴 때 너비가 모자라면 말줄임 대신 살짝 줄어듦.
    func valueText() -> some View {
        lineLimit(1)
            .minimumScaleFactor(0.5)
            .fixedSize()
            .layoutPriority(1)
    }
}

extension UsageSnapshot {
    /// 좁은 칸에 쓰는 이름. 긴 것부터. 예: ["Claude (회사)", "회사"].
    /// 아이콘이 옆에 있는 곳에서만 씀. 짧은 이름에는 AI 이름이 없음.
    var fittingNames: [String] {
        guard let name = accountName, !name.isEmpty else { return [displayName] }
        return [displayName, name]
    }
}
