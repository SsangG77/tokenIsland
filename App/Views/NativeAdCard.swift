import GoogleMobileAds
import SwiftUI

/// 네이티브 광고가 들어가는 자리.
enum AdPlacement: CaseIterable {
    /// 사용량 화면의 카드 목록 1번째 자리.
    case usage
    /// 사용량 화면의 카드 목록 4번째 자리 (2번째 AI 카드 뒤). 광고 단위는 `usage`와 같고 광고만 따로 받음.
    case usageSecond
    /// 아일랜드 화면의 미리보기 판 바로 아래.
    case island

    var unitID: String {
        switch self {
        case .usage, .usageSecond: AdsConfig.usageNativeUnitID
        case .island: AdsConfig.islandNativeUnitID
        }
    }
}

/// 무료 사용자에게 보이는 네이티브 광고 카드. 다른 카드와 같은 테두리, 그림자를 씀.
/// 칸 높이는 불러오는 중, 광고 도착, 광고 없음 표시 모두 같음 (화면이 밀리지 않음).
/// App Store 빌드: 받는 동안은 같은 높이의 빈 카드, Pro이거나 못 받았으면 아무것도 그리지 않음.
/// TestFlight, 개발 빌드에서는 광고 대신 같은 크기의 점선 칸에 자리와 이유를 보여 줌 (위치 확인용).
/// 광고는 `AdsController`가 받아 둠.
struct NativeAdCard: View {
    let placement: AdPlacement
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var ads: AdsController
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if !model.isPro, let ad = ads.nativeAds[placement] {
            slot {
                NativeAdContainer(ad: ad, category: category)
            }
            .brutalPanel()
        } else if AdsConfig.usesTestUnits {
            slot {
                AdSlotStatus(text: statusText)
            }
            .overlay(
                RoundedRectangle(cornerRadius: Brutal.radius, style: .continuous)
                    .strokeBorder(Theme.ink, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
            )
        } else if isWaitingForAd {
            // 광고를 받는 동안 같은 높이의 빈 칸을 미리 잡아 둠. 광고가 와도 화면이 밀리지 않음.
            slot { Color.clear }
                .brutalPanel()
                .accessibilityHidden(true)
        }
    }

    private var category: UIContentSizeCategory { dynamicTypeSize.contentSizeCategory }

    /// 광고 칸의 높이는 광고 내용과 상관없이 항상 같음: 제목 2줄, 설명 2줄, 버튼이 다 있는 광고의 높이.
    /// 불러오는 중, 광고 없음 표시, 실제 광고 모두 이 틀 안에 그려서 높이가 바뀌지 않음.
    private func slot(@ViewBuilder _ content: () -> some View) -> some View {
        NativeAdSizer(category: category)
            .hidden()
            .overlay(content())
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
    }

    /// 무료 사용자이고 광고를 받는 중이면 참. 못 받으면 거짓이 되어 칸이 사라짐.
    private var isWaitingForAd: Bool {
        guard !model.isPro else { return false }
        switch ads.stage {
        case .preparing: return true
        case .ready: return ads.isLoading(placement)
        case .idle, .consentUnavailable: return false
        }
    }

    /// 광고가 없는 이유.
    private var statusText: String {
        if model.isPro { return "Pro 상태라 광고 숨김" }
        switch ads.stage {
        case .idle: return "광고 준비 전"
        case .preparing: return "동의, 추적 허용 확인 중"
        case .consentUnavailable(let reason): return "동의 정보 없음: \(reason)"
        case .ready:
            if ads.isLoading(placement) { return "광고 불러오는 중" }
            if let error = ads.loadErrors[placement] { return "광고 없음: \(error)" }
            return "광고 없음"
        }
    }
}

/// TestFlight, 개발 빌드 전용. 광고 자리에 이유를 적음 (점선 테두리는 바깥에서 그림).
private struct AdSlotStatus: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text("광고 자리")
                .scaledFont(11, .heavy)
                .foregroundStyle(Theme.onAccent)
                .padding(.horizontal, 6)
                .padding(.vertical, 1)
                .background(Theme.accent, in: RoundedRectangle(cornerRadius: 4))
            Text(text)
                .scaledFont(12, .medium)
                .foregroundStyle(Theme.text3)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }
}

private struct NativeAdContainer: UIViewRepresentable {
    let ad: NativeAd
    let category: UIContentSizeCategory

    func makeUIView(context: Context) -> NativeAdCardView {
        NativeAdCardView()
    }

