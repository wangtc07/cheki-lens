import Foundation
import CloudKit
import CoreData
import OSLog

// MARK: - CloudKitMirroringEventSnapshot

/// 將 `NSPersistentCloudKitContainer.Event` 封裝為可測試之輕量值型別
public struct CloudKitMirroringEventSnapshot: Equatable, Sendable {
    public enum EventKind: Equatable, Sendable {
        case setup
        case `import`
        case export
    }

    public let kind: EventKind
    public let endDate: Date?
    public let succeeded: Bool
    public let errorDescription: String?

    public init(
        kind: EventKind,
        endDate: Date? = nil,
        succeeded: Bool = true,
        errorDescription: String? = nil
    ) {
        self.kind = kind
        self.endDate = endDate
        self.succeeded = succeeded
        self.errorDescription = errorDescription
    }

    public init(event: NSPersistentCloudKitContainer.Event) {
        switch event.type {
        case .setup:
            self.kind = .setup
        case .import:
            self.kind = .import
        case .export:
            self.kind = .export
        @unknown default:
            self.kind = .export
        }
        self.endDate = event.endDate
        self.succeeded = event.succeeded
        self.errorDescription = event.error?.localizedDescription
    }
}

// MARK: - CloudKitSyncState

/// iCloud 同步狀態機
public enum CloudKitSyncState: Equatable, Sendable {
    case idle
    case syncing
    case succeeded(Date)
    case failed(String)
    case disabled

    public var isSyncing: Bool {
        if case .syncing = self { return true }
        return false
    }
}

// MARK: - CloudKitContainerProtocol

/// 封裝 CloudKit Container 操作之協議（支援 Live 與 Mock 注入測試）
public protocol CloudKitContainerProtocol: Sendable {
    func fetchAccountStatus() async throws -> CKAccountStatus
    func checkConnection() async throws
}

// MARK: - CloudKitEntitlementChecker

/// 檢查當前執行環境是否具備 CloudKit 權限與憑證
public enum CloudKitEntitlementChecker {
    /// 檢查當前執行環境是否具備 CloudKit 權限（實體裝置需在 provisioning profile 內包含 CloudKit 權限）
    public static var isCloudKitEntitled: Bool {
        #if targetEnvironment(simulator)
        return true
        #else
        let provisionURL = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision")
            ?? Bundle.main.bundleURL.appendingPathComponent("embedded.mobileprovision")
        guard FileManager.default.fileExists(atPath: provisionURL.path),
              let data = try? Data(contentsOf: provisionURL) else {
            // App Store 或 TestFlight 發布版會移除 embedded.mobileprovision，依賴系統簽署
            return true
        }
        // embedded.mobileprovision 為 DER/ASN.1 格式二進位簽署檔案，必須使用 .isoLatin1 解碼以完整讀取內嵌之 XML Plist
        guard let content = String(data: data, encoding: .isoLatin1) else {
            return false
        }
        return content.contains("com.apple.developer.icloud-container-identifiers") ||
               content.contains("com.apple.developer.icloud-services")
        #endif
    }
}

// MARK: - LiveCloudKitContainer

/// 正式環境使用之 CloudKit Container 包裝
public final class LiveCloudKitContainer: CloudKitContainerProtocol, @unchecked Sendable {
    private let customContainer: CKContainer?

    public init(container: CKContainer? = nil) {
        self.customContainer = container
    }

    private var resolvedContainer: CKContainer? {
        if let customContainer {
            return customContainer
        }
        guard CloudKitEntitlementChecker.isCloudKitEntitled else {
            return nil
        }
        return CKContainer.default()
    }

    public func fetchAccountStatus() async throws -> CKAccountStatus {
        guard let container = resolvedContainer else {
            return .couldNotDetermine
        }
        return try await container.accountStatus()
    }

    public func checkConnection() async throws {
        guard let container = resolvedContainer else {
            throw NSError(
                domain: "CKErrorDomain",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: L10n.tr("此裝置/憑證未啟用 CloudKit 權限", "この端末/プロファイルではCloudKitが無効です")]
            )
        }
        let _ = try await container.privateCloudDatabase.allRecordZones()
    }
}

// MARK: - MockCloudKitContainer

/// 單元測試與離線預覽使用之 Mock 容器
public final class MockCloudKitContainer: CloudKitContainerProtocol, @unchecked Sendable {
    public var status: CKAccountStatus
    public var shouldThrow: Bool

