import XCTest
import CoreGraphics
@testable import ChekiLens

@MainActor
final class MultiDeviceAndLocalizationTests: XCTestCase {

    private var previousLanguageValue: Any?

    override func setUp() async throws {
        try await super.setUp()
        previousLanguageValue = UserDefaults.standard.object(forKey: L10n.storageKey)
    }

    override func tearDown() async throws {
        if let previousLanguageValue {
            UserDefaults.standard.set(previousLanguageValue, forKey: L10n.storageKey)
        } else {
            UserDefaults.standard.removeObject(forKey: L10n.storageKey)
        }
        try await super.tearDown()
    }

    // MARK: - 1. ChekiDetailLayout (iPad 橫向不誤觸發窄螢幕緊湊模式)

    func test_detailCompactLandscapeChrome_phoneVsIPad() {
        // iPhone 12 mini / 18 Pro 直向與橫向
        XCTAssertFalse(ChekiDetailLayout.usesCompactLandscapeChrome(for: CGSize(width: 375, height: 812)))
        XCTAssertTrue(ChekiDetailLayout.usesCompactLandscapeChrome(for: CGSize(width: 812, height: 375)))
        XCTAssertTrue(ChekiDetailLayout.usesCompactLandscapeChrome(for: CGSize(width: 874, height: 402)))
        XCTAssertTrue(ChekiDetailLayout.usesCompactLandscapeChrome(for: CGSize(width: 956, height: 440)))

        // iPad mini / 11" / 13" 直向與橫向皆應維持標準全尺寸 工具列與縮圖膠卷
        XCTAssertFalse(ChekiDetailLayout.usesCompactLandscapeChrome(for: CGSize(width: 744, height: 1133)))
        XCTAssertFalse(ChekiDetailLayout.usesCompactLandscapeChrome(for: CGSize(width: 1133, height: 744)))
        XCTAssertFalse(ChekiDetailLayout.usesCompactLandscapeChrome(for: CGSize(width: 1024, height: 1366)))
        XCTAssertFalse(ChekiDetailLayout.usesCompactLandscapeChrome(for: CGSize(width: 1366, height: 1024)))

        // 邊界檢查
        XCTAssertTrue(ChekiDetailLayout.usesCompactLandscapeChrome(for: CGSize(width: 900, height: 519)))
        XCTAssertFalse(ChekiDetailLayout.usesCompactLandscapeChrome(for: CGSize(width: 900, height: 520)))
        XCTAssertFalse(ChekiDetailLayout.usesCompactLandscapeChrome(for: CGSize(width: 400, height: 400)))
    }

    // MARK: - 2. BatchPairingLayout (多裝置響應式欄數)

    func test_batchPairingWorkbenchColumnCount() {
        XCTAssertEqual(BatchPairingLayout.workbenchColumnCount(isRegularWidth: false, isLandscape: false), 2)
        XCTAssertEqual(BatchPairingLayout.workbenchColumnCount(isRegularWidth: false, isLandscape: true), 3)
        XCTAssertEqual(BatchPairingLayout.workbenchColumnCount(isRegularWidth: true, isLandscape: false), 3)
        XCTAssertEqual(BatchPairingLayout.workbenchColumnCount(isRegularWidth: true, isLandscape: true), 4)
    }

    // MARK: - 3. L10n & VisionError 繁中 / 日文雙語驗證

    func test_l10nSwitchesBetweenTraditionalChineseAndJapanese() {
        UserDefaults.standard.set(AppLanguageMode.traditionalChinese.rawValue, forKey: L10n.storageKey)
        XCTAssertFalse(L10n.isJapanese)
        XCTAssertEqual(L10n.tr("繁體字串", "日本語文字列"), "繁體字串")
        XCTAssertEqual(AppLanguageMode.system.displayName, "跟隨系統")

        UserDefaults.standard.set(AppLanguageMode.japanese.rawValue, forKey: L10n.storageKey)
        XCTAssertTrue(L10n.isJapanese)
        XCTAssertEqual(L10n.tr("繁體字串", "日本語文字列"), "日本語文字列")
        XCTAssertEqual(AppLanguageMode.system.displayName, "システム設定に従う")
    }

    func test_visionErrorDescriptionsAreLocalizedInZhHantAndJa() {
        UserDefaults.standard.set(AppLanguageMode.traditionalChinese.rawValue, forKey: L10n.storageKey)
        XCTAssertEqual(VisionError.imageLoadFailed("IMG_001.jpg").errorDescription, "無法載入圖片：IMG_001.jpg")
        XCTAssertEqual(VisionError.preprocessFailed.errorDescription, "影像預處理失敗")
        XCTAssertEqual(VisionError.detectionFailed.errorDescription, "三層偵測均失敗，無法找到拍立得邊框")
        XCTAssertEqual(VisionError.perspectiveCorrectionFailed.errorDescription, "透視校正失敗")

        UserDefaults.standard.set(AppLanguageMode.japanese.rawValue, forKey: L10n.storageKey)
        XCTAssertEqual(VisionError.imageLoadFailed("IMG_001.jpg").errorDescription, "画像を読み込めません：IMG_001.jpg")
        XCTAssertEqual(VisionError.preprocessFailed.errorDescription, "画像の前処理に失敗しました")
        XCTAssertEqual(VisionError.detectionFailed.errorDescription, "チェキの枠を検出できませんでした")
        XCTAssertEqual(VisionError.perspectiveCorrectionFailed.errorDescription, "台形補正に失敗しました")
    }
}
