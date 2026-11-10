import XCTest
import CloudKit
@testable import ChekiLens

@MainActor
final class CloudKitSyncManagerTests: XCTestCase {

    override func setUp() {
        super.setUp()
        UserDefaults.standard.removeObject(forKey: CloudKitSyncManager.syncEnabledStorageKey)
        UserDefaults.standard.removeObject(forKey: CloudKitSyncManager.lastSyncTimestampStorageKey)
        UserDefaults.standard.removeObject(forKey: StoreKitManager.proUnlockedStorageKey)
    }

    override func tearDown() {
        UserDefaults.standard.removeObject(forKey: CloudKitSyncManager.syncEnabledStorageKey)
        UserDefaults.standard.removeObject(forKey: CloudKitSyncManager.lastSyncTimestampStorageKey)
        UserDefaults.standard.removeObject(forKey: StoreKitManager.proUnlockedStorageKey)
        super.tearDown()
    }

    func test_syncState_disabledWhenToggleOff() {
        let mockContainer = MockCloudKitContainer(status: .available)
        let manager = CloudKitSyncManager(container: mockContainer, eagerRefresh: false)
        manager.isICloudSyncEnabled = false
        XCTAssertEqual(manager.syncState, .disabled)
        XCTAssertEqual(manager.syncStateDescription, L10n.tr("同步已關閉", "同期オフ"))
    }

    func test_syncState_accountStatusTransitions() async {
        let mockContainer = MockCloudKitContainer(status: .noAccount)
        let manager = CloudKitSyncManager(container: mockContainer, eagerRefresh: false)
        manager.isICloudSyncEnabled = true

        await manager.refreshAccountStatus()
        XCTAssertEqual(manager.accountStatusDescription, L10n.tr("未登入 iCloud", "iCloud 未サインイン"))
        if case .failed(let msg) = manager.syncState {
            XCTAssertTrue(msg.contains("Apple ID"))
        } else {
            XCTFail("應為 failed 狀態")
        }

        manager.setAccountStatusForTesting(.restricted)
        XCTAssertEqual(manager.accountStatusDescription, L10n.tr("帳號受限制", "アカウント制限中"))

        manager.setAccountStatusForTesting(.available)
        XCTAssertEqual(manager.accountStatusDescription, L10n.tr("已連接 iCloud", "iCloud 接続済み"))
    }

    func test_relativeTimeString() {
        let now = Date()
        XCTAssertEqual(CloudKitSyncManager.relativeTimeString(from: now), L10n.tr("已同步 (剛剛)", "同期完了 (たった今)"))

        let fiveMinsAgo = now.addingTimeInterval(-300)
        XCTAssertEqual(CloudKitSyncManager.relativeTimeString(from: fiveMinsAgo), L10n.tr("已同步 (5 分鐘前)", "同期完了 (5分前)"))

        let twoHoursAgo = now.addingTimeInterval(-7200)
        XCTAssertEqual(CloudKitSyncManager.relativeTimeString(from: twoHoursAgo), L10n.tr("已同步 (2 小時前)", "同期完了 (2時間前)"))
    }

    func test_applyMirroringEvent_tracksExportAndImportLifecycle() {
        let mockContainer = MockCloudKitContainer(status: .available)
        let manager = CloudKitSyncManager(container: mockContainer, eagerRefresh: false)
        manager.isICloudSyncEnabled = true
        manager.setAccountStatusForTesting(.available)

        manager.applyMirroringEvent(CloudKitMirroringEventSnapshot(kind: .export))
        XCTAssertEqual(manager.syncState, .syncing)

        let exportEnd = Date(timeIntervalSince1970: 1_750_000_000)
        manager.applyMirroringEvent(
            CloudKitMirroringEventSnapshot(kind: .export, endDate: exportEnd, succeeded: true)
        )
        XCTAssertEqual(manager.syncState, .succeeded(exportEnd))
        XCTAssertEqual(manager.lastSyncDate, exportEnd)

        let importFailEnd = Date(timeIntervalSince1970: 1_750_000_060)
        manager.applyMirroringEvent(
            CloudKitMirroringEventSnapshot(
                kind: .import,
                endDate: importFailEnd,
                succeeded: false,
                errorDescription: "網路逾時"
            )
        )
        XCTAssertEqual(manager.syncState, .failed("網路逾時"))
        XCTAssertEqual(manager.lastSyncDate, exportEnd)
    }

    func test_applyMirroringEvent_setupFailureBlocksTriggerSyncUntilRecovered() async {
        let mockContainer = MockCloudKitContainer(status: .available)
        let manager = CloudKitSyncManager(container: mockContainer, eagerRefresh: false)
        StoreKitManager.shared.setProUnlocked(true)
        manager.isICloudSyncEnabled = true
        manager.setAccountStatusForTesting(.available)

        let setupFailDate = Date(timeIntervalSince1970: 1_750_000_120)
        manager.applyMirroringEvent(
            CloudKitMirroringEventSnapshot(
                kind: .setup,
                endDate: setupFailDate,
                succeeded: false,
                errorDescription: "CloudKit Schema 未初始化"
            )
        )
        XCTAssertEqual(manager.syncState, .failed("CloudKit Schema 未初始化"))

        await manager.triggerSync()
        XCTAssertEqual(manager.syncState, .failed("CloudKit Schema 未初始化"))

        manager.applyMirroringEvent(
            CloudKitMirroringEventSnapshot(kind: .setup, endDate: setupFailDate.addingTimeInterval(5), succeeded: true)
        )
        XCTAssertEqual(manager.syncState, .idle)

        await manager.triggerSync()
        if case .succeeded = manager.syncState {
            XCTAssertNotNil(manager.lastSyncDate)
        } else {
            XCTFail("setup 恢復後應可完成觸發同步")
        }
    }

    func test_applyMirroringEvent_ignoredWhenSyncDisabled() {
        let mockContainer = MockCloudKitContainer(status: .available)
        let manager = CloudKitSyncManager(container: mockContainer, eagerRefresh: false)
        manager.isICloudSyncEnabled = false

        manager.applyMirroringEvent(
            CloudKitMirroringEventSnapshot(kind: .export, endDate: Date(), succeeded: true)
        )
        XCTAssertEqual(manager.syncState, .disabled)
        XCTAssertNil(manager.lastSyncDate)
    }
}
