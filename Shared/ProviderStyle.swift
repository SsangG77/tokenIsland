import SwiftUI
import UIKit
import TokenIslandKit

extension Color {
    /// 0xRRGGBB 값으로 만든 색.
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}

extension Color {
    /// 라이트/다크 모드에 따라 바뀌는 색. 앱, 위젯, 잠금화면 모두 시스템 모드를 따름.
    init(light: UInt32, dark: UInt32) {
        self.init(UIColor { traits in
            UIColor(Color(hex: traits.userInterfaceStyle == .dark ? dark : light))
        })
    }
}

/// 네오 브루탈리즘 색. 라이트는 크림 바탕 + 검정 테두리,
/// 다크(시안 A "반전")는 검정 바탕 + 크림색 테두리와 그림자. 앱과 위젯이 같이 씀.
enum Theme {
    /// 테두리, 그림자, 글자에 쓰는 선 색. 라이트는 검정, 다크는 크림.
    static let ink = Color(light: 0x111111, dark: 0xF5F0E6)
    /// 판 그림자 색.
    static let shadow = ink
    /// 노랑, 서비스 색, 파스텔 같은 밝은 칸 위의 글자. 모드와 상관없이 검정.
    static let onAccent = Color(hex: 0x111111)
    /// 강조 노랑. 주 버튼과 선택 표시에 씀. 두 모드 같음.
    static let accent = Color(hex: 0xFFD43B)
    static let background = Color(light: 0xFFF3D6, dark: 0x121212)
    static let card = Color(light: 0xFFFFFF, dark: 0x1E1E1E)
    static let cardBorder = ink
    static let inset = Color(light: 0xFFF3D6, dark: 0x161616)
    static let track = Color(light: 0xDDD5BD, dark: 0x3A3A3A)
    static let control = Color(light: 0xFFFFFF, dark: 0x1E1E1E)
    static let tabBar = Color(light: 0xFFFFFF, dark: 0x1E1E1E)
    static let text = Color(light: 0x111111, dark: 0xF5F0E6)
    static let text2 = Color(light: 0x2B2B2B, dark: 0xDDD8CE)
    static let text3 = Color(light: 0x4A4A4A, dark: 0xB3AEA4)
    static let text4 = Color(light: 0x6B6B6B, dark: 0x9A958C)
    static let warn = Color(light: 0xD9480F, dark: 0xFF8A4C)
    /// 경고 줄 바탕. 두 모드 같음 (위 글자는 `onAccent`).
    static let warnBackground = Color(hex: 0xFFE066)
    static let danger = Color(light: 0xE03131, dark: 0xFF6B6B)
    static let good = Color(light: 0x2B8A3E, dark: 0x51CF66)
    static let weeklyLine = ink
    /// 모델별 주간 한도(Claude Fable) 선과 막대. 보라.
    static let modelLine = Color(light: 0x7048E8, dark: 0xB197FC)
    /// 추가 한도 선. 순서대로 씀: 청록, 주황, 분홍, 파랑.
    static let extraLines: [Color] = [
        Color(light: 0x0CA678, dark: 0x38D9A9),
        Color(light: 0xE8590C, dark: 0xFFA94D),
        Color(light: 0xD6336C, dark: 0xF783AC),
        Color(light: 0x1C7ED6, dark: 0x74C0FC),
    ]
    static func extraLine(_ index: Int) -> Color { extraLines[index % extraLines.count] }
    static let grid = Color(light: 0xDDD5BD, dark: 0x3A3A3A)
    /// 히트맵 빈 칸.
    static let heatEmpty = Color(light: 0xEFE7CF, dark: 0x2A2A2A)
    /// 지난 날 막대.
    static let pastBar = Color(light: 0xB9B19A, dark: 0x5A5A5A)
    /// Pro 표시에 쓰는 보라 파스텔. 두 모드 같음 (위 글자는 `onAccent`).
    static let pro = Color(hex: 0xD0BFFF)
    /// 안내 상자 하늘색 파스텔. 두 모드 같음.
    static let info = Color(hex: 0xA5D8FF)
}

/// 네오 브루탈리즘 치수.
enum Brutal {
    static let border: CGFloat = 2.5
    static let radius: CGFloat = 6
    static let shadow: CGFloat = 4
}

