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

/// 시안의 색. 앱과 위젯이 같이 씀.
enum Theme {
    static let background = Color(hex: 0x0E0E12)
    static let card = Color(hex: 0x17171C)
    static let cardBorder = Color(hex: 0x24242B)
    static let inset = Color(hex: 0x0B0B0E)
    static let track = Color(hex: 0x2A2A32)
    static let control = Color(hex: 0x1C1C22)
    static let tabBar = Color(hex: 0x121217)
    static let text = Color(hex: 0xF2F2F5)
    static let text2 = Color(hex: 0xC9C9D1)
    static let text3 = Color(hex: 0xA3A3AD)
    static let text4 = Color(hex: 0x8E8E99)
    static let warn = Color(hex: 0xFFB067)
    static let warnBackground = Color(hex: 0x2B1F14)
    static let danger = Color(hex: 0xFF7A59)
    static let good = Color(hex: 0x7FD8A8)
    static let weeklyLine = Color(hex: 0xB9B9C4)
    static let grid = Color(hex: 0x2E2E36)
}

extension Provider {
    var tint: Color {
        switch self {
        case .claude: Color(hex: 0xE8875F)
        case .chatgpt: Color(hex: 0x3CC79A)
        case .gemini: Color(hex: 0x7AA7FF)
        }
    }

    /// 잠금화면 원형 위젯에 쓰는 짧은 이름.
    var shortCode: String {
        switch self {
        case .claude: "CL"
        case .chatgpt: "GPT"
        case .gemini: "GEM"
        }
    }
}
