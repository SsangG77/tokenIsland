import CryptoKit
import Foundation

/// 빌드가 배포된 경로.
enum BuildChannel {
    /// TestFlight(또는 개발용 기기 빌드)이면 true. App Store 빌드와 시뮬레이터는 false.
    static let isTestFlight: Bool = {
        #if targetEnvironment(simulator)
        return false
        #else
        return Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
        #endif
    }()
}

/// 개발자 모드 비밀번호 확인. 비밀번호 원문은 코드에 두지 않고 해시만 둠.
enum DeveloperGate {
    private static let salt = "tokenisland.dev.v1:"
    private static let digest = "d22f131ea4709185b040073fb14bb7b22275a6cc468c5974359fb1d94654d704"

    static func matches(_ code: String) -> Bool {
        let hash = SHA256.hash(data: Data((salt + code).utf8))
        return hash.map { String(format: "%02x", $0) }.joined() == digest
    }
}

/// 시뮬레이터 화면 확인용 실행 인자. 디버그 시뮬레이터 빌드에서만 동작하고 그 밖의 빌드에서는 항상 꺼짐.
/// 예: `-debugDemo YES -debugTab analytics -debugPeriod 12h`
enum DebugLaunch {
    #if DEBUG && targetEnvironment(simulator)
    /// 더미 값으로 전체 화면을 채움.
    static let isDemo = UserDefaults.standard.bool(forKey: "debugDemo")
    /// 처음 열 탭. "analytics", "island", "settings".
    static let tab = UserDefaults.standard.string(forKey: "debugTab")
    /// 분석 화면 사용 기록의 처음 기간. 예: "12h".
    static let period = UserDefaults.standard.string(forKey: "debugPeriod")
    /// 더미 기록에서 최근 5시간을 비움. 앱을 닫아 둬 기록이 없는 상황 재현용.
    static let isSparse = UserDefaults.standard.bool(forKey: "debugSparse")
    /// 더미 값은 두고 무료 화면으로 봄. 잠금 표시 확인용.
    static let isFree = UserDefaults.standard.bool(forKey: "debugFree")
    /// 앱 대신 잠금화면 Live Activity 카드 모음을 띄움. 기기를 잠그지 않고 카드 확인용.
    static let isLockCard = UserDefaults.standard.bool(forKey: "debugLockCard")
    #else
    static let isDemo = false
    static let tab: String? = nil
    static let period: String? = nil
    static let isSparse = false
    static let isFree = false
    static let isLockCard = false
    #endif
}
