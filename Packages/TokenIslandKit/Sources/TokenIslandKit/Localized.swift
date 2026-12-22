import Foundation

/// 이 패키지의 화면 문구. 기기 언어를 따름. 지원하지 않는 언어는 영어.
/// 문구 원문은 Localizable.xcstrings에 있음.
func L(_ key: String.LocalizationValue) -> String {
    String(localized: key, bundle: .module)
}