    func updateUIView(_ view: NativeAdCardView, context: Context) {
        view.show(ad, category: category)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: NativeAdCardView, context: Context) -> CGSize? {
        guard let width = proposal.width, width > 0, width.isFinite else { return nil }
        // 틀(NativeAdSizer)이 정한 높이를 그대로 씀. 내용이 짧으면 버튼이 아래에 붙고 사이가 벌어짐.
        if let height = proposal.height, height > 0, height.isFinite {
            return CGSize(width: width, height: height)
        }
        return CGSize(width: width, height: uiView.fittingHeight(width: width))
    }
}

/// 광고 칸 높이를 정하는 보이지 않는 틀. 가장 긴 광고(제목 2줄, 설명 2줄, 버튼)를 넣고 잰 높이를 씀.
private struct NativeAdSizer: UIViewRepresentable {
    let category: UIContentSizeCategory

    func makeUIView(context: Context) -> NativeAdCardView {
        NativeAdCardView()
    }

    func updateUIView(_ view: NativeAdCardView, context: Context) {
        view.showLongestSample(category: category)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: NativeAdCardView, context: Context) -> CGSize? {
        guard let width = proposal.width, width > 0, width.isFinite else { return nil }
        uiView.showLongestSample(category: category)
        return CGSize(width: width, height: uiView.fittingHeight(width: width))
    }
}

