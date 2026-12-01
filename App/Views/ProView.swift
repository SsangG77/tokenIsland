import SwiftUI
import TokenIslandKit

/// Pro 안내. 결제는 아직 연결하지 않음.
struct ProView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var selectedPlan = "연간"

    private let features = [
        "서비스, 계정 무제한 연결",
        "다이나믹 아일랜드 양쪽에 다른 AI",
        "서버 푸시로 Live Activity 실시간 갱신",
        "한도 도달 예측 알림",
        "사용 기록 차트와 주간 리포트",
    ]
    private let plans = ["연간", "월간", "평생 이용"]

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                HStack {
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .heavy))
                            .foregroundStyle(Theme.text)
                            .frame(width: 44, height: 44)
                            .brutalPanel(shadow: 0)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("닫기")
                }

                VStack(spacing: 14) {
                    HStack {
                        Text("C 72%")
                            .foregroundStyle(Provider.claude.tint)
                        Spacer()
                        Text("35% O")
                            .foregroundStyle(Provider.chatgpt.tint)
                    }
                    .font(.system(size: 13, weight: .black))
                    .padding(.horizontal, 12)
                    .frame(width: 200, height: 34)
                    .background(Color.black, in: Capsule())
                    .accessibilityHidden(true)

                    Text("모든 AI 한도를 한눈에")
                        .font(.system(size: 28, weight: .black))
                        .foregroundStyle(Theme.text)
                    Text("Pro로 여러 서비스를 동시에 추적")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Theme.text3)
                }

                VStack(alignment: .leading, spacing: 12) {
                    ForEach(features, id: \.self) { feature in
                        HStack(spacing: 12) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Theme.good)
                            Text(feature)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(Theme.text)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(spacing: 10) {
                    ForEach(plans, id: \.self) { plan in
                        let isOn = plan == selectedPlan
                        Button {
                            selectedPlan = plan
                        } label: {
                            HStack {
                                Text(plan)
                                    .font(.system(size: 15, weight: .heavy))
                                Spacer()
                                Text("가격 미정")
                                    .font(.system(size: 14, weight: .heavy))
                                    .foregroundStyle(Theme.text3)
                            }
                            .foregroundStyle(Theme.text)
                            .padding(.horizontal, 16)
                            .frame(height: 56)
                            .brutalPanel(fill: isOn ? Theme.accent : Theme.card, shadow: isOn ? 3 : 0)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                    }

                    Button("출시 준비 중") {}
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(true)
                        .padding(.top, 4)
                    Text("가격과 결제는 출시 전에 확정함. 지금은 모든 기능을 무료로 씀.")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.text4)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .background(Theme.background.ignoresSafeArea())
    }
}
