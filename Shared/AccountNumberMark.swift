import SwiftUI
import TokenIslandKit
import WidgetKit

/// 계정 번호 동그라미. 흰 바탕에 검정 숫자라 밝은 화면, 어두운 화면, 검정 아일랜드에서 모두 읽힘.
struct AccountNumberMark: View {
    let number: Int
    let size: CGFloat

    /// 아이콘에 붙일 때의 지름. 아이콘이 작아도 숫자가 읽히는 크기를 지킴.
    static func size(forIcon icon: CGFloat) -> CGFloat { max(10, icon * 0.55) }

    var body: some View {
        Text(verbatim: "\(number)")
            .font(.system(size: size * 0.8, weight: .black))
            .foregroundStyle(Color.black)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(width: size, height: size)
            .background(Color.white, in: Circle())
            .overlay(Circle().strokeBorder(Color.black, lineWidth: 1))
            .accessibilityLabel("계정 \(number)")
    }
}

private struct AccountNumberModifier: ViewModifier {
    let number: Int?
    let iconSize: CGFloat
    @Environment(\.widgetRenderingMode) private var renderingMode

    func body(content: Content) -> some View {
        if let number {
            if renderingMode == .fullColor {
                let mark = AccountNumberMark.size(forIcon: iconSize)
                let overhang = mark * 0.4
                content
                    .overlay(alignment: .bottomTrailing) {
                        AccountNumberMark(number: number, size: mark)
                            .offset(x: overhang, y: overhang * 0.6)
                    }
                    // 튀어나온 만큼 자리를 잡아 옆 글자와 겹치지 않게 함.
                    .padding(.trailing, overhang)
            } else {
                // 잠금화면, 색조 홈 화면은 한 가지 색으로 그려서 동그라미 안 숫자가 묻힘. 숫자만 오른쪽 아래에 둠.
                let fontSize = max(9, iconSize * 0.6)
                let width = fontSize * 0.75
                content
                    .padding(.trailing, width)
                    .overlay(alignment: .bottomTrailing) {
                        Text(verbatim: "\(number)")
                            .font(.system(size: fontSize, weight: .black))
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .fixedSize()
                            // 글줄 높이가 아이콘만큼 커서 숫자가 위로 떠 보임. 숫자 높이만큼만 자리를 잡아 아래에 붙임.
                            .frame(width: width, height: fontSize * 0.72)
                            .offset(y: 1)
                            .accessibilityLabel("계정 \(number)")
                    }
            }
        } else {
            content
        }
    }
}

extension View {
    /// AI 아이콘 오른쪽 아래에 계정 번호를 붙임. 계정이 하나면(nil) 그대로.
    func accountNumberBadge(_ number: Int?, iconSize: CGFloat) -> some View {
        modifier(AccountNumberModifier(number: number, iconSize: iconSize))
    }
}