/// 광고 내용을 그리는 UIKit 뷰. Google SDK가 누름과 노출을 세려면 `NativeAdView` 안에 각 칸을 등록해야 함.
/// 배치: [아이콘] [광고 표시 + 광고주 / 제목 / 설명] 아래에 행동 버튼. AdChoices 표시는 SDK가 오른쪽 위에 얹음.
final class NativeAdCardView: NativeAdView {
    private let iconImage = UIImageView()
    private let badge = PaddedLabel()
    private let advertiserLabel = UILabel()
    private let headlineLabel = UILabel()
    private let bodyLabel = UILabel()
    private let actionLabel = PaddedLabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        build()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) 사용 안 함") }

    private func build() {
        backgroundColor = .clear
        let ink = UIColor(Theme.ink)

        iconImage.contentMode = .scaleAspectFill
        iconImage.clipsToBounds = true
        iconImage.layer.cornerRadius = Brutal.radius
        iconImage.layer.borderWidth = 2
        iconImage.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            iconImage.widthAnchor.constraint(equalToConstant: 44),
            iconImage.heightAnchor.constraint(equalToConstant: 44),
        ])

        badge.text = "광고"
        badge.textColor = UIColor(Theme.onAccent)
        badge.backgroundColor = UIColor(Theme.accent)
        badge.layer.borderWidth = 2
        badge.layer.cornerRadius = 4
        badge.clipsToBounds = true
        badge.insets = UIEdgeInsets(top: 1, left: 6, bottom: 1, right: 6)
        badge.setContentHuggingPriority(.required, for: .horizontal)
        badge.setContentCompressionResistancePriority(.required, for: .horizontal)

        advertiserLabel.textColor = UIColor(Theme.text4)
        advertiserLabel.numberOfLines = 1

        headlineLabel.textColor = UIColor(Theme.text)
        headlineLabel.numberOfLines = 2

        bodyLabel.textColor = UIColor(Theme.text3)
        bodyLabel.numberOfLines = 2

        actionLabel.textColor = UIColor(Theme.onAccent)
        actionLabel.backgroundColor = UIColor(Theme.accent)
        actionLabel.textAlignment = .center
        actionLabel.layer.borderWidth = 2
        actionLabel.layer.cornerRadius = Brutal.radius
        actionLabel.clipsToBounds = true
        actionLabel.insets = UIEdgeInsets(top: 8, left: 12, bottom: 8, right: 12)
        // 누름은 SDK가 처리함. 직접 받지 않음.
        actionLabel.isUserInteractionEnabled = false

        for label in [badge, advertiserLabel, headlineLabel, bodyLabel, actionLabel] as [UILabel] {
            label.adjustsFontForContentSizeCategory = false
        }

        // 오른쪽 위는 AdChoices 표시 자리라 비워 둠.
        let spacer = UIView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.widthAnchor.constraint(greaterThanOrEqualToConstant: 20).isActive = true
        let topRow = UIStackView(arrangedSubviews: [badge, advertiserLabel, spacer])
        topRow.axis = .horizontal
        topRow.alignment = .center
        topRow.spacing = 6

        let texts = UIStackView(arrangedSubviews: [topRow, headlineLabel, bodyLabel])
        texts.axis = .vertical
        texts.alignment = .fill
        texts.spacing = 3

        let main = UIStackView(arrangedSubviews: [iconImage, texts])
        main.axis = .horizontal
        main.alignment = .top
        main.spacing = 12

        // 틀 높이보다 내용이 짧을 때 벌어지는 사이. 버튼은 항상 맨 아래.
        let gap = UIView()
        gap.translatesAutoresizingMaskIntoConstraints = false
        gap.setContentHuggingPriority(.defaultLow - 1, for: .vertical)
        gap.setContentCompressionResistancePriority(.defaultLow - 1, for: .vertical)
        let gapHeight = gap.heightAnchor.constraint(equalToConstant: 0)
        gapHeight.priority = .fittingSizeLevel
        gapHeight.isActive = true

        let root = UIStackView(arrangedSubviews: [main, gap, actionLabel])
        root.axis = .vertical
        root.alignment = .fill
        root.spacing = 10
        root.setCustomSpacing(0, after: main)
        root.translatesAutoresizingMaskIntoConstraints = false
        addSubview(root)
        NSLayoutConstraint.activate([
            root.topAnchor.constraint(equalTo: topAnchor),
            root.leadingAnchor.constraint(equalTo: leadingAnchor),
            root.trailingAnchor.constraint(equalTo: trailingAnchor),
            root.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        iconView = iconImage
        advertiserView = advertiserLabel
        headlineView = headlineLabel
        bodyView = bodyLabel
        callToActionView = actionLabel

        applyBorderColor(ink)
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: NativeAdCardView, _) in
            view.applyBorderColor(UIColor(Theme.ink))
        }
    }

    /// 테두리 색(CGColor)은 모드가 바뀌어도 저절로 바뀌지 않아 직접 다시 넣음.
    private func applyBorderColor(_ ink: UIColor) {
        let color = ink.resolvedColor(with: traitCollection).cgColor
        iconImage.layer.borderColor = color
        badge.layer.borderColor = color
        actionLabel.layer.borderColor = color
    }

    private func applyFonts(_ category: UIContentSizeCategory) {
        let traits = UITraitCollection(preferredContentSizeCategory: category)
        func font(_ size: CGFloat, _ weight: UIFont.Weight) -> UIFont {
            UIFontMetrics.default.scaledFont(for: .systemFont(ofSize: size, weight: weight), compatibleWith: traits)
        }
        badge.font = font(10, .heavy)
        advertiserLabel.font = font(11, .medium)
        headlineLabel.font = font(15, .bold)
        bodyLabel.font = font(12, .medium)
        actionLabel.font = font(14, .bold)
    }

    /// 높이 재기용. 모든 칸을 채우고 제목, 설명을 2줄 넘게 넣음 (2줄에서 잘림).
    func showLongestSample(category: UIContentSizeCategory) {
        applyFonts(category)
        let long = String(repeating: "광고 문구 길이 재기 ", count: 12)
        headlineLabel.text = long
        bodyLabel.text = long
        advertiserLabel.text = "광고주"
        actionLabel.text = "설치"
        for view in [headlineLabel, bodyLabel, advertiserLabel, actionLabel, iconImage] as [UIView] {
            view.isHidden = false
        }
    }

    /// 주어진 너비에서 내용에 맞는 높이.
    func fittingHeight(width: CGFloat) -> CGFloat {
        systemLayoutSizeFitting(
            CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        ).height
    }

    func show(_ ad: NativeAd, category: UIContentSizeCategory) {
        applyFonts(category)

        headlineLabel.text = ad.headline
        bodyLabel.text = ad.body
        bodyLabel.isHidden = ad.body == nil
        advertiserLabel.text = ad.advertiser
        advertiserLabel.isHidden = ad.advertiser == nil
        iconImage.image = ad.icon?.image
        iconImage.isHidden = ad.icon == nil
        actionLabel.text = ad.callToAction
        actionLabel.isHidden = ad.callToAction == nil

        // 칸을 다 채운 뒤에 연결해야 누름이 동작함.
        if nativeAd !== ad { nativeAd = ad }
        invalidateIntrinsicContentSize()
    }
}

/// 안쪽 여백이 있는 글자 칸 (광고 표시, 행동 버튼).
private final class PaddedLabel: UILabel {
    var insets = UIEdgeInsets.zero

    override func drawText(in rect: CGRect) {
        super.drawText(in: rect.inset(by: insets))
    }

    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(width: size.width + insets.left + insets.right, height: size.height + insets.top + insets.bottom)
    }
}