/// 검정 테두리와 오른쪽 아래로 밀린 검정 그림자가 있는 판.
struct BrutalPanel: ViewModifier {
    var fill: Color = Theme.card
    var radius: CGFloat = Brutal.radius
    var shadow: CGFloat = Brutal.shadow
    var border: CGFloat = Brutal.border

    func body(content: Content) -> some View {
        content.background(
            ZStack {
                if shadow > 0 {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(Theme.shadow)
                        .offset(x: shadow, y: shadow)
                }
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(fill)
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Theme.ink, lineWidth: border)
            }
        )
    }
}

extension View {
    /// 검정 테두리와 하드 섀도를 붙임.
    func brutalPanel(
        fill: Color = Theme.card,
        radius: CGFloat = Brutal.radius,
        shadow: CGFloat = Brutal.shadow,
        border: CGFloat = Brutal.border
    ) -> some View {
        modifier(BrutalPanel(fill: fill, radius: radius, shadow: shadow, border: border))
    }
}

extension Provider {
    var tint: Color {
        switch self {
        case .claude: Color(hex: 0xFF7A45)
        case .chatgpt: Color(hex: 0x20C997)
        case .gemini: Color(hex: 0x4C8DFF)
        case .perplexity: Color(hex: 0x4FC3D0)
        case .grok: Color(hex: 0xB197FC)
        case .copilot: Color(hex: 0xB392F0)
        case .elevenlabs: Color(hex: 0xF2C14E)
        case .manus: Color(hex: 0xF28FB1)
        case .cursor: Color(hex: 0xFF6FB5)
        case .t3chat: Color(hex: 0xE66BC6)
        }
    }

    /// 잠금화면 원형 위젯에 쓰는 짧은 이름.
    var shortCode: String {
        switch self {
        case .claude: "CL"
        case .chatgpt: "CDX"
        case .gemini: "GEM"
        case .perplexity: "PPX"
        case .grok: "GRK"
        case .copilot: "COP"
        case .elevenlabs: "11L"
        case .manus: "MNS"
        case .cursor: "CUR"
        case .t3chat: "T3"
        }
    }

    /// 로고 경로 값 (Shared/LogoPaths.swift). 로고가 없으면 nil.
    var logoPath: String? {
        switch self {
        case .claude: LogoPaths.claude
        case .chatgpt: LogoPaths.codex
        case .gemini: LogoPaths.gemini
        case .perplexity: LogoPaths.perplexity
        case .grok: LogoPaths.grok
        case .copilot: LogoPaths.copilot
        case .elevenlabs: LogoPaths.elevenlabs
        case .manus: LogoPaths.manus
        case .cursor: LogoPaths.cursor
        case .t3chat: nil
        }
    }

    /// 로고 파일이 없을 때 쓰는 글자.
    var logoFallback: String {
        switch self {
        case .t3chat: "T3"
        default: initial
        }
    }
}

extension UsagePace {
    /// 위젯 링과 막대 색. 여유 초록, 적절 노랑, 초과 빨강.
    var color: Color {
        switch self {
        case .relaxed: Theme.good
        case .steady: Color(light: 0xF08C00, dark: 0xFFD43B)
        case .over: Theme.danger
        }
    }

    /// 다이나믹 아일랜드 색. 바탕이 늘 검정이라 라이트, 다크와 상관없이 밝은 색으로 고정함.
    var islandColor: Color {
        switch self {
        case .relaxed: Color(hex: 0x51CF66)
        case .steady: Color(hex: 0xFFD43B)
        case .over: Color(hex: 0xFF6B6B)
        }
    }
}

extension UsageSnapshot {
    /// 그 한도의 사용 속도. 한도가 없으면 nil.
    func pace(_ kind: LimitKind, now: Date) -> UsagePace? {
        guard let window = window(kind) else { return nil }
        return UsagePace.of(window: window, windowLength: length(kind), now: now)
    }

    /// 사용 속도 색. 한도가 없으면 서비스 색.
    func paceColor(_ kind: LimitKind, now: Date) -> Color {
        pace(kind, now: now)?.color ?? provider.tint
    }
}