    public init(status: CKAccountStatus = .available, shouldThrow: Bool = false) {
        self.status = status
        self.shouldThrow = shouldThrow
    }

    public func fetchAccountStatus() async throws -> CKAccountStatus {
        if shouldThrow {
            throw NSError(domain: "CKErrorDomain", code: 1, userInfo: [NSLocalizedDescriptionKey: "模擬網路連線異常"])
        }
        return status
    }

    public func checkConnection() async throws {
        if shouldThrow {
            throw NSError(domain: "CKErrorDomain", code: 1, userInfo: [NSLocalizedDescriptionKey: "模擬資料庫連線失敗"])
        }
    }
}

// MARK: - CloudKitSyncManaging

/// 提供給單元測試與 UI 注入之同步管理器協議
@MainActor
public protocol CloudKitSyncManaging: AnyObject {
    var accountStatus: CKAccountStatus { get }
    var syncState: CloudKitSyncState { get }
    var lastSyncDate: Date? { get }
    var isICloudSyncEnabled: Bool { get set }
    var canSync: Bool { get }
    var accountStatusDescription: String { get }
    var syncStateDescription: String { get }

    func refreshAccountStatus() async
    func triggerSync() async
}

// MARK: - CloudKitSyncManager

/// 管理 iCloud 帳號狀態、CloudKit 同步生命週期與最後同步記錄的核心服務
@Observable
@MainActor
public final class CloudKitSyncManager: CloudKitSyncManaging {

    public static let shared = CloudKitSyncManager()

    // MARK: Storage Keys

    public static let syncEnabledStorageKey = "isICloudSyncEnabled"
    public static let lastSyncTimestampStorageKey = "lastICloudSyncTimestamp"

    // MARK: State

    public private(set) var accountStatus: CKAccountStatus = .couldNotDetermine
    public private(set) var syncState: CloudKitSyncState = .idle
    public private(set) var lastSyncDate: Date?

