import SwiftUI
import TokenIslandKit

/// 알림: 한도 임계값, 알림 종류, 서비스별 켜기.
struct AlertsView: View {
    @EnvironmentObject private var model: AppModel

    private let presets = [50, 80, 95]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                thresholdSection
                kindSection
                providerSection
                Text("알림은 앱이 사용량을 갱신할 때 확인함. 서버 푸시 연결 전에는 앱을 열어야 갱신됨.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.text4)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("알림")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.background, for: .navigationBar)
        .alert("알림 권한이 꺼져 있음", isPresented: $model.isNotificationDenied) {
            Button("확인", role: .cancel) {}
        } message: {
            Text("iPhone 설정 > 알림 > TokenIsland에서 알림을 허용한 뒤 다시 켬.")
        }
    }

    private var thresholdSection: some View {
        VStack(spacing: 8) {
            SectionLabel(text: "한도 임계값")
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
                    .font(.system(size: 14))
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
                                    .font(.system(size: 12, weight: isOn ? .bold : .regular))
                                    .foregroundStyle(isOn ? Theme.background : Theme.text)
                                    .padding(.horizontal, 12)
                                    .frame(minHeight: 32)
                                    .background(isOn ? Theme.text : Theme.cardBorder, in: Capsule())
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
            SectionLabel(text: "알림 종류")
            VStack(spacing: 0) {
                AlertRow(title: "임계값 도달", detail: "설정한 사용률을 넘으면 알림", isPro: false, isOn: thresholdEnabled)
                Divider().overlay(Theme.cardBorder)
                AlertRow(title: "한도 초기화", detail: "대표 한도가 다시 차면 알림", isPro: false, isOn: resetEnabled)
                Divider().overlay(Theme.cardBorder)
                AlertRow(title: "한도 도달 예측", detail: "준비 중. 지금 속도면 30분 안에 소진될 때", isPro: true, isOn: .constant(false))
                    .disabled(true)
                Divider().overlay(Theme.cardBorder)
                AlertRow(title: "주간 리포트", detail: "준비 중. 매주 월요일 오전 9시", isPro: true, isOn: .constant(false))
                    .disabled(true)
            }
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Theme.cardBorder, lineWidth: 1)
            )
        }
    }

    private var providerSection: some View {
        VStack(spacing: 8) {
            SectionLabel(text: "서비스별")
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
                            Text(isOn ? "켜짐" : "꺼짐")
                                .foregroundStyle(isOn ? provider.tint : Theme.text4)
                        }
                        .font(.system(size: 14, weight: .bold))
                        .padding(.horizontal, 16)
                        .frame(height: 48)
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
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Theme.cardBorder, lineWidth: 1)
            )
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
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.text)
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.text3)
            }
            Spacer(minLength: 8)
            if isPro {
                Text("PRO")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color(hex: 0xC9B8FF))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color(hex: 0x2B2440), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .tint(Provider.chatgpt.tint)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }
}
