import SwiftUI
import TokenIslandKit

extension Provider {
    var tint: Color {
        switch self {
        case .claude: Color(red: 0.91, green: 0.53, blue: 0.37)
        case .chatgpt: Color(red: 0.24, green: 0.78, blue: 0.60)
        case .gemini: Color(red: 0.48, green: 0.65, blue: 1.0)
        }
    }
}
