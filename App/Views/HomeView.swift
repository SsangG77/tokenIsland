import SwiftUI
import TokenIslandKit

/// 홈: 연결된 서비스의 세션, 주간 사용률.
struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            List {
                if model.isShowingSampleData {
                    Label("예시 값임. 설정에서 Claude를 연결하면 실제 사용량이 나옴.", systemImage: "info.circle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if let message = model.errorMessage {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
                ForEach(model.snapshots, id: \.provider) { snapshot in
                    UsageCard(snapshot: snapshot)
                }
            }
            .navigationTitle("사용량")
            .overlay {
                if model.snapshots.isEmpty && model.isRefreshing {
                    ProgressView()
                }
            }
            .refreshable { await model.refresh() }
            .task { await model.refresh() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    Task { await model.refresh() }
                }
            }
        }
    }
}

private struct UsageCard: View {
    let snapshot: UsageSnapshot

    private static let sessionLength: TimeInterval = 5 * 3600

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(snapshot.provider.displayName).font(.headline)
                if let plan = snapshot.plan {
                    Text(plan)
                        .font(.caption2.bold())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(snapshot.provider.tint.opacity(0.2), in: Capsule())
                        .foregroundStyle(snapshot.provider.tint)
                }
                Spacer()
                Text(snapshot.fetchedAt, style: .time)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            if let session = snapshot.session {
                WindowRow(title: "5시간 세션", window: session, tint: snapshot.provider.tint)
            }
            if let weekly = snapshot.weekly {
                WindowRow(title: "주간 한도", window: weekly, tint: snapshot.provider.tint.opacity(0.6))
            }
            if let session = snapshot.session,
               let hit = Forecast.limitHitDate(window: session, windowLength: Self.sessionLength, now: snapshot.fetchedAt) {
                Text("지금 속도면 \(hit.formatted(date: .omitted, time: .shortened))에 세션 한도 도달")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .padding(.vertical, 6)
    }
}

private struct WindowRow: View {
    let title: String
    let window: LimitWindow
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.caption)
                Spacer()
                if let reset = window.resetsAt, reset > Date() {
                    Text("초기화 \(reset.formatted(.relative(presentation: .numeric)))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Text("\(window.usedPercent)%").font(.caption.bold())
            }
            ProgressView(value: window.usedFraction).tint(tint)
        }
    }
}
