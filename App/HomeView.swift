import SwiftUI
import TokenIslandKit

/// 홈: 연결된 서비스의 세션, 주간 사용률. 지금은 가짜 데이터(MockUsageProvider)를 씀.
struct HomeView: View {
    @State private var snapshots: [UsageSnapshot] = []

    var body: some View {
        NavigationStack {
            List(snapshots, id: \.provider) { snapshot in
                VStack(alignment: .leading, spacing: 10) {
                    Text(snapshot.provider.displayName).font(.headline)
                    ForEach(LimitKind.allCases, id: \.self) { kind in
                        if let window = snapshot.window(kind) {
                            HStack {
                                Text(kind == .session ? "5시간 세션" : "주간 한도").font(.caption)
                                Spacer()
                                Text("\(window.usedPercent)%").font(.caption.bold())
                            }
                            ProgressView(value: window.usedFraction).tint(snapshot.provider.tint)
                        }
                    }
                }
                .padding(.vertical, 6)
            }
            .navigationTitle("사용량")
            .toolbar {
                Button("Live Activity 시작") {
                    Task { await LiveActivityController.start(snapshots: snapshots) }
                }
            }
            .task { await load() }
            .refreshable { await load() }
        }
    }

    private func load() async {
        var result: [UsageSnapshot] = []
        for provider in Provider.allCases {
            if let snapshot = try? await MockUsageProvider(provider: provider).fetchUsage() {
                result.append(snapshot)
            }
        }
        snapshots = result
    }
}
