import SwiftUI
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

/// 네오 브루탈리즘 색. 밝은 바탕, 검정 테두리, 강한 원색. 앱과 위젯이 같이 씀.
enum Theme {
    /// 테두리, 그림자, 글자에 쓰는 검정.
    static let ink = Color(hex: 0x111111)
    /// 강조 노랑. 주 버튼과 선택 표시에 씀.
    static let accent = Color(hex: 0xFFD43B)
    static let background = Color(hex: 0xFFF3D6)
    static let card = Color(hex: 0xFFFFFF)
    static let cardBorder = Color(hex: 0x111111)
    static let inset = Color(hex: 0xFFF3D6)
    static let track = Color(hex: 0xDDD5BD)
    static let control = Color(hex: 0xFFFFFF)
    static let tabBar = Color(hex: 0xFFFFFF)
    static let text = Color(hex: 0x111111)
    static let text2 = Color(hex: 0x2B2B2B)
    static let text3 = Color(hex: 0x4A4A4A)
    static let text4 = Color(hex: 0x6B6B6B)
    static let warn = Color(hex: 0xD9480F)
    static let warnBackground = Color(hex: 0xFFE066)
    static let danger = Color(hex: 0xE03131)
    static let good = Color(hex: 0x2B8A3E)
    static let weeklyLine = Color(hex: 0x111111)
    static let grid = Color(hex: 0xDDD5BD)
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
                        .fill(Theme.ink)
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