    /// 使用者偏好開關：是否啟用 iCloud 多裝置同步（需搭配 Pro 買斷版）
    public var isICloudSyncEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isICloudSyncEnabled, forKey: Self.syncEnabledStorageKey)
            updateSyncState()
        }
    }

    @ObservationIgnored
    private let logger = Logger(subsystem: "com.chekilens.app", category: "CloudKitSyncManager")

    @ObservationIgnored
    private var accountChangeListenerTask: Task<Void, Never>?

    @ObservationIgnored
    private var mirroringEventListenerTask: Task<Void, Never>?

    @ObservationIgnored
    private var liveMirroringError: String?

    @ObservationIgnored
    private let container: CloudKitContainerProtocol

    @ObservationIgnored
    private let checkLiveContainerStatus: Bool

    // MARK: Init

    public init(container: CloudKitContainerProtocol? = nil, eagerRefresh: Bool = false) {
        self.checkLiveContainerStatus = (container == nil)
        self.container = container ?? LiveCloudKitContainer()
        self.isICloudSyncEnabled = UserDefaults.standard.object(forKey: Self.syncEnabledStorageKey) as? Bool ?? true
        if let timestamp = UserDefaults.standard.object(forKey: Self.lastSyncTimestampStorageKey) as? Double {
            self.lastSyncDate = Date(timeIntervalSince1970: timestamp)
        }
        setupAccountChangeListener()
        setupMirroringEventListener()
        if eagerRefresh {
            Task {
                await refreshAccountStatus()
            }
        }
    }

    deinit {
        accountChangeListenerTask?.cancel()
        mirroringEventListenerTask?.cancel()
    }

    // MARK: Account & Mirroring Monitoring

    private func setupAccountChangeListener() {
        guard CloudKitEntitlementChecker.isCloudKitEntitled else { return }
        accountChangeListenerTask = Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: .CKAccountChanged) {
                guard let self else { return }
                self.logger.info("檢測到 Apple ID / iCloud 帳號變更通知，重新檢查帳號狀態")
                await self.refreshAccountStatus()
            }
        }
    }

    private func setupMirroringEventListener() {
        guard checkLiveContainerStatus else { return }
        mirroringEventListenerTask = Task { [weak self] in
            for await notification in NotificationCenter.default.notifications(
                named: NSPersistentCloudKitContainer.eventChangedNotification
            ) {
                guard let self else { return }
                guard ModelContainerProvider.isLiveCloudKitActive else { continue }
                guard let event = notification.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey]
                        as? NSPersistentCloudKitContainer.Event else {
                    continue
                }
                self.applyMirroringEvent(CloudKitMirroringEventSnapshot(event: event))
            }
        }
    }

    /// 接收 CoreData CloudKit Mirroring 事件快照並更新真實同步狀態
    public func applyMirroringEvent(_ event: CloudKitMirroringEventSnapshot) {
        guard isICloudSyncEnabled else {
            syncState = .disabled
            return
        }

        if let endDate = event.endDate {
            if !event.succeeded || event.errorDescription != nil {
                let message = event.errorDescription
                    ?? L10n.tr("iCloud 資料庫同步失敗", "iCloud データベースの同期に失敗しました")
                if event.kind == .setup {
                    liveMirroringError = message
                }
                logger.error("CloudKit Mirroring 事件失敗 (\(String(describing: event.kind))): \(message)")
                syncState = .failed(message)
                return
            }

            liveMirroringError = nil
            switch event.kind {
            case .import, .export:
                if lastSyncDate == nil || endDate >= lastSyncDate! {
                    lastSyncDate = endDate
                    UserDefaults.standard.set(endDate.timeIntervalSince1970, forKey: Self.lastSyncTimestampStorageKey)
                }
                syncState = .succeeded(lastSyncDate ?? endDate)
                logger.info("CloudKit Mirroring \(String(describing: event.kind)) 完成於: \(endDate)")
            case .setup:
                if case .syncing = syncState {
                    updateSyncState()
                } else if case .failed = syncState {
                    updateSyncState()
                }
            }
        } else {
            switch event.kind {
            case .import, .export:
                syncState = .syncing
            case .setup:
                break
            }
        }
    }

    /// 重新查詢系統 Apple ID 的 iCloud 狀態
    public func refreshAccountStatus() async {
        guard CloudKitEntitlementChecker.isCloudKitEntitled else {
            self.accountStatus = .couldNotDetermine
            updateSyncState()
            return
        }
        do {
            let status = try await container.fetchAccountStatus()
            self.accountStatus = status
            self.logger.info("iCloud 帳號狀態更新為: \(String(describing: status.rawValue))")
            updateSyncState()
        } catch {
            self.logger.error("查詢 iCloud 帳號狀態失敗: \(error.localizedDescription)")
            self.accountStatus = .couldNotDetermine
            self.syncState = .failed(error.localizedDescription)
        }
    }

    /// 手動設定帳號狀態（供測試與模擬使用）
    public func setAccountStatusForTesting(_ status: CKAccountStatus) {
        self.accountStatus = status
        updateSyncState()
    }

    /// 手動設定同步狀態（供測試使用）
    public func setSyncStateForTesting(_ state: CloudKitSyncState) {
        self.syncState = state
    }

    // MARK: Synchronization Actions

    /// 手動觸發立即同步
    public func triggerSync() async {
        guard canSync else {
            logger.warning("目前不具備同步條件 (canSync == false)，略過同步請求")
            return
        }

        if let containerBlocker = liveContainerBlockerMessage() {
            syncState = .failed(containerBlocker)
            logger.error("CloudKit 本地資料庫未就緒，略過假性同步回報: \(containerBlocker)")
            return
        }

        syncState = .syncing
        logger.info("手動觸發 iCloud 雲端同步...")

        do {
            try await container.checkConnection()
            let now = Date()
            self.lastSyncDate = now
            UserDefaults.standard.set(now.timeIntervalSince1970, forKey: Self.lastSyncTimestampStorageKey)
            self.syncState = .succeeded(now)
            self.logger.info("iCloud 雲端連線檢查完成，交由 SwiftData 背景佇列同步於: \(now)")
        } catch {
            self.logger.error("iCloud 雲端同步失敗: \(error.localizedDescription)")
            self.syncState = .failed(error.localizedDescription)
        }
    }

    private func liveContainerBlockerMessage() -> String? {
        guard checkLiveContainerStatus else { return liveMirroringError }
        if let fallbackError = ModelContainerProvider.liveCloudKitFallbackError {
            return L10n.tr("資料庫未連上 CloudKit：\(fallbackError)", "CloudKit データベース接続エラー：\(fallbackError)")
        }
        if ModelContainerProvider.shouldEnableCloudKitSync() && !ModelContainerProvider.isLiveCloudKitActive {
            return L10n.tr("請重新啟動 App 以啟用 iCloud 雲端同步", "iCloud 同期を有効にするにはアプリを再起動してください")
        }
        if let liveMirroringError {
            return liveMirroringError
        }
        return nil
    }

    /// 更新內部同步狀態機
    private func updateSyncState() {
        if !isICloudSyncEnabled {
            syncState = .disabled
            return
        }

        if let containerBlocker = liveContainerBlockerMessage() {
            syncState = .failed(containerBlocker)
            return
        }

        switch accountStatus {
        case .available:
            if let date = lastSyncDate {
                syncState = .succeeded(date)
            } else {
                syncState = .idle
            }
        case .noAccount:
            syncState = .failed(L10n.tr("請在 iOS「設定」中登入 Apple ID", "iOS「設定」でApple IDにサインインしてください"))
        case .restricted:
            syncState = .failed(L10n.tr("iCloud 存取受到系統限制", "iCloudアクセスが制限されています"))
        case .temporarilyUnavailable:
            syncState = .failed(L10n.tr("iCloud 服務暫時無法使用", "iCloudサービスは一時的に利用できません"))
        case .couldNotDetermine:
            syncState = .idle
        @unknown default:
            syncState = .idle
        }
    }

    // MARK: Computed Helpers

    /// 是否具備啟用同步的完整條件（登入 iCloud ＋ 開啟同步開關 ＋ 解鎖 Pro ＋ 憑證支援）
    public var canSync: Bool {
        CloudKitEntitlementChecker.isCloudKitEntitled && accountStatus == .available && isICloudSyncEnabled && StoreKitManager.shared.isProUnlocked
    }

    /// 帳號狀態在地化描述
    public var accountStatusDescription: String {
        guard CloudKitEntitlementChecker.isCloudKitEntitled else {
            return L10n.tr("憑證未啟用 iCloud", "iCloud未設定")
        }
        switch accountStatus {
        case .available:
            return L10n.tr("已連接 iCloud", "iCloud 接続済み")
        case .noAccount:
            return L10n.tr("未登入 iCloud", "iCloud 未サインイン")
        case .restricted:
            return L10n.tr("帳號受限制", "アカウント制限中")
        case .temporarilyUnavailable:
            return L10n.tr("服務暫時無法使用", "サービス一時利用不可")
        case .couldNotDetermine:
            return L10n.tr("檢查中...", "確認中...")
        @unknown default:
            return L10n.tr("未知狀態", "不明なステータス")
        }
    }

    /// 同步狀態在地化描述
    public var syncStateDescription: String {
        guard CloudKitEntitlementChecker.isCloudKitEntitled else {
            return L10n.tr("個人憑證無 CloudKit", "CloudKit未対応")
        }
        switch syncState {
        case .idle:
            if !StoreKitManager.shared.isProUnlocked {
                return L10n.tr("升級 Pro 解鎖多裝置同步", "Proにアップグレードして同期")
            }
            return L10n.tr("待命", "待機中")
        case .syncing:
            return L10n.tr("正在與 iCloud 同步...", "iCloud と同期中...")
        case .succeeded(let date):
            return Self.relativeTimeString(from: date)
        case .failed(let message):
            return message
        case .disabled:
            return L10n.tr("同步已關閉", "同期オフ")
        }
    }

    /// 相對時間字串（例如：「已同步 (剛剛)」、「已同步 (5 分鐘前)」）
    public static func relativeTimeString(from date: Date) -> String {
        let seconds = Date().timeIntervalSince(date)
        if seconds < 60 {
            return L10n.tr("已同步 (剛剛)", "同期完了 (たった今)")
        } else if seconds < 3600 {
            let minutes = max(1, Int(seconds / 60))
            return L10n.tr("已同步 (\(minutes) 分鐘前)", "同期完了 (\(minutes)分前)")
        } else if seconds < 86400 {
            let hours = max(1, Int(seconds / 3600))
            return L10n.tr("已同步 (\(hours) 小時前)", "同期完了 (\(hours)時間前)")
        } else {
            let formatter = DateFormatter()
            formatter.dateStyle = .short
            formatter.timeStyle = .short
            return L10n.tr("已同步 (\(formatter.string(from: date)))", "同期完了 (\(formatter.string(from: date)))")
        }
    }
}
