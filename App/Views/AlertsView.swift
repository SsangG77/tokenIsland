import SwiftUI
import TokenIslandKit

/// 알림: 한도 임계값, 알림 종류, 서비스별 켜기.
struct AlertsView: View {
    @EnvironmentObject private var model: AppModel

    @State private var isShowingPro = false

    private let presets = [50, 80, 95]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                thresholdSection
                kindSection
                providerSection
                Text("알림은 앱이 사용량을 갱신할 때 확인. 서버 푸시 연결 전에는 앱을 열어야 갱신")
                    .scaledFont(12, .medium)
                    .foregroundStyle(Theme.text4)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(Theme.background.ignoresSafeArea())
        .tabBarBottomInset()
        .navigationTitle("알림")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.background, for: .navigationBar)
        .alert("알림 권한 해제 상태", isPresented: $model.isNotificationDenied) {
            Button("확인", role: .cancel) {}
        } message: {
            Text("iPhone 설정 > 알림 > TokenIsland에서 알림 허용 후 다시 켜기")
        }
        .sheet(isPresented: $isShowingPro) {
            ProView()
        }
    }

    private var thresholdSection: some View {
        VStack(spacing: 8) {
            SectionLabel(text: String(localized: "한도 임계값"))
            Card(radius: 18) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("대표 한도 사용률 알림")
                            .foregroundStyle(Theme.text)
                        Spacer()
                        Text("\(model.alerts.threshold)%")
                            .fontWeight(.bold)
                            .foregroundStyle(Theme.text)
                    }
                    .scaledFont(14, .medium)
                    Slider(value: thresholdValue, in: 50...100, step: 5)
                        .tint(Theme.text)
                        .accessibilityLabel("대표 한도 사용률 알림 기준")
                    HStack(spacing: 8) {
                        ForEach(presets, id: \.self) { preset in
                            let isOn = model.alerts.threshold == preset
                            Button {
                                model.alerts.threshold = preset
                            } label: {
                                Text("\(preset)%")
                                    .scaledFont(12, .heavy)
                                    .foregroundStyle(isOn ? Theme.onAccent : Theme.ink)
                                    .padding(.horizontal, 12)
                                    .frame(minHeight: 32)
                                    .brutalPanel(fill: isOn ? Theme.accent : Theme.card, radius: 4, shadow: isOn ? 2 : 0, border: 2)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private var kindSection: some View {
        VStack(spacing: 8) {
            SectionLabel(text: String(localized: "알림 종류"))
            VStack(spacing: 0) {
                AlertRow(title: String(localized: "임계값 도달"), detail: String(localized: "설정한 사용률 초과 시 알림"), isPro: false, isOn: thresholdEnabled)
                Rectangle().fill(Theme.ink).frame(height: 2)
                AlertRow(title: String(localized: "한도 초기화"), detail: String(localized: "대표 한도 초기화 시 알림"), isPro: false, isOn: resetEnabled)
                Rectangle().fill(Theme.ink).frame(height: 2)
                AlertRow(title: String(localized: "한도 도달 예측"), detail: String(localized: "현재 속도로 30분 내 소진 예상 시 알림"), isPro: true, isOn: forecastEnabled)
                Rectangle().fill(Theme.ink).frame(height: 2)
                AlertRow(title: String(localized: "주간 리포트"), detail: String(localized: "준비 중. 매주 월요일 오전 9시"), isPro: true, isOn: .constant(false))
                    .disabled(true)
            }
            .brutalPanel()
        }
    }

    private var providerSection: some View {
        VStack(spacing: 8) {
            SectionLabel(text: String(localized: "서비스별"))
            VStack(spacing: 0) {
                ForEach(model.visibleProviders) { provider in
                    let isOn = model.alerts.isEnabled(provider)
                    Button {
                        toggle(provider)
                    } label: {
                        HStack {
                            Text(provider.displayName)
                                .foregroundStyle(Theme.text)
                            Spacer()
                            Text(isOn ? "ON" : "OFF")
                                .foregroundStyle(isOn ? provider.tint : Theme.text4)
                        }
                        .scaledFont(14, .heavy)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 48)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if provider != model.visibleProviders.last {
                        Rectangle()
                            .fill(Theme.cardBorder)
                            .frame(height: 1)
                    }
                }
            }
            .brutalPanel()
        }
    }

    private var thresholdValue: Binding<Double> {
        Binding(
            get: { Double(model.alerts.threshold) },
            set: { model.alerts.threshold = Int($0.rounded()) }
        )
    }

    private var thresholdEnabled: Binding<Bool> {
        Binding(
            get: { model.alerts.thresholdEnabled },
            set: { isOn in
                model.alerts.thresholdEnabled = isOn
                if isOn { model.requestNotificationPermission() }
            }
        )
    }

    private var resetEnabled: Binding<Bool> {
        Binding(
            get: { model.alerts.resetEnabled },
            set: { isOn in
                model.alerts.resetEnabled = isOn
                if isOn { model.requestNotificationPermission() }
            }
        )
    }

    /// Pro가 아니면 켜지 않고 Pro 안내를 띄움. 구독이 끝나면 꺼진 것으로 보임.
    private var forecastEnabled: Binding<Bool> {
        Binding(
            get: { model.isPro && model.alerts.forecastEnabled },
            set: { isOn in
                guard model.isPro else {
                    isShowingPro = true
                    return
                }
                model.alerts.forecastEnabled = isOn
                if isOn { model.requestNotificationPermission() }
            }
        )
    }

    private func toggle(_ provider: Provider) {
        if model.alerts.isEnabled(provider) {
            model.alerts.disabledProviders.append(provider.rawValue)
        } else {
            model.alerts.disabledProviders.removeAll { $0 == provider.rawValue }
        }
    }
}

private struct AlertRow: View {
    let title: String
    let detail: String
    let isPro: Bool
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .scaledFont(15, .medium)
                    .foregroundStyle(Theme.text)
                Text(detail)
                    .scaledFont(12, .medium)
                    .foregroundStyle(Theme.text3)
            }
            Spacer(minLength: 8)
            if isPro {
                Text("PRO")
                    .scaledFont(11, .heavy)
                    .foregroundStyle(Theme.onAccent)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .brutalPanel(fill: Theme.pro, radius: 4, shadow: 0, border: 2)
            }
            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .tint(Theme.ink)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }
}
