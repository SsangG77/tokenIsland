import SwiftUI
import WidgetKit

@main
struct TokenIslandWidgetsBundle: WidgetBundle {
    var body: some Widget {
        UsageWidget()
        CompareWidget()
        UsageChartWidget()
        UsageLiveActivity()
    }
}
