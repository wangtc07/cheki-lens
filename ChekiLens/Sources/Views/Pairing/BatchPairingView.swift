import SwiftUI
import SwiftData
import PhotosUI
import Vision
import ImageIO
import UIKit

// MARK: - CameraSessionPhoto

/// 相機關閉後送進與「讀入」相同的配對工作台的一張快門照片。
struct CameraSessionPhoto: Identifiable, Sendable {
    let id: UUID
    let shutterDate: Date
    var imageData: Data
}

/// 相機關閉後要打開的編輯頁。照片放在這個值裡，避免第一次打開時讀到空清單。
struct CaptureReviewRequest: Identifiable {
    let id = UUID()
    let photos: [CameraSessionPhoto]
    let member: IdolMember?
}

// MARK: - BatchPairingMode (三段配對模式)

enum BatchPairingMode: String, CaseIterable, Identifiable {
    case singleOnly = "直接執行"
    case autoPair   = "自動配對"
    case manualPair = "手動配對"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .singleOnly:
            return L10n.tr("直接執行", "そのまま実行")
        case .autoPair:
            return L10n.tr("自動配對", "自動ペアリング")
        case .manualPair:
            return L10n.tr("手動配對", "手動ペアリング")
        }
    }
}

// MARK: - DetectedPhotoSide (Vision 正反面特徵分類)

enum DetectedPhotoSide: String, Sendable {
    case analyzing   = "分析中"
    case likelyFront = "正面"
    case likelyBack  = "背面"

    var displayName: String {
        switch self {
        case .analyzing:
            return L10n.tr("分析中", "解析中")
        case .likelyFront:
            return L10n.tr("正面", "表面")
        case .likelyBack:
            return L10n.tr("背面", "裏面")
        }
    }
}

// MARK: - StagingChekiPhoto (工作台單張相片暫存項目 — 支援背景預先偵測拍立得邊界、透視裁切預覽與 OCR)

struct StagingChekiPhoto: Identifiable, Equatable {
    let id: UUID
    /// 原始匯入順序編號（從 1 開始）
    var sequenceNumber: Int
    var title: String
    /// 對應 iOS 原生相簿之 `PHAsset.localIdentifier`（確保直接修改原圖不新增重複照片）
    var assetIdentifier: String? = nil
    /// 原始未裁切圖片資料（供事後進入四頂點手動編輯器或復原原圖時保留完整外圍區域）
    var imageData: Data
    var uiImage: UIImage
    var detectedSide: DetectedPhotoSide
    var detectionNote: String

    /// 背景預先偵測邊界並透視拉直後的圖片資料與預覽圖
    var croppedImageData: Data? = nil
    var croppedUIImage: UIImage? = nil
    /// 背景預先偵測出的正規化四頂點座標 JSON (`[TL, TR, BR, BL]`)
    var normalizedCornersJSON: String? = nil
    /// 背景預先辨識出的手寫日期 OCR 結果（若判斷無日期或使用者設為空白則為 nil）
    var detectedOCRDate: Date? = nil
    /// 使用者是否已手動設定或清除此相片的拍攝日期
    var hasManuallyModifiedDate: Bool = false
    /// 背景預先辨識出的具體相紙規格（Instax Mini / Square / Wide）
    var resolvedFilmFormat: FilmFormat = .mini
    /// 使用者是否已手動指定此相片的相紙規格
    var hasManuallyModifiedFormat: Bool = false
    /// 是否正在背景執行邊界偵測
    var isDetectingBoundary: Bool = false
    /// 圖片尚未從 JPEG 轉成可顯示的圖。為 false 時卡片先占位，圖片區顯示讀取中。
    var isImageReady: Bool = true
    /// 是否已完成背景邊界偵測
    var hasCompletedBoundaryDetection: Bool = false
    /// 使用者是否選擇復原為原始未裁切圖片
    var isRevertedToOriginal: Bool = false
    /// 按下快門或開始匯入的時間。歸檔時寫入 App 內的原始拍攝日期，不覆寫判斷日期。
    var shutterDate: Date = Date()
    /// 旋轉或替換影像後遞增，讓卡片即使 JPEG 大小相近也會重繪。
    var contentRevision: Int = 0
    /// 單張照片專屬邊界微調百分比（若為 nil 則使用全域預設 defaultBorderInsetPercentage）
    var borderInsetPercentage: Double? = nil

    /// 已有可顯示的原圖（含快速預覽）。空白占位圖的尺寸為 0。
    var hasVisibleImage: Bool {
        uiImage.size.width > 1 && uiImage.size.height > 1
    }

    /// 工作台卡片優先顯示已裁切預覽圖；若已選擇復原原圖或尚在背景偵測中則顯示原圖
    var displayUIImage: UIImage {
        if isRevertedToOriginal {
            return uiImage
        }
        return croppedUIImage ?? uiImage
    }

    /// 卡片右上角顯示用的簡短相紙規格名稱（Mini / Square / Wide）
    var shortFormatBadgeText: String {
        switch resolvedFilmFormat.concreteFormat {
        case .mini: return "Mini"
        case .square: return "Square"
        case .wide: return "Wide"
        case .auto: return "Mini"
        }
    }

    /// 卡片右上角顯示用的辨識日期字串（若無辨識出日期則回傳 nil，顯示空白）
    var formattedDetectedDateString: String? {
        guard let date = detectedOCRDate else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy.MM.dd"
        return formatter.string(from: date)
    }

    static func == (lhs: StagingChekiPhoto, rhs: StagingChekiPhoto) -> Bool {
        lhs.id == rhs.id &&
        lhs.sequenceNumber == rhs.sequenceNumber &&
        lhs.title == rhs.title &&
        lhs.assetIdentifier == rhs.assetIdentifier &&
        lhs.detectedSide == rhs.detectedSide &&
        lhs.detectionNote == rhs.detectionNote &&
        lhs.isDetectingBoundary == rhs.isDetectingBoundary &&
        lhs.isImageReady == rhs.isImageReady &&
        lhs.hasCompletedBoundaryDetection == rhs.hasCompletedBoundaryDetection &&
        lhs.isRevertedToOriginal == rhs.isRevertedToOriginal &&
        lhs.normalizedCornersJSON == rhs.normalizedCornersJSON &&
        lhs.detectedOCRDate == rhs.detectedOCRDate &&
        lhs.hasManuallyModifiedDate == rhs.hasManuallyModifiedDate &&
        lhs.resolvedFilmFormat == rhs.resolvedFilmFormat &&
        lhs.hasManuallyModifiedFormat == rhs.hasManuallyModifiedFormat &&
        lhs.croppedImageData?.count == rhs.croppedImageData?.count &&
        lhs.borderInsetPercentage == rhs.borderInsetPercentage &&
        lhs.contentRevision == rhs.contentRevision
    }
}

// MARK: - ChekiPairingSlot (配對工作台中的一筆輸出單元：支援個別指派成員、正反雙面撲克牌展開或單面)

struct ChekiPairingSlot: Identifiable, Equatable {
    let id: UUID
    var frontPhoto: StagingChekiPhoto
    var backPhoto: StagingChekiPhoto?
    /// 每張（或每組）拍立得可獨立指派 1 至多位歸檔成員（支援多人合照或同一批上傳不同人的拍立得）
    var assignedMembers: [IdolMember]

    var assignedMember: IdolMember? {
        get { assignedMembers.first }
        set {
            if let member = newValue {
                assignedMembers = [member]
            } else {
                assignedMembers = []
            }
        }
    }

    init(
        id: UUID,
        frontPhoto: StagingChekiPhoto,
        backPhoto: StagingChekiPhoto?,
        assignedMembers: [IdolMember] = []
    ) {
        self.id = id
        self.frontPhoto = frontPhoto
        self.backPhoto = backPhoto
        self.assignedMembers = assignedMembers
    }

    init(
        id: UUID,
        frontPhoto: StagingChekiPhoto,
        backPhoto: StagingChekiPhoto?,
        assignedMember: IdolMember?
    ) {
        self.id = id
        self.frontPhoto = frontPhoto
        self.backPhoto = backPhoto
        self.assignedMembers = assignedMember.map { [$0] } ?? []
    }

    var isPaired: Bool {
        backPhoto != nil
    }

    var sequenceSummaryTitle: String {
        if let back = backPhoto {
            return "#\(frontPhoto.sequenceNumber) + #\(back.sequenceNumber)"
        }
        return "#\(frontPhoto.sequenceNumber)"
    }

    /// 此組拍立得目前採用的具體相紙規格（Instax Mini / Square / Wide）
    var concreteFilmFormat: FilmFormat {
        frontPhoto.resolvedFilmFormat.concreteFormat
    }

    /// 此組拍立得右上角顯示的簡短相紙規格名稱（Mini / Square / Wide）
    var shortFormatBadgeText: String {
        frontPhoto.shortFormatBadgeText
    }

    /// 此組拍立得辨識或手動設定的日期（正面優先，若正面無日期則取背面；若皆無則為 nil 顯示空白）
    var effectiveOCRDate: Date? {
        if frontPhoto.hasManuallyModifiedDate {
            return frontPhoto.detectedOCRDate
        }
        return frontPhoto.detectedOCRDate ?? backPhoto?.detectedOCRDate
    }

    /// 此組拍立得右上角顯示的日期字串（若無日期則回傳 nil，顯示空白）
    var formattedDetectedDateString: String? {
        guard let date = effectiveOCRDate else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy.MM.dd"
        return formatter.string(from: date)
    }

    /// Vision 雙正面防呆警示：當正反兩張都被 AI 判定為「正面」時觸發警告
    var isDoubleFrontWarning: Bool {
        guard let back = backPhoto else { return false }
        return frontPhoto.detectedSide == .likelyFront && back.detectedSide == .likelyFront
    }

    /// 正反順序顛倒提示：當第一張為背面、第二張為正面時提示可一鍵對調
    var isReversedOrderWarning: Bool {
        guard let back = backPhoto else { return false }
        return frontPhoto.detectedSide == .likelyBack && back.detectedSide == .likelyFront
    }

    static func == (lhs: ChekiPairingSlot, rhs: ChekiPairingSlot) -> Bool {
        lhs.id == rhs.id &&
        lhs.frontPhoto == rhs.frontPhoto &&
        lhs.backPhoto == rhs.backPhoto &&
        lhs.assignedMembers.map(\.id) == rhs.assignedMembers.map(\.id)
    }
}

// MARK: - BatchPairingView (Task 4.4: 批次配對工作台 — 格狀相簿檢視 + 撲克牌正反展開 + 多層多選成員歸檔設定)

enum BatchPairingLayout {
    static func workbenchColumnCount(isRegularWidth: Bool, isLandscape: Bool) -> Int {
        if isRegularWidth {
            return isLandscape ? 4 : 3
        }
        return isLandscape ? 3 : 2
    }
}

/// 批次相簿匯入與正反面配對工作台
/// - 採用與相簿一覽相同的 **格狀檢視 (`LazyVGrid`)**
/// - 正反雙面配對項目採用 **撲克牌兩張扇形展開樣式 (`Playing-Card Fan`)**，直覺呈現正反疊合關係
/// - 支援 **多層選擇 Multiple Select（團體 ➔ 成員，最後可新增成員）**，並提供 **「全部套用」** 與 **「選擇套用（多選照片後確認一次套用）」**
struct BatchPairingView: View {

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Query(sort: \ChekiItem.capturedAt, order: .reverse) private var existingChekiItems: [ChekiItem]
    @Query(sort: \IdolGroup.sortOrder, order: .forward) private var idolGroups: [IdolGroup]
    @Query(sort: \IdolMember.sortOrder, order: .forward) private var idolMembers: [IdolMember]
    @AppStorage("hasSeenBatchPairingCoachMark") private var hasSeenCoachMark: Bool = false
    @AppStorage("autoSyncToPhotosLibrary") private var autoSyncToPhotos: Bool = true
    @AppStorage("defaultBorderInsetPercentage") private var defaultBorderInsetPercentage: Double = 0.0

    let initialPickerItems: [PhotosPickerItem]
    let initialSessionPhotos: [CameraSessionPhoto]
    let defaultMember: IdolMember?
    let initialPreloadedSlots: [ChekiPairingSlot]
    let stagingHeaderTitle: String?
    let stagingGroupTitle: String?
    let onCompleteStagingEdit: (([ChekiPairingSlot]) -> Void)?

    @State private var pairingMode: BatchPairingMode = .autoPair
    @State private var allPhotos: [StagingChekiPhoto] = []
    @State private var slots: [ChekiPairingSlot] = []

    /// 記錄每張相片已指派的成員清單（切換配對模式或拆開/重組時保留各自的成員設定）
    @State private var photoMemberAssignment: [UUID: [IdolMember]] = [:]

    /// 上方「歸檔成員」多層選擇 (Multiple Select) 當前勾選的目標成員清單
    @State private var selectedTargetMembers: [IdolMember] = []

    /// 「選擇套用」模式：開啟後可多選下方拍立得卡片，再按「確認套用」一次套用所選成員
    @State private var isSelectingPhotosToApply: Bool = false
    @State private var selectedSlotIDsForApply: Set<UUID> = []

    // 手動配對模式下，使用者點選的第一張「待配對正面」Slot ID
    @State private var selectedFirstSlotID: UUID? = nil

    // 工作台內追加選取照片（不設張數上限 maxSelectionCount: nil）
    @State private var additionalPickerItems: [PhotosPickerItem] = []

    // 預設成員（供新匯入相片預設帶入）與相紙規格設定
    @State private var defaultFallbackMember: IdolMember? = nil
    @State private var selectedFilmFormat: FilmFormat = .auto
    @State private var showingQuickCreateMemberSheet: Bool = false
    /// 點選照片格右上角的「相紙規格 / 判斷日期」時彈出的單張規格與日期修改面板目標 Slot ID
    @State private var editingSlotForFormatAndDateID: UUID? = nil

    enum PreviewPhotoSide {
        case front
        case back
    }

    /// 點選拍立得本體時彈出的模糊背景放大預覽目標 Slot ID 與正反面
    @State private var previewingSlotID: UUID? = nil
    @State private var previewingSide: PreviewPhotoSide = .front
    @State private var previewZoomScale: CGFloat = 1.0
    @State private var previewPinchScale: CGFloat = 1.0
    @State private var previewDragOffset: CGFloat = 0

    /// 在放大預覽中點選「手動調整」開啟四頂點手動邊界裁切編輯器的目標 Photo ID
    @State private var manualCropEditingPhotoID: UUID? = nil

    // 載入與處理狀態
    @State private var isLoadingPhotos: Bool = false
    @State private var isAnalyzingSides: Bool = false
    @State private var isProcessingBatch: Bool = false
    @State private var processedCount: Int = 0
    @State private var totalToProcess: Int = 0
    @State private var hasInitialized: Bool = false

    init(
        initialPickerItems: [PhotosPickerItem] = [],
        initialSessionPhotos: [CameraSessionPhoto] = [],
        defaultMember: IdolMember? = nil,
        initialPreloadedSlots: [ChekiPairingSlot] = [],
        initialPairingMode: BatchPairingMode? = nil,
        stagingHeaderTitle: String? = nil,
        stagingGroupTitle: String? = nil,
        onCompleteStagingEdit: (([ChekiPairingSlot]) -> Void)? = nil
    ) {
        self.initialPickerItems = initialPickerItems
        self.initialSessionPhotos = initialSessionPhotos
        self.defaultMember = defaultMember
        self.initialPreloadedSlots = initialPreloadedSlots
        self.stagingHeaderTitle = stagingHeaderTitle
        self.stagingGroupTitle = stagingGroupTitle
        self.onCompleteStagingEdit = onCompleteStagingEdit

        let members = defaultMember.map { [$0] } ?? []
        _defaultFallbackMember = State(initialValue: defaultMember)
        _selectedTargetMembers = State(initialValue: members)

        if !initialPreloadedSlots.isEmpty || onCompleteStagingEdit != nil {
            _pairingMode = State(initialValue: initialPairingMode ?? .manualPair)
            _slots = State(initialValue: initialPreloadedSlots)
            _allPhotos = State(initialValue: StagingSlotDeckReducer.extractOrderedPhotos(from: initialPreloadedSlots))
        } else if !initialSessionPhotos.isEmpty {
            let seeded = Self.sessionPlaceholderPhotos(initialSessionPhotos, members: members)
            _allPhotos = State(initialValue: seeded.photos)
            _photoMemberAssignment = State(initialValue: seeded.assignments)
            _slots = State(initialValue: Self.autoPairedSlots(from: seeded.photos, members: members))
        }
    }

    private var pairedCount: Int {
        slots.filter(\.isPaired).count
    }

    private var singleCount: Int {
        slots.filter { !$0.isPaired }.count
    }

    private var doubleFrontWarningCount: Int {
        slots.filter(\.isDoubleFrontWarning).count
    }

    private var reversedWarningCount: Int {
        slots.filter(\.isReversedOrderWarning).count
    }

    private var totalWarningCount: Int {
        doubleFrontWarningCount + reversedWarningCount
    }

    /// 已在背景完成拍立得邊界偵測與預裁切的照片數量
    private var boundaryDetectedPhotoCount: Int {
        allPhotos.filter(\.hasCompletedBoundaryDetection).count
    }

    /// 是否所有匯入照片皆已在背景完成拍立得邊界偵測與透視預裁切
    private var allBoundariesDetected: Bool {
        !allPhotos.isEmpty && boundaryDetectedPhotoCount == allPhotos.count
    }

    /// 快門 JPEG 都已轉成可顯示的圖。未完成前不能歸檔，避免寫入空白占位圖。
    private var sessionImagesReady: Bool {
        allPhotos.allSatisfy(\.isImageReady)
    }

    private var archiveButtonTitle: String {
        if !sessionImagesReady {
            return L10n.tr("讀取中", "読み込み中")
        }
        if allBoundariesDetected {
            return L10n.tr("歸檔 · \(slots.count) 張", "保存 · \(slots.count) 枚")
        }
        return L10n.tr("偵測中 \(boundaryDetectedPhotoCount)/\(allPhotos.count) · 歸檔", "検出中 \(boundaryDetectedPhotoCount)/\(allPhotos.count) · 保存")
    }

    /// 上方多層多選成員選擇器目前選中的成員摘要字串
    private var selectedTargetMembersDisplayString: String {
        if selectedTargetMembers.isEmpty {
            return L10n.tr("未分類", "未分類")
        } else if selectedTargetMembers.count == 1 {
            return selectedTargetMembers[0].stageName
        } else if selectedTargetMembers.count == 2 {
            return "\(selectedTargetMembers[0].stageName)、\(selectedTargetMembers[1].stageName)"
        } else {
            return L10n.tr(
                "\(selectedTargetMembers[0].stageName)、\(selectedTargetMembers[1].stageName) 等 \(selectedTargetMembers.count) 人",
                "\(selectedTargetMembers[0].stageName)、\(selectedTargetMembers[1].stageName) ほか \(selectedTargetMembers.count) 名"
            )
        }
    }

    /// 目前所有卡片涵蓋的不同成員摘要（例如：「遠藤さくら、河田陽菜 等 3 人」）
    private var assignedMembersSummary: String {
        var uniqueNames: [String] = []
        var hasUncategorized = false
        for slot in slots {
            if slot.assignedMembers.isEmpty {
                hasUncategorized = true
            } else {
                for member in slot.assignedMembers {
                    if !uniqueNames.contains(member.stageName) {
                        uniqueNames.append(member.stageName)
                    }
                }
            }
        }
        if uniqueNames.isEmpty {
            return L10n.tr("未分類", "未分類")
        } else if uniqueNames.count == 1 && !hasUncategorized {
            return uniqueNames[0]
        } else if uniqueNames.count == 1 && hasUncategorized {
            return L10n.tr("\(uniqueNames[0]) ＋ 未分類", "\(uniqueNames[0]) ＋ 未分類")
        } else if uniqueNames.count == 2 && !hasUncategorized {
            return "\(uniqueNames[0])、\(uniqueNames[1])"
        } else {
            return L10n.tr(
                "\(uniqueNames[0])、\(uniqueNames[1]) 等 \(uniqueNames.count) 人",
                "\(uniqueNames[0])、\(uniqueNames[1]) ほか \(uniqueNames.count) 名"
            )
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // 頂部原生 Segmented Control 三段模式切換
                VStack(spacing: 8) {
                    Picker(L10n.tr("配對模式", "ペアリングモード"), selection: $pairingMode) {
                        ForEach(BatchPairingMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color(.systemGroupedBackground))

                if isLoadingPhotos && allPhotos.isEmpty {
                    loadingPlaceholderView
                } else if allPhotos.isEmpty {
                    emptyWorkbenchView
                } else {
                    slotGridWorkbenchView
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(
                (onCompleteStagingEdit != nil && stagingHeaderTitle != nil)
                    ? stagingHeaderTitle!
                    : L10n.tr("批次匯入", "一括取り込み")
            )
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    CloseToolbarButton {
                        dismiss()
                    }
                    .disabled(isProcessingBatch)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 12) {
                        if let onCompleteStagingEdit {
                            ConfirmToolbarButton(accessibilityIdentifier: "chrome.pairing.stagingConfirm") {
                                onCompleteStagingEdit(slots)
                                dismiss()
                            }
                        } else {
                            PhotosPicker(
                                selection: $additionalPickerItems,
                                maxSelectionCount: nil,
                                matching: .images,
                                preferredItemEncoding: .automatic,
                                photoLibrary: .shared()
                            ) {
                                Image(systemName: "plus")
                            }
                            .disabled(isProcessingBatch)
                            .accessibilityLabel(L10n.tr("相簿", "アルバム"))

                            Menu {
                                if totalWarningCount > 0 {
                                    Button {
                                        withAnimation(ChekiMotion.toggle) {
                                            resolveAllWarningsAutomatically()
                                        }
                                    } label: {
                                        Label(L10n.tr("修正全部警示", "すべての警告を修正"), systemImage: "wand.and.stars")
                                    }
                                }

                                if !allPhotos.isEmpty {
                                    Divider()
                                    Button(role: .destructive) {
                                        withAnimation(ChekiMotion.toggle) {
                                            allPhotos.removeAll()
                                            slots.removeAll()
                                            photoMemberAssignment.removeAll()
                                            selectedFirstSlotID = nil
                                            isSelectingPhotosToApply = false
                                            selectedSlotIDsForApply.removeAll()
                                        }
                                    } label: {
                                        Label(L10n.tr("清空", "クリア"), systemImage: "trash")
                                    }
                                }
                            } label: {
                                Image(systemName: "ellipsis.circle")
                            }
                            .disabled(isProcessingBatch || allPhotos.isEmpty)
                        }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if !slots.isEmpty || onCompleteStagingEdit != nil {
                    bottomActionToolbar
                }
            }
            .overlay {
                if isProcessingBatch {
                    batchProgressOverlay
                }
            }
            .sheet(isPresented: $showingQuickCreateMemberSheet) {
                QuickCreateIdolSheet()
            }
            .sheet(
                isPresented: Binding(
                    get: { editingSlotForFormatAndDateID != nil },
                    set: { if !$0 { editingSlotForFormatAndDateID = nil } }
                )
            ) {
                formatAndDateEditorSheetContent
            }
            .onChange(of: idolMembers.count) { oldCount, newCount in
                // 當使用者透過「新增成員」建立新成員後，自動將最新建立的成員選為目標相簿並同步更新卡片歸檔成員
                if newCount > oldCount, let newestMember = idolMembers.last {
                    selectTargetMember(newestMember, replacingAt: nil)
                }
            }
            .task(id: initialSessionPhotos.map(\.id)) {
                if !hasInitialized {
                    hasInitialized = true
                    defaultFallbackMember = defaultMember
                    selectedTargetMembers = defaultMember.map { [$0] } ?? []
                }
                if onCompleteStagingEdit != nil || !initialPreloadedSlots.isEmpty {
                    return
                }
                if !initialSessionPhotos.isEmpty {
                    await appendSessionPhotos(initialSessionPhotos)
                } else if allPhotos.isEmpty, !initialPickerItems.isEmpty {
                    await appendPickerItems(initialPickerItems)
                }
            }
            .onChange(of: additionalPickerItems) { _, newItems in
                guard !newItems.isEmpty else { return }
                let itemsToLoad = newItems
                additionalPickerItems = []
                Task {
                    await appendPickerItems(itemsToLoad)
                }
            }
            .onChange(of: pairingMode) { _, newMode in
                withAnimation(ChekiMotion.toggle) {
                    applyPairingMode(newMode)
                }
            }
            .onChange(of: selectedFilmFormat) { _, newFormat in
                Task {
                    await reapplyFilmFormatInBackground(newFormat)
                }
            }
        }
        .overlay {
            ZStack {
                magnifiedPreviewOverlayContent
                manualCropEditorFullScreenContent
            }
        }
        .interactiveDismissDisabled()
        .applyAppAppearanceAndLocale()
    }

    @ViewBuilder
    private var formatAndDateEditorSheetContent: some View {
        if let targetID = editingSlotForFormatAndDateID,
           let slot = slots.first(where: { $0.id == targetID }) {
            SlotFormatAndDateEditorSheet(
                slotSequenceTitle: slot.sequenceSummaryTitle,
                frontThumbnail: slot.frontPhoto.displayUIImage,
                currentFormat: slot.concreteFilmFormat,
                currentOCRDate: slot.effectiveOCRDate,
                totalSlotCount: slots.count,
                onSelectFormat: { newFormat in
                    Task {
                        await updateSlotFilmFormat(slotID: targetID, format: newFormat)
                    }
                },
                onApplyFormatToAll: { newFormat in
                    Task {
                        await updateAllSlotsFilmFormat(newFormat)
                    }
                },
                onUpdateDate: { newDate in
                    updateSlotOCRDate(slotID: targetID, date: newDate)
                },
                onApplyDateToAll: { newDate in
                    updateAllSlotsOCRDate(newDate)
                }
            )
            .presentationDetents([.height(500), .large])
            .presentationDragIndicator(.visible)
            .applyAppAppearanceAndLocale()
        }
    }

    @ViewBuilder
    private var manualCropEditorFullScreenContent: some View {
        if let targetPhotoID = manualCropEditingPhotoID,
           let photo = findPhoto(by: targetPhotoID) {
            StagingPhotoQuadCropEditorView(
                photo: photo,
                onApplyManualCrop: { croppedData, croppedImage, cornersJSON, ocrDate, resolvedFormat, rotatedOriginalImage, borderInsetPercentage in
                    applyManualCropToStagingPhoto(
                        photoID: targetPhotoID,
                        croppedData: croppedData,
                        croppedImage: croppedImage,
                        cornersJSON: cornersJSON,
                        ocrDate: ocrDate,
                        resolvedFormat: resolvedFormat,
                        rotatedOriginalImage: rotatedOriginalImage,
                        borderInsetPercentage: borderInsetPercentage
                    )
                },
                onClose: {
                    withAnimation(ChekiMotion.toggle) {
                        manualCropEditingPhotoID = nil
                    }
                }
            )
            .id(targetPhotoID)
            .transition(.opacity)
            .zIndex(100)
        }
    }

    // MARK: - 1. 格狀配對工作台主視圖 (Album-Style Grid + Playing-Card Fan)

    private var slotGridWorkbenchView: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            let columnCount = BatchPairingLayout.workbenchColumnCount(
                isRegularWidth: horizontalSizeClass == .regular,
                isLandscape: isLandscape
            )
            let columns = Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: columnCount)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // 1. 多人歸檔成員設定卡（或暫存匯入成員摘要卡）
                    if onCompleteStagingEdit != nil {
                        compactStagingSummaryHeaderCard
                    } else {
                        multiMemberAndFormatHeaderCard
                    }

                    // 2. Vision 防呆警示橫幅（若有雙正面或正反顛倒）
                    if totalWarningCount > 0 {
                        warningBannerCard
                    }

                    // 3. 「選擇套用（多選照片）」、主動配對中、或「首次使用正反配對提示」指引列
                    if isSelectingPhotosToApply {
                        photoMultiSelectApplyBanner
                    } else if selectedFirstSlotID != nil || !hasSeenCoachMark {
                        manualPairingInstructionBanner
                    }

                    // 4. 格狀標題列
                    HStack {
                        Text(L10n.tr("\(allPhotos.count) 張相片 · 輸出 \(slots.count) 張", "\(allPhotos.count) 枚 · 出力 \(slots.count) 枚"))
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)

                        Spacer()

                        if isSelectingPhotosToApply {
                            Text("\(selectedSlotIDsForApply.count) / \(slots.count)")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.blue)
                        } else if isAnalyzingSides || !allBoundariesDetected {
                            HStack(spacing: 4) {
                                ProgressView()
                                    .controlSize(.mini)
                                Text(L10n.tr("偵測邊界 \(boundaryDetectedPhotoCount)/\(allPhotos.count)", "境界検出 \(boundaryDetectedPhotoCount)/\(allPhotos.count)"))
                            }
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                        } else {
                            HStack(spacing: 3) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.green)
                                Text(L10n.tr("已預裁切", "トリミング済"))
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(.horizontal, 4)

                    // 5. 格狀拍立得卡片一覽 (LazyVGrid)
                    LazyVGrid(columns: columns, spacing: 16) {
                        ForEach(slots) { slot in
                            slotGridCell(for: slot)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 28)
            }
        }
    }

    // MARK: - 2. 多層多選歸檔成員設定卡 (Hierarchical Multiple-Select + Apply All / Select to Apply)

    private var compactStagingSummaryHeaderCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "person.crop.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.blue)

                VStack(alignment: .leading, spacing: 2) {
                    Text(stagingHeaderTitle ?? L10n.tr("成員相簿", "メンバーアルバム"))
                        .font(.headline)
                        .foregroundStyle(.primary)

                    if let group = stagingGroupTitle, !group.isEmpty {
                        Text(group)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                // 右側：選取按鈕（點擊進入多選批次排除模式）
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    togglePhotoSelectionApplyMode()
                } label: {
                    Text(isSelectingPhotosToApply ? L10n.tr("完成", "完了") : L10n.tr("多選排除", "複数選択"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isSelectingPhotosToApply ? .white : .blue)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5.5)
                        .background {
                            if isSelectingPhotosToApply {
                                Capsule().fill(Color.blue)
                            }
                        }
                        .modifier(OptionalLiquidGlassCapsuleModifier(isEnabled: !isSelectingPhotosToApply))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("staging.pairing.toggleSelectMode")
            }

            Text(L10n.tr("點擊相片右上角 ✕ 可排除非拍立得，亦可拖曳配對正反面", "写真右上の✕でチェキ以外を除外、ドラッグで表裏ペアリング"))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var multiMemberAndFormatHeaderCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            // 第一列：左側「成員」標題 ＋ 右側「全部套用」&「選擇套用」按鈕
            HStack(spacing: 8) {
                Label(L10n.tr("成員", "メンバー"), systemImage: "person.2.crop.square.stack")
                    .font(.subheadline.weight(.medium))

                Spacer()

                // 1. 全部套用按鈕
                Button {
                    applyTargetMembersToAllSlots()
                } label: {
                    Text(L10n.tr("全部套用", "すべて適用"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5.5)
                        .pairingLiquidGlassCapsule()
                }
                .buttonStyle(.plain)

                // 2. 選擇套用按鈕
                Button {
                    togglePhotoSelectionApplyMode()
                } label: {
                    Text(isSelectingPhotosToApply ? L10n.tr("取消", "キャンセル") : L10n.tr("選擇套用", "選択適用"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isSelectingPhotosToApply ? .white : .blue)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5.5)
                        .background {
                            if isSelectingPhotosToApply {
                                Capsule().fill(Color.blue)
                            }
                        }
                        .modifier(OptionalLiquidGlassCapsuleModifier(isEnabled: !isSelectingPhotosToApply))
                }
                .buttonStyle(.plain)
            }

            // 第二列：成員選擇移至下方
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(selectedTargetMembers.enumerated()), id: \.element.id) { index, member in
                        selectedMemberDropdownCapsule(member: member, index: index)
                    }

                    unselectedMemberDropdownCapsule
                }
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    /// 已選中的成員下拉膠囊框
    private func selectedMemberDropdownCapsule(member: IdolMember, index: Int) -> some View {
        HStack(spacing: 2) {
            Menu {
                memberHierarchyMenuContent(replacingAt: nil)
            } label: {
                HStack(spacing: 5) {
                    Circle()
                        .fill(Self.groupColor(for: member))
                        .frame(width: 8, height: 8)

                    Text(member.stageName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: true, vertical: false)

                    if let groupName = member.group?.name {
                        Text(groupName)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: true, vertical: false)
                    }

                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.leading, 10)
                .padding(.trailing, 4)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .menuActionDismissBehavior(.disabled)
            .buttonStyle(.plain)

            // 右側：保持 X 按鈕取消該成員
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(ChekiMotion.toggle) {
                    selectedTargetMembers.removeAll { $0.id == member.id }
                    defaultFallbackMember = selectedTargetMembers.first
                }
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 2)
                    .padding(.trailing, 8)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.tr("移除\(member.stageName)", "\(member.stageName)を削除"))
        }
        .pairingLiquidGlassCapsule()
    }

    /// 未選擇的成員多層下拉選單膠囊
    private var unselectedMemberDropdownCapsule: some View {
        let isEmpty = selectedTargetMembers.isEmpty
        return Menu {
            memberHierarchyMenuContent(replacingAt: nil)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: isEmpty ? "person.crop.circle" : "plus")
                    .font(isEmpty ? .caption : .system(size: 10, weight: .bold))
                    .foregroundStyle(.secondary)

                Text(isEmpty ? L10n.tr("未分類", "未分類") : L10n.tr("成員", "メンバー"))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(isEmpty ? .primary : .secondary)
                    .fixedSize(horizontal: true, vertical: false)

                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .pairingLiquidGlassCapsule()
        }
        .menuActionDismissBehavior(.disabled)
        .buttonStyle(.plain)
    }

    /// 多層級成員選單內容（共用 MemberHierarchyMenuContent）
    @ViewBuilder
    private func memberHierarchyMenuContent(replacingAt index: Int?) -> some View {
        MemberHierarchyMenuContent(
            selectedMemberIDs: Set(selectedTargetMembers.map(\.id)),
            showsUncategorizedOption: !selectedTargetMembers.isEmpty,
            uncategorizedTitle: L10n.tr("未分類", "未分類"),
            uncategorizedIcon: "tray",
            isUncategorizedDestructive: true,
            onToggleMember: { member in
                selectTargetMember(member, replacingAt: index)
            },
            onClearSelection: {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                selectedTargetMembers.removeAll()
                defaultFallbackMember = nil
            },
            onCreateMember: {
                showingQuickCreateMemberSheet = true
            }
        )
    }

    // MARK: - 3. 格狀卡片單元：撲克牌兩張展開樣式 (Playing-Card Fan) & 單張直立樣式

    @ViewBuilder
    private func slotGridCell(for slot: ChekiPairingSlot) -> some View {
        let isSelectedFirst = (selectedFirstSlotID == slot.id)
        let isSelectedForMemberApply = isSelectingPhotosToApply && selectedSlotIDsForApply.contains(slot.id)
        let hasWarning = slot.isDoubleFrontWarning || slot.isReversedOrderWarning

        let borderColor: Color = {
            if isSelectedForMemberApply || isSelectedFirst {
                return .blue
            } else if hasWarning {
                return .orange.opacity(0.85)
            } else {
                return .primary.opacity(0.06)
            }
        }()
        let borderWidth: CGFloat = (isSelectedForMemberApply || isSelectedFirst || hasWarning) ? 2.2 : 1.0

        VStack(spacing: 8) {
            // 上方視覺舞台：若為正反雙面則呈現「撲克牌兩張扇形展開」，若為單面則呈現單張拍立得
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        isSelectedForMemberApply
                            ? Color.blue.opacity(0.10)
                            : Color(.secondarySystemGroupedBackground)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(borderColor, lineWidth: borderWidth)
                    )

                if slot.isPaired, let backPhoto = slot.backPhoto {
                    playingCardFanView(slot: slot, frontPhoto: slot.frontPhoto, backPhoto: backPhoto)
                } else {
                    singleCardStageView(slot: slot, photo: slot.frontPhoto, isSelectedFirst: isSelectedFirst)
                }

                // 當處於「選擇套用（多選照片）」模式時，在卡片右上角顯示清晰的勾選圓圈角標
                if isSelectingPhotosToApply {
                    VStack {
                        HStack {
                            Spacer()
                            Image(systemName: isSelectedForMemberApply ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 22, weight: .bold))
                                .foregroundStyle(isSelectedForMemberApply ? .blue : .white.opacity(0.85))
                                .background(
                                    Circle()
                                        .fill(isSelectedForMemberApply ? Color.white : Color.black.opacity(0.35))
                                        .padding(2)
                                )
                                .shadow(color: .black.opacity(0.25), radius: 3, x: 0, y: 1)
                        }
                        .padding(8)
                        Spacer()
                    }
                } else {
                    // 非選取模式時，在卡片右上角提供快速排除/移除按鈕
                    VStack {
                        HStack {
                            Spacer()
                            Button {
                                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                withAnimation(ChekiMotion.toggle) {
                                    removeSlot(id: slot.id)
                                }
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 20))
                                    .foregroundStyle(.secondary.opacity(0.85), Color(.secondarySystemGroupedBackground))
                                    .symbolRenderingMode(.palette)
                                    .background(Circle().fill(Color(.systemBackground).opacity(0.85)))
                                    .shadow(color: .black.opacity(0.18), radius: 3, x: 0, y: 1)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("chrome.workbench.slot.remove.\(slot.id.uuidString)")
                            .accessibilityLabel(L10n.tr("排除此相片", "この写真を除外"))
                        }
                        .padding(6)
                        Spacer()
                    }
                }
            }
            .frame(height: 192)
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .onTapGesture {
                handleCellTap(on: slot)
            }
            .contextMenu {
                slotContextMenu(for: slot)
            }

            if onCompleteStagingEdit == nil {
                perSlotMemberSelectorPill(for: slot)
            }
        }
    }

    /// 撲克牌兩張展開樣式 (Playing-Card Fan)：左前為「正面」、右後扇形展開為「背面」
    /// - 點選拍立得本體：開啟模糊背景放大預覽（確認邊界與手寫日期、可手動調整）
    /// - 點選外側白色框區域：進行配對／選取操作
    private func playingCardFanView(
        slot: ChekiPairingSlot,
        frontPhoto: StagingChekiPhoto,
        backPhoto: StagingChekiPhoto
    ) -> some View {
        ZStack {
            // 1. 右後扇形展開：背面卡片 (Back Card — 向右旋轉展開如撲克牌，點選本體放大預覽背面)
            ZStack(alignment: .topTrailing) {
                stagingPhotoContent(backPhoto)
                    .frame(width: 90, height: 136)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(
                                slot.isDoubleFrontWarning ? Color.orange : Color.white.opacity(0.65),
                                lineWidth: slot.isDoubleFrontWarning ? 2.0 : 1.0
                            )
                    )
                    .shadow(color: .black.opacity(0.18), radius: 6, x: 2, y: 3)

                Text(slot.isDoubleFrontWarning ? L10n.tr("正面?", "表面?") : L10n.tr("背面", "裏面"))
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(
                        slot.isDoubleFrontWarning ? Color.orange : Color.black.opacity(0.68),
                        in: Capsule()
                    )
                    .padding(5)
            }
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .onTapGesture {
                if isSelectingPhotosToApply {
                    handleCellTap(on: slot)
                } else {
                    openMagnifiedPreview(slotID: slot.id, side: .back)
                }
            }
            .rotationEffect(.degrees(11), anchor: .bottom)
            .offset(x: 20, y: 2)

            // 2. 左前扇形展開：正面卡片 (Front Card — 向左微傾疊於前側，點選本體放大預覽正面)
            ZStack(alignment: .topLeading) {
                stagingPhotoContent(frontPhoto)
                    .frame(width: 92, height: 138)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.85), lineWidth: 1.2)
                    )
                    .shadow(color: .black.opacity(0.32), radius: 9, x: 4, y: 4)

                HStack(spacing: 3) {
                    Text(L10n.tr("正面", "表面"))
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white)
                    if frontPhoto.isDetectingBoundary || backPhoto.isDetectingBoundary {
                        ProgressView()
                            .controlSize(.mini)
                            .tint(.white)
                            .scaleEffect(0.7)
                    }
                }
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Color.blue.opacity(0.88), in: Capsule())
                .padding(5)
            }
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .onTapGesture {
                if isSelectingPhotosToApply {
                    handleCellTap(on: slot)
                } else {
                    openMagnifiedPreview(slotID: slot.id, side: .front)
                }
            }
            .rotationEffect(.degrees(-8), anchor: .bottom)
            .offset(x: -16, y: 0)

            // 3. 頂部左右控制角標：左側序號 (#1+#2)，右側依序顯示「拆開」、「相紙規格」、「判斷日期（無日期則空白）」
            VStack {
                HStack(alignment: .top) {
                    Text("#\(frontPhoto.sequenceNumber)+#\(backPhoto.sequenceNumber)")
                        .font(.system(size: 10, weight: .bold).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(.ultraThinMaterial, in: Capsule())

                    Spacer()

                    if !isSelectingPhotosToApply {
                        VStack(alignment: .trailing, spacing: 4) {
                            Button {
                                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                withAnimation(ChekiMotion.toggle) {
                                    unpairSlot(id: slot.id)
                                }
                            } label: {
                                HStack(spacing: 2) {
                                    Image(systemName: "rectangle.on.rectangle.slash")
                                        .font(.system(size: 9, weight: .bold))
                                    Text(L10n.tr("拆開", "分割"))
                                        .font(.system(size: 10, weight: .semibold))
                                }
                                .foregroundStyle(slot.isDoubleFrontWarning ? .white : .primary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3.5)
                                .background(
                                    slot.isDoubleFrontWarning
                                        ? AnyShapeStyle(Color.orange)
                                        : AnyShapeStyle(.ultraThinMaterial),
                                    in: Capsule()
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(L10n.tr("解除正反面配對", "表裏ペアを解除"))

                            // 右上角下方：相紙規格 ＋ 判斷日期（無日期則空白），點擊開啟修改面板
                            slotFormatAndDateBadgesButton(for: slot)
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.top, 8)

                Spacer()

                // 4. 底部中央：撲克牌交疊處的「⇄ 對調」或異常提示膠囊
                if !isSelectingPhotosToApply {
                    HStack {
                        if slot.isDoubleFrontWarning {
                            Button {
                                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                withAnimation(ChekiMotion.toggle) {
                                    unpairSlot(id: slot.id)
                                }
                            } label: {
                                Label(L10n.tr("雙正面 · 拆開", "両方表面 · 分割"), systemImage: "exclamationmark.triangle.fill")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.orange, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        } else if slot.isReversedOrderWarning {
                            Button {
                                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                withAnimation(ChekiMotion.toggle) {
                                    swapSlotSides(id: slot.id)
                                }
                            } label: {
                                Label(L10n.tr("順序顛倒 · 對調", "表裏逆 · 入替"), systemImage: "arrow.left.arrow.right")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.orange, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        } else {
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                withAnimation(ChekiMotion.toggle) {
                                    swapSlotSides(id: slot.id)
                                }
                            } label: {
                                HStack(spacing: 3) {
                                    Image(systemName: "arrow.left.arrow.right")
                                        .font(.system(size: 9.5, weight: .bold))
                                    Text(L10n.tr("對調", "入替"))
                                        .font(.system(size: 10, weight: .semibold))
                                }
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(.ultraThinMaterial, in: Capsule())
                                .shadow(color: .black.opacity(0.15), radius: 4, x: 0, y: 2)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(L10n.tr("對調正反面順序", "表裏を入れ替え"))
                        }
                    }
                    .padding(.bottom, 7)
                }
            }
        }
    }

    /// 單張直立拍立得樣式 (Single Card Stage — 優先顯示背景已裁切預覽圖)
    private func singleCardStageView(
        slot: ChekiPairingSlot,
        photo: StagingChekiPhoto,
        isSelectedFirst: Bool
    ) -> some View {
        ZStack {
            stagingPhotoContent(photo)
                .frame(width: 96, height: 144)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(
                            isSelectedFirst ? Color.blue : Color.white.opacity(0.75),
                            lineWidth: isSelectedFirst ? 2.2 : 1.0
                        )
                )
                .shadow(color: .black.opacity(0.22), radius: 7, x: 0, y: 3)
                .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityIdentifier("chrome.workbench.photo")
                .onTapGesture {
                    if isSelectingPhotosToApply {
                        handleCellTap(on: slot)
                    } else {
                        openMagnifiedPreview(slotID: slot.id, side: .front)
                    }
                }

            VStack {
                HStack(alignment: .top) {
                    Text("#\(photo.sequenceNumber)")
                        .font(.system(size: 10, weight: .bold).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(.ultraThinMaterial, in: Capsule())

                    Spacer()

                    if !isSelectingPhotosToApply {
                        VStack(alignment: .trailing, spacing: 4) {
                            if photo.isDetectingBoundary {
                                ProgressView()
                                    .controlSize(.mini)
                                    .tint(.white)
                                    .scaleEffect(0.7)
                                    .padding(6)
                                    .background(Color.black.opacity(0.45), in: Circle())
                            }

                            slotFormatAndDateBadgesButton(for: slot)
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.top, 8)

                Spacer()

                // 正反配對提示僅在「第一次使用 (!hasSeenCoachMark)」或「目前正選中此張作為第一張待配對正面 (isSelectedFirst)」時顯示
                if pairingMode != .singleOnly && !isSelectingPhotosToApply && (isSelectedFirst || !hasSeenCoachMark) {
                    Button {
                        handleManualTap(on: slot)
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: isSelectedFirst ? "checkmark.circle.fill" : "link.badge.plus")
                                .font(.system(size: 10, weight: .bold))
                            Text(isSelectedFirst ? L10n.tr("點另一張外框配對", "別の白枠でペアリング") : L10n.tr("點外框配對", "白枠でペアリング"))
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(isSelectedFirst ? .white : .primary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            isSelectedFirst
                                ? AnyShapeStyle(Color.blue)
                                : AnyShapeStyle(.ultraThinMaterial),
                            in: Capsule()
                        )
                    }
                    .buttonStyle(.plain)
                    .padding(.bottom, 7)
                }
            }
        }
        .draggable(slot.id.uuidString)
        .dropDestination(for: String.self) { items, _ in
            guard let item = items.first, let draggedUUID = UUID(uuidString: item) else {
                return false
            }
            withAnimation(ChekiMotion.toggle) {
                slots = StagingSlotDeckReducer.pairSlots(
                    frontSlotID: slot.id,
                    backSlotID: draggedUUID,
                    in: slots
                )
            }
            return true
        }
    }

    /// 每個相片格右上角（位於「正面」正下方）的「相紙規格」與「判斷日期」垂直疊加膠囊
    private func slotFormatAndDateBadgesButton(for slot: ChekiPairingSlot) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            editingSlotForFormatAndDateID = slot.id
        } label: {
            VStack(alignment: .trailing, spacing: 3.5) {
                // 1. 相紙規格膠囊（顯示於「正面」下方）
                HStack(spacing: 2.5) {
                    Text(slot.shortFormatBadgeText)
                        .font(.system(size: 9.5, weight: .bold))
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 7.5, weight: .bold))
                        .opacity(0.7)
                }
                .foregroundStyle(.primary)
                .padding(.horizontal, 6.5)
                .padding(.vertical, 2.5)
                .background(.ultraThinMaterial, in: Capsule())
                .shadow(color: .black.opacity(0.14), radius: 2, x: 0, y: 1)

                // 2. 判斷的日期膠囊（顯示於「相紙規格」下方；若判斷沒有日期則顯示空白）
                if let dateString = slot.formattedDetectedDateString {
                    Text(dateString)
                        .font(.system(size: 9, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.ultraThinMaterial, in: Capsule())
                        .shadow(color: .black.opacity(0.14), radius: 2, x: 0, y: 1)
                }
            }
            .padding(.leading, 14)
            .padding(.bottom, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.tr("規格與日期", "サイズと日付"))
    }

    /// 每組拍立得卡片正下方的「多層多選成員膠囊」
    private func perSlotMemberSelectorPill(for slot: ChekiPairingSlot) -> some View {
        Menu {
            MemberHierarchyMenuContent(
                selectedMemberIDs: Set(slot.assignedMembers.map(\.id)),
                onToggleMember: { member in
                    toggleMember(member, forSlotID: slot.id)
                },
                onClearSelection: {
                    setMembers([], forSlotID: slot.id)
                },
                onCreateMember: {
                    showingQuickCreateMemberSheet = true
                }
            )
        } label: {
            HStack(spacing: 6) {
                if let primary = slot.assignedMembers.first {
                    Circle()
                        .fill(Self.groupColor(for: primary))
                        .frame(width: 8, height: 8)

                    if slot.assignedMembers.count == 1 {
                        Text(primary.stageName)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)

                        if let groupName = primary.group?.name {
                            Text(groupName)
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    } else {
                        let names = slot.assignedMembers.map(\.stageName).joined(separator: "、")
                        Text(names)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }
                } else {
                    Image(systemName: "tray")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(L10n.tr("未分類", "未分類"))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 2)

                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .menuActionDismissBehavior(.disabled)
        .buttonStyle(.plain)
    }

    private static func groupColor(for member: IdolMember?) -> Color {
        guard let rawHex = member?.group?.colorHex else { return .pink }
        let hex = rawHex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let r, g, b: UInt64
        switch hex.count {
        case 6:
            (r, g, b) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        default:
            return .pink
        }
        return Color(
            .sRGB,
            red: Double(r) / 255.0,
            green: Double(g) / 255.0,
            blue: Double(b) / 255.0,
            opacity: 1.0
        )
    }

    @ViewBuilder
    private func slotContextMenu(for slot: ChekiPairingSlot) -> some View {
        Button {
            openMagnifiedPreview(slotID: slot.id, side: .front)
        } label: {
            Label(L10n.tr("放大預覽", "拡大プレビュー"), systemImage: "plus.magnifyingglass")
        }

        Button {
            manualCropEditingPhotoID = slot.frontPhoto.id
        } label: {
            Label(L10n.tr("正面邊界", "表面の境界"), systemImage: "crop")
        }

        if let backPhoto = slot.backPhoto {
            Button {
                manualCropEditingPhotoID = backPhoto.id
            } label: {
                Label(L10n.tr("背面邊界", "裏面の境界"), systemImage: "crop.rotate")
            }
        }

        Button {
            editingSlotForFormatAndDateID = slot.id
        } label: {
            Label(L10n.tr("規格與日期", "サイズと日付"), systemImage: "calendar.badge.clock")
        }

        Menu {
            MemberHierarchyMenuContent(
                selectedMemberIDs: Set(slot.assignedMembers.map(\.id)),
                onToggleMember: { member in
                    toggleMember(member, forSlotID: slot.id)
                },
                onClearSelection: {
                    setMembers([], forSlotID: slot.id)
                },
                onCreateMember: {
                    showingQuickCreateMemberSheet = true
                }
            )
        } label: {
            Label(L10n.tr("成員", "メンバー"), systemImage: "person.crop.circle")
        }
        .menuActionDismissBehavior(.disabled)

        if slot.isPaired {
            Button {
                withAnimation(ChekiMotion.toggle) {
                    swapSlotSides(id: slot.id)
                }
            } label: {
                Label(L10n.tr("對調正反", "表裏を入替"), systemImage: "arrow.left.arrow.right")
            }

            Button {
                withAnimation(ChekiMotion.toggle) {
                    unpairSlot(id: slot.id)
                }
            } label: {
                Label(L10n.tr("拆開", "分割"), systemImage: "rectangle.on.rectangle.slash")
            }
        } else {
            Button {
                handleManualTap(on: slot)
            } label: {
                Label(
                    selectedFirstSlotID == slot.id ? L10n.tr("取消選取", "選択解除") : L10n.tr("配對正反", "ペアリング"),
                    systemImage: "link.badge.plus"
                )
            }
        }

        if slot.frontPhoto.croppedImageData != nil {
            Button {
                withAnimation(ChekiMotion.toggle) {
                    togglePhotoRevertToOriginal(photoID: slot.frontPhoto.id)
                }
            } label: {
                Label(
                    slot.frontPhoto.isRevertedToOriginal ? L10n.tr("自動裁切", "自動トリミング") : L10n.tr("復原原圖", "元画像に戻す"),
                    systemImage: slot.frontPhoto.isRevertedToOriginal ? "crop" : "arrow.uturn.backward.circle"
                )
            }
        }

        Divider()

        Button(role: .destructive) {
            withAnimation(ChekiMotion.toggle) {
                removeSlot(id: slot.id)
            }
        } label: {
            Label(L10n.tr("移除", "除外"), systemImage: "trash")
        }
    }

    private func togglePhotoRevertToOriginal(photoID: UUID) {
        if let idx = allPhotos.firstIndex(where: { $0.id == photoID }) {
            allPhotos[idx].isRevertedToOriginal.toggle()
        }
        for i in slots.indices {
            if slots[i].frontPhoto.id == photoID {
                slots[i].frontPhoto.isRevertedToOriginal.toggle()
            }
            if slots[i].backPhoto?.id == photoID {
                slots[i].backPhoto?.isRevertedToOriginal.toggle()
            }
        }
    }

    private func setPhotoRevertedToOriginal(photoID: UUID, isReverted: Bool) {
        if let idx = allPhotos.firstIndex(where: { $0.id == photoID }) {
            allPhotos[idx].isRevertedToOriginal = isReverted
        }
        for i in slots.indices {
            if slots[i].frontPhoto.id == photoID {
                slots[i].frontPhoto.isRevertedToOriginal = isReverted
            }
            if slots[i].backPhoto?.id == photoID {
                slots[i].backPhoto?.isRevertedToOriginal = isReverted
            }
        }
    }

    // MARK: - 3.5 點選拍立得本體：模糊背景放大預覽

    private func openMagnifiedPreview(slotID: UUID, side: PreviewPhotoSide) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        previewZoomScale = 1.0
        previewPinchScale = 1.0
        previewDragOffset = 0
        withAnimation(ChekiMotion.small) {
            previewingSide = side
            previewingSlotID = slotID
        }
    }

    private func dismissMagnifiedPreview() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(ChekiMotion.small) {
            previewingSlotID = nil
            previewZoomScale = 1.0
            previewPinchScale = 1.0
            previewDragOffset = 0
        }
    }

    @ViewBuilder
    private var magnifiedPreviewOverlayContent: some View {
        if let slotID = previewingSlotID,
           let slot = slots.first(where: { $0.id == slotID }) {
            let activePhoto: StagingChekiPhoto = {
                if previewingSide == .back, let back = slot.backPhoto {
                    return back
                }
                return slot.frontPhoto
            }()
            let effectiveScale = max(1.0, min(3.8, previewZoomScale * previewPinchScale))
            let dragProgress = min(1.0, max(0.0, previewDragOffset / 220.0))

            ZStack {
                // 1. 模糊背景遮罩
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .overlay(Color.black.opacity(0.38 * (1.0 - dragProgress * 0.5)))
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture {
                        dismissMagnifiedPreview()
                    }

                // 2. 預覽主體內容
                VStack(spacing: 14) {
                    HStack(alignment: .center, spacing: 8) {
                        HStack(spacing: 6) {
                            Text("#\(activePhoto.sequenceNumber)")
                                .font(.subheadline.weight(.bold).monospacedDigit())
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)

                            if slot.isPaired {
                                HStack(spacing: 2) {
                                    Button {
                                        UISelectionFeedbackGenerator().selectionChanged()
                                        withAnimation(ChekiMotion.toggle) {
                                            previewingSide = .front
                                            previewZoomScale = 1.0
                                        }
                                    } label: {
                                        Text(L10n.tr("正面", "表面"))
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(previewingSide == .front ? Color.black : Color.white)
                                            .lineLimit(1)
                                            .fixedSize(horizontal: true, vertical: false)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 4)
                                            .background(
                                                previewingSide == .front ? Color.white : Color.clear,
                                                in: Capsule()
                                            )
                                    }
                                    .buttonStyle(.plain)

                                    Button {
                                        UISelectionFeedbackGenerator().selectionChanged()
                                        withAnimation(ChekiMotion.toggle) {
                                            previewingSide = .back
                                            previewZoomScale = 1.0
                                        }
                                    } label: {
                                        Text(L10n.tr("背面", "裏面"))
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(previewingSide == .back ? Color.black : Color.white)
                                            .lineLimit(1)
                                            .fixedSize(horizontal: true, vertical: false)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 4)
                                            .background(
                                                previewingSide == .back ? Color.white : Color.clear,
                                                in: Capsule()
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(3)
                                .background(Color.white.opacity(0.16), in: Capsule())
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .fixedSize(horizontal: true, vertical: false)
                        .background(Color.black.opacity(0.45), in: Capsule())

                        Spacer(minLength: 8)

                        // 點選可直接修改相紙規格與拍攝日期
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            editingSlotForFormatAndDateID = slot.id
                        } label: {
                            HStack(spacing: 6) {
                                Text(slot.shortFormatBadgeText)
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2.5)
                                    .background(Color.white.opacity(0.22), in: Capsule())

                                if let dateStr = slot.formattedDetectedDateString {
                                    Text(dateStr)
                                        .font(.caption.monospacedDigit().weight(.bold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)
                                } else {
                                    Text(L10n.tr("無日期", "日付なし"))
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.white.opacity(0.65))
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)
                                }

                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.white.opacity(0.75))
                            }
                            .padding(.leading, 6)
                            .padding(.trailing, 10)
                            .padding(.vertical, 6)
                            .fixedSize(horizontal: true, vertical: false)
                            .background(Color.black.opacity(0.50), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .fixedSize(horizontal: true, vertical: false)

                        // 右上角關閉預覽按鈕
                        Button {
                            dismissMagnifiedPreview()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: ChromeMetrics.iconPointSize, weight: .semibold))
                                .foregroundStyle(.white)
                                .liquidGlassCircle(size: ChromeMetrics.circle, ink: .white, fallbackStroke: .white)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(L10n.tr("關閉", "閉じる"))
                        .accessibilityIdentifier("chrome.preview.close")
                    }
                    .padding(.horizontal, ChromeMetrics.edgeHorizontal)
                    .padding(.top, 8)

                    // 中央：放大拍立得本體
                    ZStack {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture {
                                dismissMagnifiedPreview()
                            }

                        magnifiedPhotoContent(activePhoto)
                            .overlay {
                                ChekiWatermarkOverlayView(compact: false)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.45), lineWidth: 1.0)
                            )
                            .shadow(color: .black.opacity(0.45), radius: 22, x: 0, y: 10)
                            .padding(.horizontal, 24)
                            .scaleEffect(effectiveScale * (1.0 - dragProgress * 0.12))
                            .offset(y: previewDragOffset)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                dismissMagnifiedPreview()
                            }
                            .simultaneousGesture(
                                MagnifyGesture()
                                    .onChanged { value in
                                        previewPinchScale = value.magnification
                                    }
                                    .onEnded { value in
                                        let nextScale = max(1.0, min(3.8, previewZoomScale * value.magnification))
                                        previewPinchScale = 1.0
                                        withAnimation(ChekiMotion.small) {
                                            previewZoomScale = nextScale <= 1.05 ? 1.0 : nextScale
                                        }
                                    }
                            )
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    Text(L10n.tr("點選或下拉返回 · 雙指縮放", "タップまたはスワイプで戻る · ピンチで拡大"))
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.white.opacity(0.75))
                        .onTapGesture {
                            dismissMagnifiedPreview()
                        }

                    // 底部操作列：手動調整邊界（僅留 Icon）＋「規格與日期」按鈕
                    HStack(spacing: 12) {
                        Button {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            withAnimation(ChekiMotion.toggle) {
                                manualCropEditingPhotoID = activePhoto.id
                            }
                        } label: {
                            Image(systemName: "crop")
                                .font(.system(size: ChromeMetrics.iconPointSize, weight: .semibold))
                                .foregroundStyle(.white)
                                .liquidGlassCircle(size: ChromeMetrics.circle, ink: .white, fallbackStroke: .white)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(L10n.tr("調整邊界", "境界を調整"))
                        .accessibilityIdentifier("chrome.preview.crop")

                        Button {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            rotateStagingPhotoQuarterTurn(photoID: activePhoto.id)
                        } label: {
                            Image(systemName: "rotate.left")
                                .font(.system(size: ChromeMetrics.iconPointSize, weight: .semibold))
                                .foregroundStyle(.white)
                                .liquidGlassCircle(size: ChromeMetrics.circle, ink: .white, fallbackStroke: .white)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(L10n.tr("旋轉", "回転"))
                        .accessibilityIdentifier("chrome.preview.rotate")

                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            editingSlotForFormatAndDateID = slot.id
                        } label: {
                            Image(systemName: "calendar")
                                .font(.system(size: ChromeMetrics.iconPointSize, weight: .semibold))
                                .foregroundStyle(.white)
                                .liquidGlassCircle(size: ChromeMetrics.circle, ink: .white, fallbackStroke: .white)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(L10n.tr("規格與日期", "サイズと日付"))
                        .accessibilityIdentifier("chrome.preview.date")

                        Button {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            let idToRemove = slot.id
                            dismissMagnifiedPreview()
                            withAnimation(ChekiMotion.toggle) {
                                removeSlot(id: idToRemove)
                            }
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: ChromeMetrics.iconPointSize, weight: .semibold))
                                .foregroundStyle(.red)
                                .liquidGlassCircle(size: ChromeMetrics.circle, ink: .white, fallbackStroke: .white)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(L10n.tr("排除相片", "写真を除外"))
                        .accessibilityIdentifier("chrome.preview.delete")
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 18)
                }
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 14)
                    .onChanged { value in
                        guard effectiveScale <= 1.05 else { return }
                        if value.translation.height > 0 && abs(value.translation.height) > abs(value.translation.width) {
                            previewDragOffset = value.translation.height
                        }
                    }
                    .onEnded { value in
                        guard effectiveScale <= 1.05 else {
                            previewDragOffset = 0
                            return
                        }
                        if value.translation.height > 55 || value.predictedEndTranslation.height > 120 {
                            dismissMagnifiedPreview()
                        } else {
                            withAnimation(ChekiMotion.small) {
                                previewDragOffset = 0
                            }
                        }
                    }
            )
            .transition(.opacity.combined(with: .scale(scale: 0.96)))
            .zIndex(50)
        }
    }

    // MARK: - 4. 警示橫幅與「選擇套用（多選照片）」確認列

    private var warningBannerCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.title3)
                .foregroundStyle(.orange)

            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.tr("\(totalWarningCount) 組配對異常", "\(totalWarningCount) 組のペアリング異常"))
                    .font(.subheadline.weight(.semibold))

                if doubleFrontWarningCount > 0 && reversedWarningCount > 0 {
                    Text(L10n.tr("雙正面 \(doubleFrontWarningCount) · 顛倒 \(reversedWarningCount)", "両方表面 \(doubleFrontWarningCount) · 表裏逆 \(reversedWarningCount)"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if doubleFrontWarningCount > 0 {
                    Text(L10n.tr("\(doubleFrontWarningCount) 組疑似雙正面", "\(doubleFrontWarningCount) 組が両方表面"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text(L10n.tr("\(reversedWarningCount) 組正反顛倒", "\(reversedWarningCount) 組が表裏逆"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            Button(L10n.tr("修正", "修正")) {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                withAnimation(ChekiMotion.toggle) {
                    resolveAllWarningsAutomatically()
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .controlSize(.small)
        }
        .padding(12)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    /// 「選擇套用」或「批次排除」模式橫幅
    private var photoMultiSelectApplyBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: onCompleteStagingEdit != nil ? "trash.circle.fill" : "checkmark.circle.badge.questionmark.fill")
                .font(.subheadline)
                .foregroundStyle(onCompleteStagingEdit != nil ? .red : .blue)

            Text(onCompleteStagingEdit != nil
                 ? L10n.tr("勾選非拍立得相片進行排除", "チェキ以外の写真を選択して除外")
                 : L10n.tr("點選相片套用 \(selectedTargetMembersDisplayString)", "写真を選択して \(selectedTargetMembersDisplayString) を適用"))
                .font(.caption)
                .foregroundStyle(.primary)
                .lineLimit(1)

            Spacer(minLength: 4)

            Button(selectedSlotIDsForApply.count == slots.count ? L10n.tr("取消全選", "全解除") : L10n.tr("全選", "全選択")) {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(ChekiMotion.toggle) {
                    if selectedSlotIDsForApply.count == slots.count {
                        selectedSlotIDsForApply.removeAll()
                    } else {
                        selectedSlotIDsForApply = Set(slots.map(\.id))
                    }
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)

            if onCompleteStagingEdit != nil {
                Button(role: .destructive) {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    withAnimation(ChekiMotion.toggle) {
                        slots.removeAll(where: { selectedSlotIDsForApply.contains($0.id) })
                        selectedSlotIDsForApply.removeAll()
                        isSelectingPhotosToApply = false
                    }
                } label: {
                    Text(L10n.tr("排除 · \(selectedSlotIDsForApply.count)", "除外 · \(selectedSlotIDsForApply.count)"))
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .controlSize(.mini)
                .disabled(selectedSlotIDsForApply.isEmpty)
                .accessibilityIdentifier("staging.pairing.bannerExclude")
            } else {
                Button(L10n.tr("套用 · \(selectedSlotIDsForApply.count)", "適用 · \(selectedSlotIDsForApply.count)")) {
                    confirmApplyTargetMembersToSelectedSlots()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.mini)
                .disabled(selectedSlotIDsForApply.isEmpty)
            }
        }
        .padding(10)
        .background(
            (onCompleteStagingEdit != nil ? Color.red : Color.blue).opacity(0.12),
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
    }

    private var manualPairingInstructionBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: selectedFirstSlotID == nil ? "hand.tap.fill" : "2.circle.fill")
                .font(.subheadline)
                .foregroundStyle(.blue)

            if let firstID = selectedFirstSlotID,
               let firstSlot = slots.first(where: { $0.id == firstID }) {
                Text(L10n.tr("已選 #\(firstSlot.frontPhoto.sequenceNumber)，點選另一張外框配對", "#\(firstSlot.frontPhoto.sequenceNumber) を選択中 · 別の白枠をタップしてペアリング"))
                    .font(.caption)
                Spacer()
                Button(L10n.tr("取消", "キャンセル")) {
                    withAnimation(ChekiMotion.toggle) {
                        selectedFirstSlotID = nil
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            } else {
                Text(L10n.tr("點外框配對正反 · 點相片放大預覽", "白枠でペアリング · 写真タップで拡大"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(ChekiMotion.toggle) {
                        hasSeenCoachMark = true
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.tr("關閉", "閉じる"))
            }
        }
        .padding(10)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // MARK: - 5. 空白與載入狀態視圖

    @ViewBuilder
    private func stagingPhotoContent(_ photo: StagingChekiPhoto) -> some View {
        if photo.hasVisibleImage {
            Image(uiImage: photo.displayUIImage)
                .resizable()
                .scaledToFill()
                .overlay {
                    if !photo.isImageReady {
                        photoPreparingOverlay
                    }
                }
        } else {
            photoLoadingFace
        }
    }

    @ViewBuilder
    private func magnifiedPhotoContent(_ photo: StagingChekiPhoto) -> some View {
        if photo.hasVisibleImage {
            Image(uiImage: photo.displayUIImage)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .overlay {
                    if !photo.isImageReady {
                        photoPreparingOverlay
                    }
                }
        } else {
            photoLoadingFace
                .frame(maxWidth: .infinity)
                .frame(height: 360)
        }
    }

    /// 原圖已可見時蓋上的半透明讀取層。底下的照片保持看得到。
    private var photoPreparingOverlay: some View {
        ZStack {
            Color.black.opacity(0.32)
            VStack(spacing: 6) {
                ProgressView()
                    .tint(.white)
                Text(L10n.tr("讀取中", "読み込み中"))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(4)
        }
        .accessibilityLabel(L10n.tr("讀取中", "読み込み中"))
    }

    private var photoLoadingFace: some View {
        ZStack {
            Color(.secondarySystemFill)
            VStack(spacing: 6) {
                ProgressView()
                Text(L10n.tr("讀取中", "読み込み中"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(4)
        }
        .accessibilityLabel(L10n.tr("讀取中", "読み込み中"))
    }

    private var loadingPlaceholderView: some View {
        VStack(spacing: 14) {
            Spacer()
            ProgressView()
                .controlSize(.large)
            Text(L10n.tr("分析中…", "解析中…"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private var emptyWorkbenchView: some View {
        ContentUnavailableView {
            Label(L10n.tr("尚無照片", "写真なし"), systemImage: "photo.on.rectangle.angled")
        } description: {
            if onCompleteStagingEdit != nil {
                Text(L10n.tr("此成員相簿中的相片已被清空", "このメンバーアルバムの写真はすべて削除されました"))
            }
        } actions: {
            if onCompleteStagingEdit == nil {
                PhotosPicker(
                    selection: $additionalPickerItems,
                    maxSelectionCount: nil,
                    matching: .images,
                    preferredItemEncoding: .automatic,
                    photoLibrary: .shared()
                ) {
                    Label(L10n.tr("相簿", "アルバム"), systemImage: "photo.badge.plus")
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    // MARK: - 6. 底部原生行動列 & 進度遮罩

    private var bottomActionToolbar: some View {
        VStack(spacing: 6) {
            HStack {
                Label(
                    L10n.tr("雙面 \(pairedCount) · 單面 \(singleCount)", "両面 \(pairedCount) · 片面 \(singleCount)"),
                    systemImage: "rectangle.portrait.on.rectangle.portrait"
                )
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)

                Spacer()

                if isSelectingPhotosToApply {
                    Text(selectedTargetMembersDisplayString)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.blue)
                        .lineLimit(1)
                } else if totalWarningCount > 0 {
                    Label(L10n.tr("\(totalWarningCount) 項待確認", "\(totalWarningCount) 件要確認"), systemImage: "exclamationmark.triangle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                } else if let stagingHeaderTitle, onCompleteStagingEdit != nil {
                    Text(stagingHeaderTitle)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    Text(assignedMembersSummary)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            if isSelectingPhotosToApply {
                HStack(spacing: 8) {
                    Button {
                        withAnimation(ChekiMotion.toggle) {
                            isSelectingPhotosToApply = false
                            selectedSlotIDsForApply.removeAll()
                        }
                    } label: {
                        Text(L10n.tr("取消", "キャンセル"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(Color(.tertiarySystemFill), in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(ChekiMotion.toggle) {
                            if selectedSlotIDsForApply.count == slots.count {
                                selectedSlotIDsForApply.removeAll()
                            } else {
                                selectedSlotIDsForApply = Set(slots.map(\.id))
                            }
                        }
                    } label: {
                        Text(selectedSlotIDsForApply.count == slots.count ? L10n.tr("取消全選", "全解除") : L10n.tr("全選", "全選択"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Color(.tertiarySystemFill), in: Capsule())
                    }
                    .buttonStyle(.plain)

                    if onCompleteStagingEdit != nil {
                        Button(role: .destructive) {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            withAnimation(ChekiMotion.toggle) {
                                slots.removeAll(where: { selectedSlotIDsForApply.contains($0.id) })
                                selectedSlotIDsForApply.removeAll()
                                isSelectingPhotosToApply = false
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "trash")
                                Text(L10n.tr("排除 · \(selectedSlotIDsForApply.count) 張", "除外 · \(selectedSlotIDsForApply.count) 枚"))
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(
                                selectedSlotIDsForApply.isEmpty ? Color.red.opacity(0.4) : Color.red,
                                in: Capsule()
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(selectedSlotIDsForApply.isEmpty)
                        .accessibilityIdentifier("staging.pairing.batchExclude")
                    } else {
                        Button {
                            confirmApplyTargetMembersToSelectedSlots()
                        } label: {
                            Text(L10n.tr("套用 · \(selectedSlotIDsForApply.count) 張", "適用 · \(selectedSlotIDsForApply.count) 枚"))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(
                                    selectedSlotIDsForApply.isEmpty ? Color.blue.opacity(0.4) : Color.blue,
                                    in: Capsule()
                                )
                        }
                        .buttonStyle(.plain)
                        .disabled(selectedSlotIDsForApply.isEmpty)
                    }
                }
            } else if let onCompleteStagingEdit {
                Button {
                    onCompleteStagingEdit(slots)
                    dismiss()
                } label: {
                    Text(L10n.tr("完成編輯 · \(slots.count) 張", "編集完了 · \(slots.count) 枚"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8.5)
                        .background(Color.blue, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("chrome.pairing.stagingBottomConfirm")
            } else {
                Button {
                    Task { await executeBatchProcessing() }
                } label: {
                    HStack(spacing: 6) {
                        if !sessionImagesReady || !allBoundariesDetected {
                            ProgressView()
                                .controlSize(.mini)
                                .tint(.white)
                        }
                        Text(archiveButtonTitle)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8.5)
                    .background(
                        (slots.isEmpty || isProcessingBatch || !sessionImagesReady) ? Color.blue.opacity(0.4) : Color.blue,
                        in: Capsule()
                    )
                }
                .buttonStyle(.plain)
                .disabled(slots.isEmpty || isProcessingBatch || !sessionImagesReady)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 6)
        .background(.bar)
    }

    private var batchProgressOverlay: some View {
        ZStack {
            Color.black.opacity(0.35)
                .ignoresSafeArea()

            VStack(spacing: 14) {
                ProgressView(
                    value: Double(processedCount),
                    total: Double(max(1, totalToProcess))
                )
                .progressViewStyle(.linear)
                .frame(width: 210)

                Text(L10n.tr("歸檔中…", "保存中…"))
                    .font(.subheadline.weight(.semibold))

                Text("\(processedCount) / \(totalToProcess)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(24)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }

    // MARK: - 7. 多層多選成員指派與配對邏輯 (Hierarchical Multi-Select & Photo Batch Apply)

    private func selectTargetMember(_ member: IdolMember, replacingAt index: Int?) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        let previousTargetIDs = Set(selectedTargetMembers.map(\.id))
        if let idx = index, selectedTargetMembers.indices.contains(idx) {
            selectedTargetMembers[idx] = member
            for i in selectedTargetMembers.indices.reversed() where i != idx && selectedTargetMembers[i].id == member.id {
                selectedTargetMembers.remove(at: i)
            }
        } else {
            // 多選切換：已存在則移除，尚未選擇則追加（選單不自動關閉）
            if let existingIdx = selectedTargetMembers.firstIndex(where: { $0.id == member.id }) {
                selectedTargetMembers.remove(at: existingIdx)
            } else {
                selectedTargetMembers.append(member)
            }
        }
        defaultFallbackMember = selectedTargetMembers.first
        // 若未處於「選擇套用」模式，上方選擇歸檔成員時預設同步更新目前尚未單獨指定成員、或原本跟隨上方預設成員的卡片
        if !isSelectingPhotosToApply {
            for idx in slots.indices {
                let currentSlotIDs = Set(slots[idx].assignedMembers.map(\.id))
                if slots[idx].assignedMembers.isEmpty || currentSlotIDs == previousTargetIDs {
                    slots[idx].assignedMembers = selectedTargetMembers
                    photoMemberAssignment[slots[idx].frontPhoto.id] = selectedTargetMembers
                    if let backID = slots[idx].backPhoto?.id {
                        photoMemberAssignment[backID] = selectedTargetMembers
                    }
                }
            }
        }
    }

    private func setMembers(_ members: [IdolMember], forSlotID slotID: UUID) {
        guard let idx = slots.firstIndex(where: { $0.id == slotID }) else { return }
        slots[idx].assignedMembers = members
        photoMemberAssignment[slots[idx].frontPhoto.id] = members
        if let backID = slots[idx].backPhoto?.id {
            photoMemberAssignment[backID] = members
        }
    }

    private func toggleMember(_ member: IdolMember, forSlotID slotID: UUID) {
        guard let idx = slots.firstIndex(where: { $0.id == slotID }) else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        var current = slots[idx].assignedMembers
        if let existingIdx = current.firstIndex(where: { $0.id == member.id }) {
            current.remove(at: existingIdx)
        } else {
            current.append(member)
        }
        setMembers(current, forSlotID: slotID)
    }

    /// 點擊「全部套用」：將上方多層選擇器目前選中的成員清單套用至全部拍立得卡片
    private func applyTargetMembersToAllSlots() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        defaultFallbackMember = selectedTargetMembers.first
        withAnimation(ChekiMotion.toggle) {
            for idx in slots.indices {
                slots[idx].assignedMembers = selectedTargetMembers
                photoMemberAssignment[slots[idx].frontPhoto.id] = selectedTargetMembers
                if let backID = slots[idx].backPhoto?.id {
                    photoMemberAssignment[backID] = selectedTargetMembers
                }
            }
            isSelectingPhotosToApply = false
            selectedSlotIDsForApply.removeAll()
        }
    }

    /// 點擊「選擇套用」：切換照片多選模式
    private func togglePhotoSelectionApplyMode() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(ChekiMotion.toggle) {
            isSelectingPhotosToApply.toggle()
            selectedFirstSlotID = nil
            if !isSelectingPhotosToApply {
                selectedSlotIDsForApply.removeAll()
            }
        }
    }

    /// 在「選擇套用」模式下，點選「確認套用」將上方已選成員一次套用至所有勾選的拍立得照片
    private func confirmApplyTargetMembersToSelectedSlots() {
        guard !selectedSlotIDsForApply.isEmpty else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        defaultFallbackMember = selectedTargetMembers.first
        withAnimation(ChekiMotion.toggle) {
            for idx in slots.indices where selectedSlotIDsForApply.contains(slots[idx].id) {
                slots[idx].assignedMembers = selectedTargetMembers
                photoMemberAssignment[slots[idx].frontPhoto.id] = selectedTargetMembers
                if let backID = slots[idx].backPhoto?.id {
                    photoMemberAssignment[backID] = selectedTargetMembers
                }
            }
            selectedSlotIDsForApply.removeAll()
            isSelectingPhotosToApply = false
        }
    }

    private func resolvedMembers(for photo: StagingChekiPhoto, slotIndex: Int) -> [IdolMember] {
        if let existing = photoMemberAssignment[photo.id], !existing.isEmpty {
            return existing
        }
        if !selectedTargetMembers.isEmpty {
            return selectedTargetMembers
        }
        return defaultFallbackMember.map { [$0] } ?? []
    }

    private func handleCellTap(on slot: ChekiPairingSlot) {
        // 1. 若處於「選擇套用（多選照片）」模式，點擊卡片即勾選 / 取消勾選該張拍立得
        if isSelectingPhotosToApply {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(ChekiMotion.toggle) {
                if selectedSlotIDsForApply.contains(slot.id) {
                    selectedSlotIDsForApply.remove(slot.id)
                } else {
                    selectedSlotIDsForApply.insert(slot.id)
                }
            }
            return
        }

        // 2. 若為單面卡片且非「直接執行」模式，點擊可進行手動正反配對
        if !slot.isPaired && pairingMode != .singleOnly {
            handleManualTap(on: slot)
        }
    }

    private func applyPairingMode(_ mode: BatchPairingMode) {
        selectedFirstSlotID = nil
        let orderedPhotos = collectAllPhotosInOrder()
        guard !orderedPhotos.isEmpty else {
            slots = []
            return
        }

        switch mode {
        case .singleOnly:
            slots = orderedPhotos.enumerated().map { (idx, photo) in
                ChekiPairingSlot(
                    id: UUID(),
                    frontPhoto: photo,
                    backPhoto: nil,
                    assignedMembers: resolvedMembers(for: photo, slotIndex: idx)
                )
            }

        case .autoPair:
            var newSlots: [ChekiPairingSlot] = []
            var idx = 0
            var pairIdx = 0
            while idx < orderedPhotos.count {
                let first = orderedPhotos[idx]
                let members = resolvedMembers(for: first, slotIndex: pairIdx)
                if idx + 1 < orderedPhotos.count {
                    let second = orderedPhotos[idx + 1]
                    newSlots.append(
                        ChekiPairingSlot(
                            id: UUID(),
                            frontPhoto: first,
                            backPhoto: second,
                            assignedMembers: members
                        )
                    )
                    idx += 2
                } else {
                    newSlots.append(
                        ChekiPairingSlot(
                            id: UUID(),
                            frontPhoto: first,
                            backPhoto: nil,
                            assignedMembers: members
                        )
                    )
                    idx += 1
                }
                pairIdx += 1
            }
            slots = newSlots

        case .manualPair:
            if slots.isEmpty {
                slots = orderedPhotos.enumerated().map { (idx, photo) in
                    ChekiPairingSlot(
                        id: UUID(),
                        frontPhoto: photo,
                        backPhoto: nil,
                        assignedMembers: resolvedMembers(for: photo, slotIndex: idx)
                    )
                }
            } else {
                var existingPhotoIDs = Set<UUID>()
                for slot in slots {
                    existingPhotoIDs.insert(slot.frontPhoto.id)
                    if let back = slot.backPhoto {
                        existingPhotoIDs.insert(back.id)
                    }
                }
                for (idx, photo) in orderedPhotos.enumerated() where !existingPhotoIDs.contains(photo.id) {
                    slots.append(
                        ChekiPairingSlot(
                            id: UUID(),
                            frontPhoto: photo,
                            backPhoto: nil,
                            assignedMembers: resolvedMembers(for: photo, slotIndex: idx)
                        )
                    )
                }
            }
        }
    }

    /// 一鍵自動處理所有異常：雙正面自動拆為 2 張獨立單面；正反顛倒自動對調
    private func resolveAllWarningsAutomatically() {
        var resolved: [ChekiPairingSlot] = []
        for slot in slots {
            if slot.isDoubleFrontWarning, let backPhoto = slot.backPhoto {
                let secondMembers = photoMemberAssignment[backPhoto.id] ?? slot.assignedMembers
                resolved.append(
                    ChekiPairingSlot(
                        id: UUID(),
                        frontPhoto: slot.frontPhoto,
                        backPhoto: nil,
                        assignedMembers: slot.assignedMembers
                    )
                )
                resolved.append(
                    ChekiPairingSlot(
                        id: UUID(),
                        frontPhoto: backPhoto,
                        backPhoto: nil,
                        assignedMembers: secondMembers
                    )
                )
            } else if slot.isReversedOrderWarning, let backPhoto = slot.backPhoto {
                resolved.append(
                    ChekiPairingSlot(
                        id: slot.id,
                        frontPhoto: backPhoto,
                        backPhoto: slot.frontPhoto,
                        assignedMembers: slot.assignedMembers
                    )
                )
            } else {
                resolved.append(slot)
            }
        }
        slots = resolved
    }

    /// 解除指定 Slot 的正反面綁定，拆回兩張獨立單面拍立得
    private func unpairSlot(id: UUID) {
        hasSeenCoachMark = true
        slots = StagingSlotDeckReducer.unpairSlot(
            slotID: id,
            in: slots,
            photoMemberAssignment: photoMemberAssignment
        )
    }

    /// 對調指定 Slot 的正反面順序
    private func swapSlotSides(id: UUID) {
        hasSeenCoachMark = true
        slots = StagingSlotDeckReducer.swapSlotSides(slotID: id, in: slots)
    }

    /// 移除指定 Slot
    private func removeSlot(id: UUID) {
        if selectedFirstSlotID == id {
            selectedFirstSlotID = nil
        }
        selectedSlotIDsForApply.remove(id)
        slots = StagingSlotDeckReducer.removeSlot(slotID: id, in: slots)
        allPhotos = StagingSlotDeckReducer.extractOrderedPhotos(from: slots)
    }

    /// 手動點擊兩張單面相片的外框白色區域進行配對（第 1 下指定正面，第 2 下指定背面）
    private func handleManualTap(on tappedSlot: ChekiPairingSlot) {
        guard !tappedSlot.isPaired else { return }

        hasSeenCoachMark = true
        if pairingMode != .manualPair {
            pairingMode = .manualPair
        }

        UIImpactFeedbackGenerator(style: .light).impactOccurred()

        if let firstID = selectedFirstSlotID {
            if firstID == tappedSlot.id {
                withAnimation(ChekiMotion.toggle) {
                    selectedFirstSlotID = nil
                }
                return
            }

            withAnimation(ChekiMotion.toggle) {
                slots = StagingSlotDeckReducer.pairSlots(
                    frontSlotID: firstID,
                    backSlotID: tappedSlot.id,
                    in: slots
                )
                selectedFirstSlotID = nil
            }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else {
            withAnimation(ChekiMotion.toggle) {
                selectedFirstSlotID = tappedSlot.id
            }
        }
    }

    /// 把目前這張的原圖與裁切結果一起逆時針轉 90°，直式被存成橫式時可直接轉正。
    private func rotateStagingPhotoQuarterTurn(photoID: UUID) {
        func rotate(_ photo: inout StagingChekiPhoto) {
            let rotatedSource = photo.uiImage.rotatedQuarterTurnCounterClockwise()
            if let data = rotatedSource.jpegData(compressionQuality: 0.92) {
                photo.uiImage = rotatedSource
                photo.imageData = data
            }
            if let cropped = photo.croppedUIImage {
                let rotatedCrop = cropped.rotatedQuarterTurnCounterClockwise()
                photo.croppedUIImage = rotatedCrop
                photo.croppedImageData = rotatedCrop.jpegData(compressionQuality: 0.92)
            }
            if let corners = ChekiItem.decodeNormalizedCorners(from: photo.normalizedCornersJSON),
               corners.count == 4 {
                let rotated = corners.map { CGPoint(x: $0.y, y: 1.0 - $0.x) }
                photo.normalizedCornersJSON = ChekiItem.encodeNormalizedCorners(VisionManager.orderPoints(rotated))
            }
            photo.contentRevision += 1
        }

        if let idx = allPhotos.firstIndex(where: { $0.id == photoID }) {
            rotate(&allPhotos[idx])
        }
        for i in slots.indices {
            if slots[i].frontPhoto.id == photoID {
                rotate(&slots[i].frontPhoto)
            }
            if var back = slots[i].backPhoto, back.id == photoID {
                rotate(&back)
                slots[i].backPhoto = back
            }
        }
    }

    /// 在放大預覽中執行「手動調整邊界」完成後，即時更新 StagingChekiPhoto 的預裁切影像、四頂點座標、相紙規格、微調比例與 OCR 日期
    @MainActor
    private func applyManualCropToStagingPhoto(
        photoID: UUID,
        croppedData: Data,
        croppedImage: UIImage,
        cornersJSON: String,
        ocrDate: Date?,
        resolvedFormat: FilmFormat,
        rotatedOriginalImage: UIImage?,
        borderInsetPercentage: Double?
    ) {
        withAnimation(ChekiMotion.toggle) {
            if let idx = allPhotos.firstIndex(where: { $0.id == photoID }) {
                if let rotatedOrig = rotatedOriginalImage,
                   let rotatedData = rotatedOrig.jpegData(compressionQuality: 0.92) {
                    allPhotos[idx].uiImage = rotatedOrig
                    allPhotos[idx].imageData = rotatedData
                }
                allPhotos[idx].croppedImageData = croppedData
                allPhotos[idx].croppedUIImage = croppedImage
                allPhotos[idx].normalizedCornersJSON = cornersJSON
                allPhotos[idx].resolvedFilmFormat = resolvedFormat.concreteFormat
                allPhotos[idx].hasManuallyModifiedFormat = true
                allPhotos[idx].isRevertedToOriginal = false
                allPhotos[idx].isDetectingBoundary = false
                allPhotos[idx].hasCompletedBoundaryDetection = true
                if let borderInsetPercentage {
                    allPhotos[idx].borderInsetPercentage = borderInsetPercentage
                }
                if !allPhotos[idx].hasManuallyModifiedDate, let ocrDate {
                    allPhotos[idx].detectedOCRDate = ocrDate
                }
            }
            for i in slots.indices {
                if slots[i].frontPhoto.id == photoID {
                    if let rotatedOrig = rotatedOriginalImage,
                       let rotatedData = rotatedOrig.jpegData(compressionQuality: 0.92) {
                        slots[i].frontPhoto.uiImage = rotatedOrig
                        slots[i].frontPhoto.imageData = rotatedData
                    }
                    slots[i].frontPhoto.croppedImageData = croppedData
                    slots[i].frontPhoto.croppedUIImage = croppedImage
                    slots[i].frontPhoto.normalizedCornersJSON = cornersJSON
                    slots[i].frontPhoto.resolvedFilmFormat = resolvedFormat.concreteFormat
                    slots[i].frontPhoto.hasManuallyModifiedFormat = true
                    slots[i].frontPhoto.isRevertedToOriginal = false
                    slots[i].frontPhoto.isDetectingBoundary = false
                    slots[i].frontPhoto.hasCompletedBoundaryDetection = true
                    if let borderInsetPercentage {
                        slots[i].frontPhoto.borderInsetPercentage = borderInsetPercentage
                    }
                    if !slots[i].frontPhoto.hasManuallyModifiedDate, let ocrDate {
                        slots[i].frontPhoto.detectedOCRDate = ocrDate
                    }
                }
                if slots[i].backPhoto?.id == photoID {
                    if let rotatedOrig = rotatedOriginalImage,
                       let rotatedData = rotatedOrig.jpegData(compressionQuality: 0.92) {
                        slots[i].backPhoto?.uiImage = rotatedOrig
                        slots[i].backPhoto?.imageData = rotatedData
                    }
                    slots[i].backPhoto?.croppedImageData = croppedData
                    slots[i].backPhoto?.croppedUIImage = croppedImage
                    slots[i].backPhoto?.normalizedCornersJSON = cornersJSON
                    slots[i].backPhoto?.resolvedFilmFormat = resolvedFormat.concreteFormat
                    slots[i].backPhoto?.hasManuallyModifiedFormat = true
                    slots[i].backPhoto?.isRevertedToOriginal = false
                    slots[i].backPhoto?.isDetectingBoundary = false
                    slots[i].backPhoto?.hasCompletedBoundaryDetection = true
                    if let borderInsetPercentage {
                        slots[i].backPhoto?.borderInsetPercentage = borderInsetPercentage
                    }
                    if !(slots[i].backPhoto?.hasManuallyModifiedDate ?? false), let ocrDate {
                        slots[i].backPhoto?.detectedOCRDate = ocrDate
                    }
                }
            }
        }
    }

    private func collectAllPhotosInOrder() -> [StagingChekiPhoto] {
        var collected: [StagingChekiPhoto] = []
        var seenIDs = Set<UUID>()
        for slot in slots {
            collected.append(slot.frontPhoto)
            seenIDs.insert(slot.frontPhoto.id)
            if let back = slot.backPhoto {
                collected.append(back)
                seenIDs.insert(back.id)
            }
        }
        for photo in allPhotos where !seenIDs.contains(photo.id) {
            collected.append(photo)
            seenIDs.insert(photo.id)
        }
        return collected.sorted { $0.sequenceNumber < $1.sequenceNumber }
    }

    // MARK: - 8. 載入 PhotosPicker 相片與背景預先執行 Vision 正反面分類 + 四頂點邊界偵測 + 透視裁切 + OCR

    @MainActor
    private func appendPickerItems(_ pickerItems: [PhotosPickerItem]) async {
        isLoadingPhotos = true
        defer { isLoadingPhotos = false }

        var newlyLoaded: [StagingChekiPhoto] = []
        var nextSequence = (allPhotos.map(\.sequenceNumber).max() ?? 0) + 1

        for item in pickerItems {
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let rawImage = UIImage(data: data) else { continue }

            let normalized = rawImage.normalizedImage
            let normalizedData = normalized.jpegData(compressionQuality: 0.92) ?? data

            let staging = StagingChekiPhoto(
                id: UUID(),
                sequenceNumber: nextSequence,
                title: L10n.tr("匯入相片 \(nextSequence)", "写真 \(nextSequence)"),
                assetIdentifier: item.itemIdentifier,
                imageData: normalizedData,
                uiImage: normalized,
                detectedSide: .analyzing,
                detectionNote: L10n.tr("Vision 背景偵測邊界中…", "Vision 枠を検出中…"),
                isDetectingBoundary: true,
                hasCompletedBoundaryDetection: false
            )
            let initialAssigned = !selectedTargetMembers.isEmpty
                ? selectedTargetMembers
                : (defaultFallbackMember.map { [$0] } ?? [])
            photoMemberAssignment[staging.id] = initialAssigned
            newlyLoaded.append(staging)
            nextSequence += 1
        }

        guard !newlyLoaded.isEmpty else { return }
        allPhotos.append(contentsOf: newlyLoaded)
        applyPairingMode(pairingMode)

        await analyzePhotoSides(for: newlyLoaded.map(\.id))
    }

    /// 把本次拍攝的快門照片送進與相簿讀入相同的配對工作台（正反面分類、裁切、日期、成員）。
    /// 先顯示原圖並蓋半透明讀取層，完整轉圖完成後再拿掉。
    @MainActor
    private func appendSessionPhotos(_ photos: [CameraSessionPhoto]) async {
        let existingIDs = Set(allPhotos.map(\.id))
        let incoming = photos.filter { !existingIDs.contains($0.id) }

        if !incoming.isEmpty {
            var newlyLoaded: [StagingChekiPhoto] = []
            var nextSequence = (allPhotos.map(\.sequenceNumber).max() ?? 0) + 1
            let seeded = Self.sessionPlaceholderPhotos(incoming, members: [], startingSequence: nextSequence)
            for staging in seeded.photos {
                let initialAssigned = !selectedTargetMembers.isEmpty
                    ? selectedTargetMembers
                    : (defaultFallbackMember.map { [$0] } ?? [])
                if !initialAssigned.isEmpty {
                    photoMemberAssignment[staging.id] = initialAssigned
                }
                newlyLoaded.append(staging)
            }
            allPhotos.append(contentsOf: newlyLoaded)
            applyPairingMode(pairingMode)
        }

        await Task.yield()
        await decodePendingSessionImages(photos)
    }

    private static func sessionPlaceholderPhotos(
        _ photos: [CameraSessionPhoto],
        members: [IdolMember],
        startingSequence: Int = 1
    ) -> (photos: [StagingChekiPhoto], assignments: [UUID: [IdolMember]]) {
        var staged: [StagingChekiPhoto] = []
        var assignments: [UUID: [IdolMember]] = [:]
        for (offset, photo) in photos.enumerated() {
            let sequence = startingSequence + offset
            let staging = StagingChekiPhoto(
                id: photo.id,
                sequenceNumber: sequence,
                title: L10n.tr("拍攝相片 \(sequence)", "撮影写真 \(sequence)"),
                assetIdentifier: nil,
                imageData: photo.imageData,
                uiImage: UIImage(),
                detectedSide: .analyzing,
                detectionNote: L10n.tr("Vision 背景偵測邊界中…", "Vision 枠を検出中…"),
                isDetectingBoundary: false,
                isImageReady: false,
                hasCompletedBoundaryDetection: false,
                shutterDate: photo.shutterDate
            )
            staged.append(staging)
            if !members.isEmpty {
                assignments[staging.id] = members
            }
        }
        return (staged, assignments)
    }

    /// 頁面第一幀就用自動配對排出占位卡片，不必等 `.task`。
    private static func autoPairedSlots(
        from photos: [StagingChekiPhoto],
        members: [IdolMember]
    ) -> [ChekiPairingSlot] {
        var newSlots: [ChekiPairingSlot] = []
        var index = 0
        while index < photos.count {
            let first = photos[index]
            let back = index + 1 < photos.count ? photos[index + 1] : nil
            newSlots.append(
                ChekiPairingSlot(
                    id: UUID(),
                    frontPhoto: first,
                    backPhoto: back,
                    assignedMembers: members
                )
            )
            index += back == nil ? 1 : 2
        }
        return newSlots
    }

    @MainActor
    private func decodePendingSessionImages(_ photos: [CameraSessionPhoto]) async {
        let pending = photos.filter { photo in
            guard let existing = allPhotos.first(where: { $0.id == photo.id }) else { return false }
            return !existing.isImageReady
        }
        guard !pending.isEmpty else { return }

        let payloads = pending.map { (id: $0.id, data: $0.imageData) }
        for payload in payloads {
            let data = payload.data
            let preview = await Task.detached(priority: .userInitiated) {
                Self.previewImage(from: data)
            }.value
            if let preview {
                installPreviewImage(id: payload.id, image: preview)
            }
        }

        var readyIDs: [UUID] = []
        var failedIDs = Set<UUID>()
        for payload in payloads {
            let data = payload.data
            let image = await Task.detached(priority: .userInitiated) {
                UIImage(data: data)?.normalizedImage
            }.value
            if let image {
                installDecodedSessionImage(id: payload.id, image: image)
                readyIDs.append(payload.id)
            } else {
                failedIDs.insert(payload.id)
            }
        }
        if !failedIDs.isEmpty {
            allPhotos.removeAll { failedIDs.contains($0.id) }
            for id in failedIDs {
                photoMemberAssignment[id] = nil
            }
            applyPairingMode(pairingMode)
        }
        guard !readyIDs.isEmpty else { return }
        await analyzePhotoSides(for: readyIDs)
    }

    /// 用 ImageIO 縮圖立刻顯示原圖，不必等整張 12MP JPEG 轉正。
    nonisolated private static func previewImage(from data: Data, maxPixel: Int = 1400) -> UIImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return nil }
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceShouldCacheImmediately: true
        ] as CFDictionary
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    private func installPreviewImage(id: UUID, image: UIImage) {
        if let idx = allPhotos.firstIndex(where: { $0.id == id }), !allPhotos[idx].isImageReady {
            allPhotos[idx].uiImage = image
            allPhotos[idx].contentRevision += 1
        }
        for i in slots.indices {
            if slots[i].frontPhoto.id == id, !slots[i].frontPhoto.isImageReady {
                slots[i].frontPhoto.uiImage = image
                slots[i].frontPhoto.contentRevision += 1
            }
            if var back = slots[i].backPhoto, back.id == id, !back.isImageReady {
                back.uiImage = image
                back.contentRevision += 1
                slots[i].backPhoto = back
            }
        }
    }

    private func installDecodedSessionImage(id: UUID, image: UIImage) {
        if let idx = allPhotos.firstIndex(where: { $0.id == id }), !allPhotos[idx].isImageReady {
            allPhotos[idx].uiImage = image
            allPhotos[idx].isImageReady = true
            allPhotos[idx].contentRevision += 1
        }
        for i in slots.indices {
            if slots[i].frontPhoto.id == id, !slots[i].frontPhoto.isImageReady {
                slots[i].frontPhoto.uiImage = image
                slots[i].frontPhoto.isImageReady = true
                slots[i].frontPhoto.contentRevision += 1
            }
            if var back = slots[i].backPhoto, back.id == id, !back.isImageReady {
                back.uiImage = image
                back.isImageReady = true
                back.contentRevision += 1
                slots[i].backPhoto = back
            }
        }
    }

    /// 在進入工作台頁面時即於背景依序完成：
    /// 1. 正反面特徵分類 (`classifyPhotoSide`)
    /// 2. 拍立得四頂點邊界偵測 (`detectQuad`) 與透視拉直預裁切 (`perspectiveCorrect`)
    /// 3. 手寫日期 OCR (`recognizeDate`)
    /// 完成後即時更新工作台卡片預覽圖，按「確認歸檔」時可直接秒速寫入無須重複等待
    @MainActor
    private func analyzePhotoSides(for targetIDs: [UUID]) async {
        isAnalyzingSides = true
        defer { isAnalyzingSides = false }

        let visionManager = VisionManager()
        let chekiFormat = Self.toChekiFilmFormat(selectedFilmFormat)
        let defaultInsetRatio = defaultBorderInsetPercentage / 100.0

        for photoID in targetIDs {
            guard let photo = findPhoto(by: photoID),
                  photo.isImageReady,
                  let cgImage = photo.uiImage.cgImage,
                  cgImage.width > 1,
                  cgImage.height > 1 else { continue }

            setPhotoDetectingBoundary(id: photoID, isDetecting: true)

            // Step 1: 正反面分類
            let (side, note) = await Self.classifyPhotoSide(cgImage: cgImage)
            updatePhotoSide(id: photoID, side: side, note: note)

            // Step 2: 背景偵測拍立得邊界 + 套用設定邊界微調 + 透視拉直預裁切 + 封面手寫日期 OCR + 規格判定
            let imgSize = CGSize(width: cgImage.width, height: cgImage.height)
            var croppedData: Data? = nil
            var croppedUI: UIImage? = nil
            var cornersJSON: String? = nil
            var ocrDate: Date? = nil
            var resolvedFormat: FilmFormat = selectedFilmFormat.concreteFormat

            if let detection = try? await visionManager.detectQuad(in: cgImage, imageSize: imgSize) {
                let adjustedCorners = await visionManager.applyBorderInset(
                    corners: detection.corners,
                    imageSize: imgSize,
                    ratio: defaultInsetRatio
                )
                if let cropRes = try? await visionManager.perspectiveCorrect(
                    image: cgImage,
                    corners: adjustedCorners,
                    detection: detection,
                    format: chekiFormat
                ) {
                    let uiImg = UIImage(cgImage: cropRes.cgImage)
                    croppedUI = uiImg
                    croppedData = uiImg.jpegData(compressionQuality: 0.92)
                    cornersJSON = ChekiItem.encodeNormalizedCorners(adjustedCorners, imageSize: imgSize)
                    resolvedFormat = FilmFormat.resolvedConcreteFormat(
                        preferred: selectedFilmFormat,
                        specName: cropRes.filmSpecification?.format.rawValue,
                        outputSize: cropRes.outputSize
                    )

                    let shouldRunOCR = UserDefaults.standard.object(forKey: "autoRecognizeOCRDateOnImport") as? Bool ?? true
                    if shouldRunOCR {
                        if let ocrRes = await visionManager.recognizeDate(from: cropRes.cgImage) {
                            ocrDate = ocrRes.date
                        } else if let fallbackOCR = await visionManager.recognizeDate(from: cgImage) {
                            ocrDate = fallbackOCR.date
                        }
                    }
                }
            } else {
                let shouldRunOCR = UserDefaults.standard.object(forKey: "autoRecognizeOCRDateOnImport") as? Bool ?? true
                if shouldRunOCR, let ocrRes = await visionManager.recognizeDate(from: cgImage) {
                    ocrDate = ocrRes.date
                }
            }

            withAnimation(ChekiMotion.toggle) {
                updatePhotoBoundaryResult(
                    id: photoID,
                    croppedData: croppedData,
                    croppedImage: croppedUI,
                    cornersJSON: cornersJSON,
                    ocrDate: ocrDate,
                    resolvedFormat: resolvedFormat
                )
            }
        }
    }

    /// 當使用者在工作台上方切換「相紙規格」時，背景利用已偵測到的四頂點座標快速重新套用比例鎖定
    @MainActor
    private func reapplyFilmFormatInBackground(_ format: FilmFormat) async {
        let visionManager = VisionManager()
        let chekiFormat = Self.toChekiFilmFormat(format)

        for photo in allPhotos {
            guard let cornersJSON = photo.normalizedCornersJSON,
                  let normCorners = ChekiItem.decodeNormalizedCorners(from: cornersJSON),
                  let cgImage = photo.uiImage.cgImage else { continue }

            let imgSize = CGSize(width: cgImage.width, height: cgImage.height)
            let pixelCorners = normCorners.map { pt in
                CGPoint(x: pt.x * imgSize.width, y: pt.y * imgSize.height)
            }
            let detection = DetectionResult(
                corners: pixelCorners,
                method: .visionNative,
                confidence: 1.0,
                imageSize: imgSize
            )
            if let cropRes = try? await visionManager.perspectiveCorrect(
                image: cgImage,
                corners: pixelCorners,
                detection: detection,
                format: chekiFormat
            ) {
                let uiImg = UIImage(cgImage: cropRes.cgImage)
                let jpeg = uiImg.jpegData(compressionQuality: 0.92)
                let resolvedFormat = FilmFormat.resolvedConcreteFormat(
                    preferred: format,
                    specName: cropRes.filmSpecification?.format.rawValue,
                    outputSize: cropRes.outputSize
                )
                withAnimation(ChekiMotion.toggle) {
                    updatePhotoBoundaryResult(
                        id: photo.id,
                        croppedData: jpeg,
                        croppedImage: uiImg,
                        cornersJSON: cornersJSON,
                        ocrDate: photo.detectedOCRDate,
                        resolvedFormat: resolvedFormat
                    )
                }
            }
        }
    }

    @MainActor
    private func updateSlotFilmFormat(slotID: UUID, format: FilmFormat) async {
        let concrete = format.concreteFormat
        guard let slotIdx = slots.firstIndex(where: { $0.id == slotID }) else { return }
        let frontID = slots[slotIdx].frontPhoto.id
        let backID = slots[slotIdx].backPhoto?.id
        let targetIDs = [frontID, backID].compactMap { $0 }

        withAnimation(ChekiMotion.toggle) {
            slots = StagingSlotDeckReducer.updateSlotFormat(slotID: slotID, format: concrete, in: slots)
            for id in targetIDs {
                if let idx = allPhotos.firstIndex(where: { $0.id == id }) {
                    allPhotos[idx].resolvedFilmFormat = concrete
                    allPhotos[idx].hasManuallyModifiedFormat = true
                }
            }
        }

        let visionManager = VisionManager()
        let chekiFormat = Self.toChekiFilmFormat(concrete)

        for photoID in targetIDs {
            guard let photo = findPhoto(by: photoID),
                  let cornersJSON = photo.normalizedCornersJSON,
                  let normCorners = ChekiItem.decodeNormalizedCorners(from: cornersJSON),
                  let cgImage = photo.uiImage.cgImage else { continue }

            let imgSize = CGSize(width: cgImage.width, height: cgImage.height)
            let pixelCorners = normCorners.map { pt in
                CGPoint(x: pt.x * imgSize.width, y: pt.y * imgSize.height)
            }
            let detection = DetectionResult(
                corners: pixelCorners,
                method: .visionNative,
                confidence: 1.0,
                imageSize: imgSize
            )
            if let cropRes = try? await visionManager.perspectiveCorrect(
                image: cgImage,
                corners: pixelCorners,
                detection: detection,
                format: chekiFormat
            ) {
                let uiImg = UIImage(cgImage: cropRes.cgImage)
                let jpeg = uiImg.jpegData(compressionQuality: 0.92)
                withAnimation(ChekiMotion.toggle) {
                    updatePhotoBoundaryResult(
                        id: photoID,
                        croppedData: jpeg,
                        croppedImage: uiImg,
                        cornersJSON: cornersJSON,
                        ocrDate: photo.detectedOCRDate,
                        resolvedFormat: concrete
                    )
                }
            }
        }
    }

    @MainActor
    private func updateAllSlotsFilmFormat(_ format: FilmFormat) async {
        let concrete = format.concreteFormat
        selectedFilmFormat = concrete
        withAnimation(ChekiMotion.toggle) {
            for i in allPhotos.indices {
                allPhotos[i].resolvedFilmFormat = concrete
                allPhotos[i].hasManuallyModifiedFormat = true
            }
            for i in slots.indices {
                slots[i].frontPhoto.resolvedFilmFormat = concrete
                slots[i].frontPhoto.hasManuallyModifiedFormat = true
                if slots[i].backPhoto != nil {
                    slots[i].backPhoto?.resolvedFilmFormat = concrete
                    slots[i].backPhoto?.hasManuallyModifiedFormat = true
                }
            }
        }
        await reapplyFilmFormatInBackground(concrete)
    }

    @MainActor
    private func updateSlotOCRDate(slotID: UUID, date: Date?) {
        guard let slotIdx = slots.firstIndex(where: { $0.id == slotID }) else { return }
        let frontID = slots[slotIdx].frontPhoto.id
        let backID = slots[slotIdx].backPhoto?.id

        withAnimation(ChekiMotion.toggle) {
            slots = StagingSlotDeckReducer.updateSlotDate(slotID: slotID, date: date, in: slots)
            if let fIdx = allPhotos.firstIndex(where: { $0.id == frontID }) {
                allPhotos[fIdx].detectedOCRDate = date
                allPhotos[fIdx].hasManuallyModifiedDate = true
            }
            if let bID = backID, let bIdx = allPhotos.firstIndex(where: { $0.id == bID }) {
                allPhotos[bIdx].detectedOCRDate = date
                allPhotos[bIdx].hasManuallyModifiedDate = true
            }
        }
    }

    @MainActor
    private func updateAllSlotsOCRDate(_ date: Date?) {
        withAnimation(ChekiMotion.toggle) {
            for i in allPhotos.indices {
                allPhotos[i].detectedOCRDate = date
                allPhotos[i].hasManuallyModifiedDate = true
            }
            for i in slots.indices {
                slots[i].frontPhoto.detectedOCRDate = date
                slots[i].frontPhoto.hasManuallyModifiedDate = true
                if slots[i].backPhoto != nil {
                    slots[i].backPhoto?.detectedOCRDate = date
                    slots[i].backPhoto?.hasManuallyModifiedDate = true
                }
            }
        }
    }

    private static func toChekiFilmFormat(_ format: FilmFormat) -> ChekiFilmFormat {
        switch format {
        case .mini: return .mini
        case .square: return .square
        case .wide: return .wide
        case .auto: return .auto
        }
    }

    private func findPhoto(by id: UUID) -> StagingChekiPhoto? {
        for slot in slots {
            if slot.frontPhoto.id == id { return slot.frontPhoto }
            if let back = slot.backPhoto, back.id == id { return back }
        }
        return allPhotos.first { $0.id == id }
    }

    private func setPhotoDetectingBoundary(id: UUID, isDetecting: Bool) {
        if let idx = allPhotos.firstIndex(where: { $0.id == id }) {
            allPhotos[idx].isDetectingBoundary = isDetecting
        }
        for i in slots.indices {
            if slots[i].frontPhoto.id == id {
                slots[i].frontPhoto.isDetectingBoundary = isDetecting
            }
            if slots[i].backPhoto?.id == id {
                slots[i].backPhoto?.isDetectingBoundary = isDetecting
            }
        }
    }

    private func updatePhotoSide(id: UUID, side: DetectedPhotoSide, note: String) {
        if let idx = allPhotos.firstIndex(where: { $0.id == id }) {
            allPhotos[idx].detectedSide = side
            allPhotos[idx].detectionNote = note
        }
        for i in slots.indices {
            if slots[i].frontPhoto.id == id {
                slots[i].frontPhoto.detectedSide = side
                slots[i].frontPhoto.detectionNote = note
            }
            if slots[i].backPhoto?.id == id {
                slots[i].backPhoto?.detectedSide = side
                slots[i].backPhoto?.detectionNote = note
            }
        }
    }

    private func updatePhotoBoundaryResult(
        id: UUID,
        croppedData: Data?,
        croppedImage: UIImage?,
        cornersJSON: String?,
        ocrDate: Date?,
        resolvedFormat: FilmFormat = .mini
    ) {
        if let idx = allPhotos.firstIndex(where: { $0.id == id }) {
            allPhotos[idx].croppedImageData = croppedData
            allPhotos[idx].croppedUIImage = croppedImage
            allPhotos[idx].normalizedCornersJSON = cornersJSON
            if !allPhotos[idx].hasManuallyModifiedDate {
                allPhotos[idx].detectedOCRDate = ocrDate
            }
            if !allPhotos[idx].hasManuallyModifiedFormat {
                allPhotos[idx].resolvedFilmFormat = resolvedFormat
            }
            allPhotos[idx].isDetectingBoundary = false
            allPhotos[idx].hasCompletedBoundaryDetection = true
        }
        for i in slots.indices {
            if slots[i].frontPhoto.id == id {
                slots[i].frontPhoto.croppedImageData = croppedData
                slots[i].frontPhoto.croppedUIImage = croppedImage
                slots[i].frontPhoto.normalizedCornersJSON = cornersJSON
                if !slots[i].frontPhoto.hasManuallyModifiedDate {
                    slots[i].frontPhoto.detectedOCRDate = ocrDate
                }
                if !slots[i].frontPhoto.hasManuallyModifiedFormat {
                    slots[i].frontPhoto.resolvedFilmFormat = resolvedFormat
                }
                slots[i].frontPhoto.isDetectingBoundary = false
                slots[i].frontPhoto.hasCompletedBoundaryDetection = true
            }
            if slots[i].backPhoto?.id == id {
                slots[i].backPhoto?.croppedImageData = croppedData
                slots[i].backPhoto?.croppedUIImage = croppedImage
                slots[i].backPhoto?.normalizedCornersJSON = cornersJSON
                if !(slots[i].backPhoto?.hasManuallyModifiedDate ?? false) {
                    slots[i].backPhoto?.detectedOCRDate = ocrDate
                }
                if !(slots[i].backPhoto?.hasManuallyModifiedFormat ?? false) {
                    slots[i].backPhoto?.resolvedFilmFormat = resolvedFormat
                }
                slots[i].backPhoto?.isDetectingBoundary = false
                slots[i].backPhoto?.hasCompletedBoundaryDetection = true
            }
        }
    }

    /// 使用 Apple Vision (`BacksideDetector` + `VNDetectFaceRectanglesRequest`) 判定相片屬於正面或背面
    nonisolated private static func classifyPhotoSide(cgImage: CGImage) async -> (DetectedPhotoSide, String) {
        let size = CGSize(width: cgImage.width, height: cgImage.height)

        if let backRes = try? await BacksideDetector.detect(in: cgImage, imageSize: size),
           backRes.isBackside {
            return (.likelyBack, L10n.tr("Vision 偵測到 instax 背面標記與手寫區", "instax 裏面ロゴ・手書き領域を検出"))
        }

        let faceRequest = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try? handler.perform([faceRequest])
        if let faces = faceRequest.results, !faces.isEmpty {
            return (.likelyFront, L10n.tr("Vision 偵測到正面人物主體", "表面の人物を検出"))
        }

        let centerPt = CGPoint(x: size.width * 0.5, y: size.height * 0.45)
        let centerLum = FrameExtrapolator.sampleLuminance(in: cgImage, at: centerPt)
        if centerLum < 70 {
            return (.likelyBack, L10n.tr("Vision 偵測為深色背面特徵", "裏面の暗色領域を検出"))
        }

        return (.likelyFront, L10n.tr("Vision 偵測為拍立得正面影像窗", "表面のチェキ画像枠を検出"))
    }

    // MARK: - 10. 執行批次歸檔儲存（直接重用背景已完成的邊界預裁切與 OCR 結果，不新增重複照片、直接修改原圖並保留原始圖片可復原）

    @MainActor
    private func executeBatchProcessing() async {
        guard !slots.isEmpty, sessionImagesReady else { return }
        isProcessingBatch = true
        processedCount = 0
        totalToProcess = slots.count
        defer { isProcessingBatch = false }

        let visionManager = VisionManager()
        let defaultInsetRatio = defaultBorderInsetPercentage / 100.0
        let baseTimestamp = Date()

        for (index, slot) in slots.enumerated() {
            // 同一組拍立得的正反面賦予完全相同的秒數 (Task 3.3)
            let itemTimestamp = baseTimestamp.addingTimeInterval(TimeInterval(-index))
            let effectiveMembers: [IdolMember] = {
                if !slot.assignedMembers.isEmpty {
                    return slot.assignedMembers
                }
                if !selectedTargetMembers.isEmpty {
                    return selectedTargetMembers
                }
                return defaultFallbackMember.map { [$0] } ?? []
            }()
            let targetMember = effectiveMembers.first
            var concreteFormat: FilmFormat = slot.concreteFilmFormat
            let chekiFormat = Self.toChekiFilmFormat(concreteFormat)
            let userExplicitlyModifiedDate = slot.frontPhoto.hasManuallyModifiedDate || (slot.backPhoto?.hasManuallyModifiedDate ?? false)

            let initialFrontData = slot.frontPhoto.isRevertedToOriginal
                ? slot.frontPhoto.imageData
                : (slot.frontPhoto.croppedImageData ?? slot.frontPhoto.imageData)
            let initialBackData = slot.backPhoto.map { back in
                back.isRevertedToOriginal ? back.imageData : (back.croppedImageData ?? back.imageData)
            }

            // 若該張照片已存在於典藏庫（依系統相簿 assetIdentifier 或原始圖片比對），直接原地修改該筆紀錄而不新建重複照片
            let targetItem: ChekiItem
            if let existing = existingChekiItems.first(where: { item in
                if let assetId = slot.frontPhoto.assetIdentifier, !assetId.isEmpty, item.frontAssetIdentifier == assetId {
                    return true
                }
                if let origData = item.originalFrontImageData, origData == slot.frontPhoto.imageData {
                    return true
                }
                return false
            }) {
                targetItem = existing
                if targetItem.originalFrontImageData == nil {
                    targetItem.originalFrontImageData = slot.frontPhoto.imageData
                }
                targetItem.frontImageData = initialFrontData
                targetItem.perspectivePointsJSON = slot.frontPhoto.isRevertedToOriginal ? nil : slot.frontPhoto.normalizedCornersJSON
                if let backPhoto = slot.backPhoto {
                    if targetItem.originalBackImageData == nil {
                        targetItem.originalBackImageData = backPhoto.imageData
                    }
                    targetItem.backImageData = initialBackData
                    targetItem.backPerspectivePointsJSON = (backPhoto.isRevertedToOriginal == true) ? nil : backPhoto.normalizedCornersJSON
                    if let backAssetId = backPhoto.assetIdentifier {
                        targetItem.backAssetIdentifier = backAssetId
                    }
                }
                if let frontAssetId = slot.frontPhoto.assetIdentifier {
                    targetItem.frontAssetIdentifier = frontAssetId
                }
                let effectiveInsetRatio = (slot.frontPhoto.borderInsetPercentage ?? defaultBorderInsetPercentage) / 100.0
                targetItem.filmFormat = concreteFormat
                targetItem.detectedAspectRatio = concreteFormat.aspectRatio
                targetItem.borderInsetRatio = effectiveInsetRatio
                targetItem.setAssignedMembers(effectiveMembers)
            } else {
                let effectiveInsetRatio = (slot.frontPhoto.borderInsetPercentage ?? defaultBorderInsetPercentage) / 100.0
                let newItem = ChekiItem(
                    frontImageData: initialFrontData,
                    backImageData: initialBackData,
                    originalFrontImageData: slot.frontPhoto.imageData,
                    originalBackImageData: slot.backPhoto?.imageData,
                    capturedAt: itemTimestamp,
                    originalCapturedAt: slot.frontPhoto.shutterDate,
                    filmFormat: concreteFormat,
                    detectedAspectRatio: concreteFormat.aspectRatio,
                    borderInsetRatio: effectiveInsetRatio,
                    perspectivePointsJSON: slot.frontPhoto.isRevertedToOriginal ? nil : slot.frontPhoto.normalizedCornersJSON,
                    backPerspectivePointsJSON: (slot.backPhoto?.isRevertedToOriginal == true) ? nil : slot.backPhoto?.normalizedCornersJSON,
                    processingState: .completed,
                    frontAssetIdentifier: slot.frontPhoto.assetIdentifier,
                    backAssetIdentifier: slot.backPhoto?.assetIdentifier,
                    idolMember: targetMember,
                    assignedMembers: effectiveMembers
                )
                modelContext.insert(newItem)
                targetItem = newItem
            }

            // 1. 正面：優先直接使用背景已完成的邊界裁切與封面手寫日期 OCR 結果
            var finalFrontUIImage = slot.frontPhoto.displayUIImage
            var recognizedDate: Date? = slot.effectiveOCRDate
            if slot.frontPhoto.isRevertedToOriginal {
                targetItem.frontImageData = slot.frontPhoto.imageData
                targetItem.perspectivePointsJSON = nil
                finalFrontUIImage = slot.frontPhoto.uiImage
                if recognizedDate == nil, !userExplicitlyModifiedDate, let frontCG = slot.frontPhoto.uiImage.cgImage {
                    recognizedDate = await visionManager.recognizeDate(from: frontCG)?.date
                }
            } else if slot.frontPhoto.hasCompletedBoundaryDetection {
                if let preCroppedData = slot.frontPhoto.croppedImageData {
                    targetItem.frontImageData = preCroppedData
                    targetItem.detectionMethod = .visionNative
                }
                targetItem.perspectivePointsJSON = slot.frontPhoto.normalizedCornersJSON
                if recognizedDate == nil, !userExplicitlyModifiedDate, let frontCG = slot.frontPhoto.displayUIImage.cgImage {
                    recognizedDate = await visionManager.recognizeDate(from: frontCG)?.date
                }
            } else if let frontCG = slot.frontPhoto.uiImage.cgImage {
                // 若使用者在背景偵測尚未跑完前就按下歸檔，則即時補跑該張照片（含設定邊界微調與手寫日期 OCR）
                let imgSize = CGSize(width: frontCG.width, height: frontCG.height)
                if let detection = try? await visionManager.detectQuad(in: frontCG, imageSize: imgSize) {
                    let adjustedCorners = await visionManager.applyBorderInset(
                        corners: detection.corners,
                        imageSize: imgSize,
                        ratio: defaultInsetRatio
                    )
                    if let cropRes = try? await visionManager.perspectiveCorrect(
                        image: frontCG,
                        corners: adjustedCorners,
                        detection: detection,
                        format: chekiFormat
                    ) {
                        let croppedUI = UIImage(cgImage: cropRes.cgImage)
                        finalFrontUIImage = croppedUI
                        if let jpeg = croppedUI.jpegData(compressionQuality: 0.92) {
                            targetItem.frontImageData = jpeg
                        }
                        targetItem.perspectivePointsJSON = ChekiItem.encodeNormalizedCorners(adjustedCorners, imageSize: imgSize)
                        targetItem.detectionMethod = .visionNative
                        if !slot.frontPhoto.hasManuallyModifiedFormat {
                            concreteFormat = FilmFormat.resolvedConcreteFormat(
                                preferred: concreteFormat,
                                specName: cropRes.filmSpecification?.format.rawValue,
                                outputSize: cropRes.outputSize
                            )
                        }
                        targetItem.filmFormat = concreteFormat
                        targetItem.detectedAspectRatio = concreteFormat.aspectRatio

                        if !userExplicitlyModifiedDate {
                            if let ocrRes = await visionManager.recognizeDate(from: cropRes.cgImage) {
                                recognizedDate = ocrRes.date
                            } else if let fallbackOCR = await visionManager.recognizeDate(from: frontCG) {
                                recognizedDate = fallbackOCR.date
                            }
                        }
                    }
                } else if !userExplicitlyModifiedDate {
                    if let ocrRes = await visionManager.recognizeDate(from: frontCG) {
                        recognizedDate = ocrRes.date
                    }
                }
            }

            // 2. 背面：優先直接使用背景已完成的邊界裁切結果
            var finalBackUIImage: UIImage? = slot.backPhoto?.displayUIImage
            if let backPhoto = slot.backPhoto {
                if backPhoto.isRevertedToOriginal {
                    targetItem.backImageData = backPhoto.imageData
                    targetItem.backPerspectivePointsJSON = nil
                    finalBackUIImage = backPhoto.uiImage
                } else if backPhoto.hasCompletedBoundaryDetection {
                    if let preCroppedBackData = backPhoto.croppedImageData {
                        targetItem.backImageData = preCroppedBackData
                    }
                    targetItem.backPerspectivePointsJSON = backPhoto.normalizedCornersJSON
                    if recognizedDate == nil, !userExplicitlyModifiedDate {
                        recognizedDate = backPhoto.detectedOCRDate
                    }
                } else if let backCG = backPhoto.uiImage.cgImage {
                    let backSize = CGSize(width: backCG.width, height: backCG.height)
                    if let backDetection = try? await visionManager.detectQuad(in: backCG, imageSize: backSize) {
                        let adjustedBackCorners = await visionManager.applyBorderInset(
                            corners: backDetection.corners,
                            imageSize: backSize,
                            ratio: defaultInsetRatio
                        )
                        if let backCrop = try? await visionManager.perspectiveCorrect(
                            image: backCG,
                            corners: adjustedBackCorners,
                            detection: backDetection,
                            format: chekiFormat
                        ) {
                            let croppedBackUI = UIImage(cgImage: backCrop.cgImage)
                            finalBackUIImage = croppedBackUI
                            if let jpeg = croppedBackUI.jpegData(compressionQuality: 0.92) {
                                targetItem.backImageData = jpeg
                            }
                            targetItem.backPerspectivePointsJSON = ChekiItem.encodeNormalizedCorners(adjustedBackCorners, imageSize: backSize)
                        }
                    }
                }
            }

            // 若辨識出拍立得封面（或背面）手寫日期，自動填入拍攝日期（保留當下時分秒）
            if let recognizedDate {
                if userExplicitlyModifiedDate {
                    let mergedDate = ChekiItem.mergeRecognizedDate(recognizedDate, into: itemTimestamp)
                    targetItem.lockJudgedDate(mergedDate)
                } else {
                    targetItem.applyAutomaticJudgedDate(recognizedDate, preservingTimeFrom: itemTimestamp)
                }
            } else if userExplicitlyModifiedDate {
                targetItem.ocrDate = nil
                targetItem.isJudgedDateManuallySet = true
            }

            // 備忘預設保持空白（不自動塞入系統匯入文字）
            targetItem.processingState = .completed

            // 3. 若開啟系統相簿同步，直接原地修改系統相簿原圖（不新增重複照片，保留原始底圖可復原）
            if autoSyncToPhotos {
                let overwriteExif = UserDefaults.standard.object(forKey: "overwriteExifDateWithOCR") as? Bool ?? true
                let useGroupMemberAlbums = UserDefaults.standard.object(forKey: "createGroupMemberAlbumsInPhotos") as? Bool ?? true
                let timelineStrategy = UserDefaults.standard.string(forKey: "backsideTimelineStrategy") ?? BacksideTimelineStrategy.sameSecond.rawValue

                let frontSyncDate = overwriteExif ? targetItem.displayDate : itemTimestamp
                let backSyncDate = (timelineStrategy == BacksideTimelineStrategy.plusOneSecond.rawValue)
                    ? frontSyncDate.addingTimeInterval(1.0)
                    : frontSyncDate

                let membersToSync = effectiveMembers.isEmpty ? [nil as IdolMember?] : effectiveMembers.map { Optional($0) }
                for (memberIdx, memberOpt) in membersToSync.enumerated() {
                    let albumName = useGroupMemberAlbums ? (memberOpt?.albumTitle ?? "ChekiLens") : "ChekiLens"
                    let folderName = useGroupMemberAlbums ? memberOpt?.group?.name : nil
                    if let album = try? await PhotoLibraryManager.shared.getOrCreateAlbum(
                        albumName: albumName,
                        inFolder: folderName
                    ) {
                        if memberIdx == 0 {
                            if let updatedFrontId = try? await PhotoLibraryManager.shared.updateOrSaveImage(
                                finalFrontUIImage,
                                originalImageData: targetItem.originalFrontImageData,
                                existingAssetIdentifier: targetItem.frontAssetIdentifier,
                                creationDate: frontSyncDate,
                                to: album
                            ) {
                                targetItem.frontAssetIdentifier = updatedFrontId
                            }
                            if let backImg = finalBackUIImage {
                                if let updatedBackId = try? await PhotoLibraryManager.shared.updateOrSaveImage(
                                    backImg,
                                    originalImageData: targetItem.originalBackImageData,
                                    existingAssetIdentifier: targetItem.backAssetIdentifier,
                                    creationDate: backSyncDate,
                                    to: album
                                ) {
                                    targetItem.backAssetIdentifier = updatedBackId
                                }
                            }
                        } else {
                            if let frontId = targetItem.frontAssetIdentifier {
                                try? await PhotoLibraryManager.shared.addExistingAsset(
                                    identifier: frontId,
                                    creationDate: frontSyncDate,
                                    to: album
                                )
                            }
                            if let backId = targetItem.backAssetIdentifier {
                                try? await PhotoLibraryManager.shared.addExistingAsset(
                                    identifier: backId,
                                    creationDate: backSyncDate,
                                    to: album
                                )
                            }
                        }
                        targetItem.isSyncedToPhotoLibrary = true
                        targetItem.isDateWrittenToAlbum = overwriteExif && (targetItem.ocrDate != nil)
                    }
                }
            }

            processedCount = index + 1
        }

        try? modelContext.save()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}

// MARK: - 單張相片格子「相紙規格 & 日期」大觸控區快速編輯面板

private struct SlotFormatAndDateEditorSheet: View {
    let slotSequenceTitle: String
    let frontThumbnail: UIImage
    let currentFormat: FilmFormat
    let currentOCRDate: Date?
    let totalSlotCount: Int
    let onSelectFormat: (FilmFormat) -> Void
    let onApplyFormatToAll: (FilmFormat) -> Void
    let onUpdateDate: (Date?) -> Void
    let onApplyDateToAll: (Date?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selectedFormat: FilmFormat
    @State private var pickerDate: Date
    @State private var hasDate: Bool

    init(
        slotSequenceTitle: String,
        frontThumbnail: UIImage,
        currentFormat: FilmFormat,
        currentOCRDate: Date?,
        totalSlotCount: Int,
        onSelectFormat: @escaping (FilmFormat) -> Void,
        onApplyFormatToAll: @escaping (FilmFormat) -> Void,
        onUpdateDate: @escaping (Date?) -> Void,
        onApplyDateToAll: @escaping (Date?) -> Void
    ) {
        self.slotSequenceTitle = slotSequenceTitle
        self.frontThumbnail = frontThumbnail
        self.currentFormat = currentFormat.concreteFormat
        self.currentOCRDate = currentOCRDate
        self.totalSlotCount = totalSlotCount
        self.onSelectFormat = onSelectFormat
        self.onApplyFormatToAll = onApplyFormatToAll
        self.onUpdateDate = onUpdateDate
        self.onApplyDateToAll = onApplyDateToAll
        _selectedFormat = State(initialValue: currentFormat.concreteFormat)
        _pickerDate = State(initialValue: currentOCRDate ?? Date())
        _hasDate = State(initialValue: currentOCRDate != nil)
    }

    private var formattedDatePreview: String {
        guard hasDate else { return L10n.tr("無日期", "日付なし") }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy.MM.dd"
        return formatter.string(from: pickerDate)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // 頂部照片摘要列
                    HStack(spacing: 12) {
                        Image(uiImage: frontThumbnail)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 44, height: 60)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.8)
                            )

                        VStack(alignment: .leading, spacing: 4) {
                            Text(slotSequenceTitle)
                                .font(.subheadline.weight(.bold))
                            HStack(spacing: 6) {
                                Text(selectedFormat.displayName)
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2.5)
                                    .background(Color.accentColor, in: Capsule())

                                Text(formattedDatePreview)
                                    .font(.caption.monospacedDigit().weight(.semibold))
                                    .foregroundStyle(hasDate ? .primary : .secondary)
                            }
                        }
                        Spacer()
                    }
                    .padding(12)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                    // 區塊 1：相紙規格
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label(L10n.tr("相紙", "用紙"), systemImage: "aspectratio")
                                .font(.subheadline.weight(.bold))
                            Spacer()
                            if totalSlotCount > 1 {
                                Button {
                                    UISelectionFeedbackGenerator().selectionChanged()
                                    onApplyFormatToAll(selectedFormat)
                                } label: {
                                    Text(L10n.tr("全部套用", "すべて適用"))
                                        .font(.caption.weight(.semibold))
                                }
                            }
                        }

                        HStack(spacing: 8) {
                            ForEach(FilmFormat.concreteFormats, id: \.rawValue) { format in
                                formatOptionButton(for: format)
                            }
                        }
                    }

                    // 區塊 2：拍攝日期
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label(L10n.tr("日期", "日付"), systemImage: "calendar")
                                .font(.subheadline.weight(.bold))
                            Spacer()
                            if hasDate {
                                Button(role: .destructive) {
                                    UISelectionFeedbackGenerator().selectionChanged()
                                    hasDate = false
                                    onUpdateDate(nil)
                                } label: {
                                    Label(L10n.tr("清除", "クリア"), systemImage: "xmark.circle.fill")
                                        .font(.caption.weight(.semibold))
                                }
                            } else {
                                Button {
                                    UISelectionFeedbackGenerator().selectionChanged()
                                    hasDate = true
                                    onUpdateDate(pickerDate)
                                } label: {
                                    Label(L10n.tr("今天", "今日"), systemImage: "plus.circle.fill")
                                        .font(.caption.weight(.semibold))
                                }
                            }
                        }

                        VStack(spacing: 10) {
                            DatePicker(
                                L10n.tr("日期", "日付"),
                                selection: Binding(
                                    get: { pickerDate },
                                    set: { newDate in
                                        pickerDate = newDate
                                        hasDate = true
                                        onUpdateDate(newDate)
                                    }
                                ),
                                displayedComponents: [.date]
                            )
                            .datePickerStyle(.graphical)

                            if totalSlotCount > 1 {
                                Divider()
                                Button {
                                    UISelectionFeedbackGenerator().selectionChanged()
                                    onApplyDateToAll(hasDate ? pickerDate : nil)
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: "doc.on.doc")
                                        Text(L10n.tr("套用日期至全部", "日付をすべてに適用"))
                                    }
                                    .font(.caption.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                                }
                            }
                        }
                        .padding(12)
                        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
                .padding(16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(L10n.tr("規格與日期", "サイズと日付"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    ConfirmToolbarButton {
                        dismiss()
                    }
                }
            }
        }
    }

    private func formatOptionButton(for format: FilmFormat) -> some View {
        let isSelected = selectedFormat == format
        return Button {
            UISelectionFeedbackGenerator().selectionChanged()
            selectedFormat = format
            onSelectFormat(format)
        } label: {
            VStack(spacing: 4) {
                Text(Self.shortFormatTitle(for: format))
                    .font(.subheadline.weight(.bold))
                Text(Self.dimensionSubtitle(for: format))
                    .font(.system(size: 10, weight: .medium))
                    .opacity(0.8)
            }
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isSelected ? Color.accentColor : Color(.secondarySystemGroupedBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(isSelected ? Color.accentColor : Color.primary.opacity(0.1), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private static func shortFormatTitle(for format: FilmFormat) -> String {
        switch format {
        case .mini: return "Mini"
        case .square: return "Square"
        case .wide: return "Wide"
        case .auto: return "Mini"
        }
    }

    private static func dimensionSubtitle(for format: FilmFormat) -> String {
        switch format {
        case .mini: return "54 × 86 mm"
        case .square: return "72 × 86 mm"
        case .wide: return "108 × 86 mm"
        case .auto: return "54 × 86 mm"
        }
    }
}

// MARK: - 批次配對工作台專屬「四頂點手動邊界裁切編輯器」(透明灰色切除遮罩 + 放大鏡中心十字準星 + 雙指縮放)

private struct StagingPhotoQuadCropEditorView: View {
    let photo: StagingChekiPhoto
    let onApplyManualCrop: (Data, UIImage, String, Date?, FilmFormat, UIImage?, Double?) -> Void
    let onClose: () -> Void

    @AppStorage("defaultBorderInsetPercentage") private var defaultBorderInsetPercentage: Double = 0.0

    @State private var sourceUIImage: UIImage
    @State private var displayProxyUIImage: UIImage? = nil
    @State private var didRotateSourceImage: Bool = false
    @State private var normalizedCorners: [CGPoint] = Self.defaultQuadCorners
    @State private var initialCornersSnapshot: [CGPoint] = Self.defaultQuadCorners
    @State private var selectedFormat: FilmFormat
    @State private var activeDraggingCornerIndex: Int? = nil

    @State private var zoomScale: CGFloat = 1.0
    @State private var activePinchScale: CGFloat = 1.0
    @State private var panOffset: CGSize = .zero
    @State private var activePanDelta: CGSize = .zero

    // 單張邊界微調狀態
    @State private var borderInsetPercentage: Double
    @State private var isAdjustingBorderInset: Bool = false
    @State private var currentInsetPercentage: Double = 0.0
    @State private var baseCornersForInset: [CGPoint] = []
    @State private var insetPreviewUIImage: UIImage? = nil
    @State private var insetRenderTask: Task<Void, Never>? = nil

    @State private var isProcessingCrop: Bool = false
    @State private var statusBannerText: String? = nil

    private var cornerNames: [String] {
        [
            L10n.tr("左上", "左上"),
            L10n.tr("右上", "右上"),
            L10n.tr("右下", "右下"),
            L10n.tr("左下", "左下")
        ]
    }

    init(
        photo: StagingChekiPhoto,
        onApplyManualCrop: @escaping (Data, UIImage, String, Date?, FilmFormat, UIImage?, Double?) -> Void,
        onClose: @escaping () -> Void
    ) {
        self.photo = photo
        self.onApplyManualCrop = onApplyManualCrop
        self.onClose = onClose
        _sourceUIImage = State(initialValue: photo.uiImage)
        _displayProxyUIImage = State(initialValue: Self.makeDisplayProxy(from: photo.uiImage))
        _selectedFormat = State(initialValue: photo.resolvedFilmFormat.concreteFormat)
        let initialInset = photo.borderInsetPercentage ?? UserDefaults.standard.double(forKey: "defaultBorderInsetPercentage")
        _borderInsetPercentage = State(initialValue: initialInset)
        _currentInsetPercentage = State(initialValue: 0.0)
    }

    private static func makeDisplayProxy(from image: UIImage, maxDimension: CGFloat = 1400) -> UIImage {
        let size = image.size
        guard max(size.width, size.height) > maxDimension, max(size.width, size.height) > 1 else { return image }
        let ratio = maxDimension / max(size.width, size.height)
        let newSize = CGSize(width: max(1, round(size.width * ratio)), height: max(1, round(size.height * ratio)))
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: newSize, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }

    private var effectiveZoom: CGFloat {
        max(1.0, min(4.5, zoomScale * activePinchScale))
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                topNavigationToolbar

                ZStack {
                    if isAdjustingBorderInset {
                        croppedBorderInsetPreviewCanvas
                            .transition(.opacity.combined(with: .scale(scale: 0.98)))
                    } else {
                        cropCanvasArea
                            .transition(.opacity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(.easeInOut(duration: 0.25), value: isAdjustingBorderInset)

                bottomAdjustmentToolbar
            }

            if isProcessingCrop {
                ZStack {
                    Color.black.opacity(0.45).ignoresSafeArea()
                    VStack(spacing: 12) {
                        ProgressView()
                            .controlSize(.large)
                            .tint(.white)
                        Text(L10n.tr("裁切中…", "トリミング中…"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 18)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .transition(.opacity)
            }
        }
        .preferredColorScheme(.dark)
        .statusBarHidden(true)
        .onAppear {
            loadInitialCorners()
        }
    }

    // MARK: - 1. 頂部工具列

    private var topNavigationToolbar: some View {
        HStack(spacing: 10) {
            Button {
                onClose()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: ChromeMetrics.iconPointSize, weight: .semibold))
                    .foregroundStyle(.white)
                    .liquidGlassCircle(size: ChromeMetrics.circle, ink: .white, fallbackStroke: .white)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.tr("取消", "キャンセル"))
            .accessibilityIdentifier("chrome.crop.close")

            Spacer()

            if effectiveZoom > 1.02 && !isAdjustingBorderInset {
                Button {
                    withAnimation(ChekiMotion.small) {
                        resetZoomAndPan()
                    }
                } label: {
                    Text(String(format: "%.1fx", effectiveZoom))
                        .font(.caption.monospacedDigit().weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .pairingLiquidGlassCapsule()
                }
                .buttonStyle(.plain)
            }

            Button {
                Task {
                    await applyManualQuadCrop()
                }
            } label: {
                Image(systemName: "checkmark")
                    .font(.system(size: ChromeMetrics.iconPointSize, weight: .semibold))
                    .foregroundStyle(.white)
                    .liquidGlassCapsule(
                        height: ChromeMetrics.capsuleHeight,
                        horizontalPadding: ChromeMetrics.capsuleHPadding,
                        ink: .white,
                        fallbackStroke: .white
                    )
            }
            .disabled(isProcessingCrop || isAdjustingBorderInset)
            .opacity(isAdjustingBorderInset ? 0 : 1)
            .accessibilityLabel(L10n.tr("完成", "完了"))
            .accessibilityIdentifier("chrome.crop.confirm")
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .environment(\.colorScheme, .dark)
    }

    // MARK: - 2. 中央互動畫布（透明灰色切除遮罩 + 四頂點拖曳 + 雙指縮放 + 放大鏡十字準星）

    private var cropCanvasArea: some View {
        GeometryReader { geo in
            let viewportSize = geo.size
            let baseRect = Self.aspectFitRect(imageSize: sourceUIImage.size, in: viewportSize, padding: 26)
            let transformedRect = Self.transformedImageRect(
                baseRect: baseRect,
                viewportSize: viewportSize,
                scale: effectiveZoom,
                pan: CGSize(
                    width: panOffset.width + activePanDelta.width,
                    height: panOffset.height + activePanDelta.height
                )
            )
            let screenCorners = normalizedCorners.map { pt in
                CGPoint(
                    x: transformedRect.minX + pt.x * transformedRect.width,
                    y: transformedRect.minY + pt.y * transformedRect.height
                )
            }

            ZStack {
                Image(uiImage: displayProxyUIImage ?? sourceUIImage)
                    .resizable()
                    .interpolation(.medium)
                    .frame(width: transformedRect.width, height: transformedRect.height)
                    .position(x: transformedRect.midX, y: transformedRect.midY)

                // 切除的部分用透明灰色 (Even-Odd Fill)
                Path { path in
                    path.addRect(transformedRect)
                    if screenCorners.count == 4 {
                        path.move(to: screenCorners[0])
                        path.addLine(to: screenCorners[1])
                        path.addLine(to: screenCorners[2])
                        path.addLine(to: screenCorners[3])
                        path.closeSubpath()
                    }
                }
                .fill(Color(white: 0.22).opacity(0.66), style: FillStyle(eoFill: true))
                .allowsHitTesting(false)

                Color.clear
                    .contentShape(Rectangle())
                    .gesture(canvasPanAndPinchGesture(baseRect: baseRect, viewportSize: viewportSize))
                    .onTapGesture(count: 2) {
                        withAnimation(ChekiMotion.small) {
                            if effectiveZoom > 1.05 {
                                resetZoomAndPan()
                            } else {
                                zoomScale = 2.2
                            }
                        }
                    }

                if screenCorners.count == 4 {
                    quadGridAndBorderOverlay(screenCorners: screenCorners)
                        .allowsHitTesting(false)
                }

                ForEach(0..<min(4, screenCorners.count), id: \.self) { index in
                    vertexHandle(
                        index: index,
                        screenPoint: screenCorners[index],
                        transformedRect: transformedRect
                    )
                }

                if let activeIdx = activeDraggingCornerIndex,
                   activeIdx < normalizedCorners.count {
                    vertexLoupeView(
                        uiImage: displayProxyUIImage ?? sourceUIImage,
                        normalizedPoint: normalizedCorners[activeIdx],
                        cornerIndex: activeIdx
                    )
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
                }

                VStack {
                    if let banner = statusBannerText {
                        Text(banner)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(.ultraThinMaterial, in: Capsule())
                            .padding(.top, 6)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    } else if activeDraggingCornerIndex == nil {
                        HStack(spacing: 6) {
                            Image(systemName: "hand.point.up.left.and.text")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.white)
                            Text(L10n.tr("拖曳四角微調 · 雙指縮放", "四隅をドラッグ · ピンチで拡大"))
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Color.black.opacity(0.55), in: Capsule())
                        .padding(.top, 6)
                    }
                    Spacer()
                }
                .allowsHitTesting(false)
            }
            .coordinateSpace(name: "StagingQuadCropViewport")
            .clipped()
        }
    }

    private func quadGridAndBorderOverlay(screenCorners: [CGPoint]) -> some View {
        ZStack {
            Path { path in
                let tl = screenCorners[0]
                let tr = screenCorners[1]
                let br = screenCorners[2]
                let bl = screenCorners[3]

                for step in 1...2 {
                    let t = CGFloat(step) / 3.0
                    let topPt = CGPoint(x: tl.x + (tr.x - tl.x) * t, y: tl.y + (tr.y - tl.y) * t)
                    let botPt = CGPoint(x: bl.x + (br.x - bl.x) * t, y: bl.y + (br.y - bl.y) * t)
                    path.move(to: topPt)
                    path.addLine(to: botPt)

                    let leftPt = CGPoint(x: tl.x + (bl.x - tl.x) * t, y: tl.y + (bl.y - tl.y) * t)
                    let rightPt = CGPoint(x: tr.x + (br.x - tr.x) * t, y: tr.y + (br.y - tr.y) * t)
                    path.move(to: leftPt)
                    path.addLine(to: rightPt)
                }
            }
            .stroke(
                Color.white.opacity(activeDraggingCornerIndex != nil ? 0.58 : 0.30),
                style: StrokeStyle(lineWidth: 0.85)
            )

            Path { path in
                path.move(to: screenCorners[0])
                path.addLine(to: screenCorners[1])
                path.addLine(to: screenCorners[2])
                path.addLine(to: screenCorners[3])
                path.closeSubpath()
            }
            .stroke(Color.white, style: StrokeStyle(lineWidth: 1.8, lineJoin: .round))
        }
    }

    private func vertexHandle(
        index: Int,
        screenPoint: CGPoint,
        transformedRect: CGRect
    ) -> some View {
        let isDragging = (activeDraggingCornerIndex == index)

        return ZStack {
            Circle()
                .fill(isDragging ? Color.white.opacity(0.28) : Color.black.opacity(0.28))
                .frame(width: isDragging ? 42 : 30, height: isDragging ? 42 : 30)

            Circle()
                .strokeBorder(Color.white, lineWidth: 3.0)
                .background(Circle().fill(Color.white.opacity(0.18)))
                .frame(width: 22, height: 22)
                .shadow(color: .black.opacity(0.55), radius: 3, y: 1)

            Circle()
                .fill(Color.white)
                .frame(width: 6, height: 6)
        }
        .frame(width: 52, height: 52)
        .contentShape(Circle())
        .position(screenPoint)
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named("StagingQuadCropViewport"))
                .onChanged { value in
                    if activeDraggingCornerIndex != index {
                        activeDraggingCornerIndex = index
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                    guard transformedRect.width > 10, transformedRect.height > 10 else { return }
                    let nx = (value.location.x - transformedRect.minX) / transformedRect.width
                    let ny = (value.location.y - transformedRect.minY) / transformedRect.height
                    let clamped = CGPoint(
                        x: min(max(nx, 0.01), 0.99),
                        y: min(max(ny, 0.01), 0.99)
                    )
                    normalizedCorners[index] = clamped
                }
                .onEnded { _ in
                    activeDraggingCornerIndex = nil
                    UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
                }
        )
        .accessibilityLabel(L10n.tr("移動\(cornerNames[index])頂點", "\(cornerNames[index])の頂点を移動"))
    }

    private func vertexLoupeView(
        uiImage: UIImage,
        normalizedPoint: CGPoint,
        cornerIndex: Int
    ) -> some View {
        let loupeDiameter: CGFloat = 108
        let zoomFactor: CGFloat = 2.8
        let displayedW = loupeDiameter * zoomFactor
        let displayedH = displayedW * (uiImage.size.height / max(1, uiImage.size.width))
        let offsetX = (0.5 - normalizedPoint.x) * displayedW
        let offsetY = (0.5 - normalizedPoint.y) * displayedH
        let center = loupeDiameter / 2.0
        let armLength: CGFloat = 18.0

        return VStack {
            HStack {
                if cornerIndex == 0 || cornerIndex == 3 {
                    Spacer()
                }

                Image(uiImage: uiImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: displayedW, height: displayedH)
                    .offset(x: offsetX, y: offsetY)
                    .frame(width: loupeDiameter, height: loupeDiameter)
                    .background(Color.black)
                    .clipShape(Circle())
                    .overlay {
                        ZStack {
                            Path { path in
                                path.move(to: CGPoint(x: center, y: 0))
                                path.addLine(to: CGPoint(x: center, y: loupeDiameter))
                                path.move(to: CGPoint(x: 0, y: center))
                                path.addLine(to: CGPoint(x: loupeDiameter, y: center))
                            }
                            .stroke(Color.white.opacity(0.32), lineWidth: 0.75)

                            Path { path in
                                path.move(to: CGPoint(x: center - armLength, y: center))
                                path.addLine(to: CGPoint(x: center + armLength, y: center))
                                path.move(to: CGPoint(x: center, y: center - armLength))
                                path.addLine(to: CGPoint(x: center, y: center + armLength))
                            }
                            .stroke(Color.black.opacity(0.78), style: StrokeStyle(lineWidth: 3.4, lineCap: .round))

                            Path { path in
                                path.move(to: CGPoint(x: center - armLength, y: center))
                                path.addLine(to: CGPoint(x: center + armLength, y: center))
                                path.move(to: CGPoint(x: center, y: center - armLength))
                                path.addLine(to: CGPoint(x: center, y: center + armLength))
                            }
                            .stroke(Color.white, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))

                            Circle()
                                .strokeBorder(Color.black.opacity(0.75), lineWidth: 2.2)
                                .frame(width: 7, height: 7)

                            Circle()
                                .strokeBorder(Color.white, lineWidth: 1.2)
                                .frame(width: 7, height: 7)
                        }
                        .frame(width: loupeDiameter, height: loupeDiameter)
                        .clipShape(Circle())
                    }
                    .overlay(
                        Circle()
                            .strokeBorder(Color.white, lineWidth: 2.5)
                    )
                    .overlay(alignment: .bottom) {
                        Text(cornerNames[cornerIndex])
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(.ultraThinMaterial, in: Capsule())
                            .offset(y: 8)
                    }
                    .shadow(color: .black.opacity(0.65), radius: 10, y: 4)
                    .padding(.horizontal, 20)
                    .padding(.top, 12)

                if cornerIndex == 1 || cornerIndex == 2 {
                    Spacer()
                }
            }
            Spacer()
        }
        .allowsHitTesting(false)
    }

    // MARK: - 3. 底部控制面板

    private var bottomAdjustmentToolbar: some View {
        Group {
            if isAdjustingBorderInset {
                borderInsetAdjustmentBottomBar
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                VStack(spacing: 12) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(FilmFormat.concreteFormats, id: \.rawValue) { format in
                                formatPillButton(for: format)
                            }
                        }
                        .padding(.horizontal, 20)
                    }

                    HStack(spacing: ChromeMetrics.groupSpacing) {
                        cropToolCapsule(systemName: "viewfinder.rectangular", title: L10n.tr("自動", "自動"), identifier: "chrome.crop.auto") {
                            Task { await runAutoDetectCorners() }
                        }
                        cropToolCapsule(systemName: "rotate.left", title: L10n.tr("旋轉", "回転"), identifier: "chrome.crop.rotate") {
                            rotateSourceImage90DegreesCounterClockwise()
                        }
                        cropToolCapsule(systemName: "arrow.up.left.and.arrow.down.right", title: L10n.tr("展開", "展開"), identifier: "chrome.crop.expand") {
                            withAnimation(ChekiMotion.toggle) {
                                normalizedCorners = [
                                    CGPoint(x: 0.04, y: 0.04),
                                    CGPoint(x: 0.96, y: 0.04),
                                    CGPoint(x: 0.96, y: 0.96),
                                    CGPoint(x: 0.04, y: 0.96)
                                ]
                            }
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        }
                        cropToolCapsule(
                            systemName: "slider.horizontal.below.square.and.square.filled",
                            title: abs(borderInsetPercentage) > 0.05 ? String(format: "%+.1f%%", borderInsetPercentage) : L10n.tr("邊界", "余白"),
                            identifier: "chrome.crop.inset"
                        ) {
                            startBorderInsetAdjustment()
                        }
                    }
                    .padding(.horizontal, ChromeMetrics.edgeHorizontal)
                    .padding(.bottom, ChromeMetrics.edgeBottom)
                }
                .padding(.top, 10)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.25), value: isAdjustingBorderInset)
    }

    private var borderInsetAdjustmentBottomBar: some View {
        HStack(spacing: 12) {
            Button {
                cancelBorderInsetAdjustment()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: ChromeMetrics.iconPointSize, weight: .semibold))
                    .foregroundStyle(.white)
                    .liquidGlassCircle(size: ChromeMetrics.circle, ink: .white, fallbackStroke: .white)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.tr("取消微調", "キャンセル"))
            .accessibilityIdentifier("chrome.crop.inset.cancel")

            HStack(spacing: 10) {
                Text(abs(currentInsetPercentage) < 0.05 ? "0.0%" : String(format: "%+.1f%%", currentInsetPercentage))
                    .font(.subheadline.monospacedDigit().weight(.bold))
                    .foregroundStyle(.white)
                    .frame(minWidth: 54, alignment: .leading)

                Slider(
                    value: Binding(
                        get: { currentInsetPercentage },
                        set: { newVal in
                            let rounded = (newVal * 10).rounded() / 10
                            if rounded != currentInsetPercentage {
                                currentInsetPercentage = rounded
                                scheduleInsetPreviewUpdate(percentage: rounded)
                            }
                        }
                    ),
                    in: -3.0...3.0,
                    step: 0.1
                )
                .tint(.white)
            }
            .padding(.horizontal, 16)
            .frame(height: ChromeMetrics.capsuleHeight)
            .liquidGlassCapsule(ink: .white, fallbackStroke: .white)

            Button {
                confirmBorderInsetAdjustment()
            } label: {
                Image(systemName: "checkmark")
                    .font(.system(size: ChromeMetrics.iconPointSize, weight: .bold))
                    .foregroundStyle(.white)
                    .liquidGlassCircle(size: ChromeMetrics.circle, ink: .white, fallbackStroke: .white)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.tr("確認微調", "確定"))
            .accessibilityIdentifier("chrome.crop.inset.confirm")
        }
        .padding(.horizontal, ChromeMetrics.edgeHorizontal)
        .padding(.bottom, ChromeMetrics.edgeBottom)
        .padding(.top, 10)
    }

    private var croppedBorderInsetPreviewCanvas: some View {
        GeometryReader { geo in
            ZStack {
                RadialGradient(
                    colors: [Color(white: 0.16), Color.black],
                    center: .center,
                    startRadius: 20,
                    endRadius: max(geo.size.width, geo.size.height) * 0.72
                )
                .ignoresSafeArea()

                if let preview = insetPreviewUIImage {
                    let availW = max(1, geo.size.width - 48)
                    let availH = max(1, geo.size.height - 48)
                    let imgSize = preview.size
                    let scale = min(availW / max(1, imgSize.width), availH / max(1, imgSize.height))
                    let fitW = imgSize.width * scale
                    let fitH = imgSize.height * scale

                    Image(uiImage: preview)
                        .resizable()
                        .interpolation(.medium)
                        .frame(width: fitW, height: fitH)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
                        )
                        .shadow(color: Color.black.opacity(0.65), radius: 18, x: 0, y: 8)
                        .transition(.opacity)
                } else {
                    ProgressView()
                        .controlSize(.large)
                        .tint(.white)
                }

                VStack {
                    HStack(spacing: 6) {
                        Image(systemName: "slider.horizontal.below.square.and.square.filled")
                            .font(.system(size: 11, weight: .semibold))
                        Text(L10n.tr("滑動微調邊界 · 即時預覽", "スライダーで余白を微調整 · リアルタイム"))
                            .font(.caption2.weight(.medium))
                    }
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Color.black.opacity(0.55), in: Capsule())
                    .padding(.top, 6)

                    Spacer()
                }
                .allowsHitTesting(false)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func cropToolCapsule(systemName: String, title: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: systemName)
                    .font(.system(size: 16, weight: .semibold))
                Text(title)
                    .font(.system(size: 10, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: ChromeMetrics.capsuleHeight)
            .liquidGlassCapsule(ink: .white, fallbackStroke: .white)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }

    private func formatPillButton(for format: FilmFormat) -> some View {
        let isSelected = (selectedFormat == format)
        return Button {
            withAnimation(ChekiMotion.toggle) {
                selectedFormat = format
            }
            UISelectionFeedbackGenerator().selectionChanged()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: format == .square ? "square" : (format == .wide ? "rectangle" : "rectangle.portrait"))
                    .font(.system(size: 11, weight: .semibold))
                Text(format.displayName)
                    .font(.caption.weight(.bold))
            }
            .foregroundStyle(isSelected ? Color.black : Color.white)
            .padding(.horizontal, 13)
            .frame(height: ChromeMetrics.capsuleHeight)
            .background {
                if isSelected {
                    Capsule().fill(Color.white)
                }
            }
            .modifier(OptionalLiquidGlassCapsuleModifier(isEnabled: !isSelected))
        }
        .buttonStyle(.plain)
    }

    // MARK: - 4. 手勢與自動偵測／套用裁切邏輯

    private func canvasPanAndPinchGesture(baseRect: CGRect, viewportSize: CGSize) -> some Gesture {
        let magnify = MagnifyGesture()
            .onChanged { value in
                activePinchScale = value.magnification
            }
            .onEnded { value in
                zoomScale = max(1.0, min(4.5, zoomScale * value.magnification))
                activePinchScale = 1.0
                if zoomScale <= 1.02 {
                    withAnimation(ChekiMotion.small) {
                        zoomScale = 1.0
                        panOffset = .zero
                    }
                } else {
                    panOffset = Self.clampedPanOffset(
                        panOffset,
                        baseRect: baseRect,
                        viewportSize: viewportSize,
                        scale: zoomScale
                    )
                }
            }

        let pan = DragGesture(minimumDistance: 8)
            .onChanged { value in
                guard effectiveZoom > 1.01 else { return }
                activePanDelta = value.translation
            }
            .onEnded { value in
                guard effectiveZoom > 1.01 else {
                    activePanDelta = .zero
                    return
                }
                let rawPan = CGSize(
                    width: panOffset.width + value.translation.width,
                    height: panOffset.height + value.translation.height
                )
                panOffset = Self.clampedPanOffset(
                    rawPan,
                    baseRect: baseRect,
                    viewportSize: viewportSize,
                    scale: zoomScale
                )
                activePanDelta = .zero
            }

        return SimultaneousGesture(magnify, pan)
    }

    private func resetZoomAndPan() {
        zoomScale = 1.0
        activePinchScale = 1.0
        panOffset = .zero
        activePanDelta = .zero
    }

    private func loadInitialCorners() {
        if let saved = ChekiItem.decodeNormalizedCorners(from: photo.normalizedCornersJSON),
           saved.count == 4 {
            normalizedCorners = saved
            initialCornersSnapshot = saved
        } else {
            Task {
                await runAutoDetectCorners(silent: true)
                initialCornersSnapshot = normalizedCorners
            }
        }
    }

    // MARK: - 邊界微調滑桿與即時預覽控制

    private func startBorderInsetAdjustment() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        // 標記點（即畫面上目前的四個角點）即為 0.0% 基準點
        baseCornersForInset = normalizedCorners
        currentInsetPercentage = 0.0
        withAnimation(.easeInOut(duration: 0.25)) {
            isAdjustingBorderInset = true
        }
        scheduleInsetPreviewUpdate(percentage: 0.0)
    }

    private func cancelBorderInsetAdjustment() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        insetRenderTask?.cancel()
        currentInsetPercentage = 0.0
        withAnimation(.easeInOut(duration: 0.25)) {
            isAdjustingBorderInset = false
        }
    }

    private func confirmBorderInsetAdjustment() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        insetRenderTask?.cancel()
        borderInsetPercentage = currentInsetPercentage
        normalizedCorners = Self.cornersWithInset(baseCorners: baseCornersForInset, percentage: currentInsetPercentage)
        currentInsetPercentage = 0.0
        withAnimation(.easeInOut(duration: 0.25)) {
            isAdjustingBorderInset = false
        }
    }

    private func scheduleInsetPreviewUpdate(percentage: Double) {
        insetRenderTask?.cancel()
        let img = displayProxyUIImage ?? sourceUIImage
        guard let cgImage = img.cgImage else { return }
        let base = baseCornersForInset
        let format = selectedFormat

        insetRenderTask = Task {
            let adjustedNorm = Self.cornersWithInset(baseCorners: base, percentage: percentage)
            let imgW = CGFloat(cgImage.width)
            let imgH = CGFloat(cgImage.height)
            let pixelCorners = adjustedNorm.map { pt in
                CGPoint(x: pt.x * imgW, y: pt.y * imgH)
            }
            let chekiFormat: ChekiFilmFormat = {
                switch format {
                case .mini: return .mini
                case .square: return .square
                case .wide: return .wide
                case .auto: return .mini
                }
            }()
            let manualDetection = DetectionResult(
                corners: pixelCorners,
                method: .visionNative,
                confidence: 1.0,
                imageSize: CGSize(width: imgW, height: imgH)
            )
            let visionManager = VisionManager()
            if let cropResult = try? await visionManager.perspectiveCorrect(
                image: cgImage,
                corners: pixelCorners,
                detection: manualDetection,
                format: chekiFormat,
                preserveCornerOrder: true
            ) {
                guard !Task.isCancelled else { return }
                let rendered = UIImage(cgImage: cropResult.cgImage)
                await MainActor.run {
                    withAnimation(.linear(duration: 0.08)) {
                        self.insetPreviewUIImage = rendered
                    }
                }
            }
        }
    }

    static func baseCornersFromCurrent(corners: [CGPoint], percentage: Double) -> [CGPoint] {
        let ratio = percentage / 100.0
        guard abs(ratio) > 1e-5 else { return corners }
        let cx = corners.map { $0.x }.reduce(0, +) / CGFloat(corners.count)
        let cy = corners.map { $0.y }.reduce(0, +) / CGFloat(corners.count)
        let invScale = 1.0 / CGFloat(1.0 + ratio)
        return corners.map { pt in
            CGPoint(
                x: cx + (pt.x - cx) * invScale,
                y: cy + (pt.y - cy) * invScale
            )
        }
    }

    static func cornersWithInset(baseCorners: [CGPoint], percentage: Double) -> [CGPoint] {
        let ratio = percentage / 100.0
        guard abs(ratio) > 1e-5 else { return baseCorners }
        let cx = baseCorners.map { $0.x }.reduce(0, +) / CGFloat(baseCorners.count)
        let cy = baseCorners.map { $0.y }.reduce(0, +) / CGFloat(baseCorners.count)
        let scale = CGFloat(1.0 + ratio)
        return baseCorners.map { pt in
            CGPoint(
                x: cx + (pt.x - cx) * scale,
                y: cy + (pt.y - cy) * scale
            )
        }
    }

    @MainActor
    private func runAutoDetectCorners(silent: Bool = false) async {
        guard let cgImage = sourceUIImage.cgImage else { return }
        let imgSize = CGSize(width: cgImage.width, height: cgImage.height)
        let visionManager = VisionManager()
        let activeInsetRatio = borderInsetPercentage / 100.0

        if let detection = try? await visionManager.detectQuad(in: cgImage, imageSize: imgSize),
           detection.corners.count == 4 {
            let ordered = VisionManager.orderPoints(detection.corners)
            let adjusted = await visionManager.applyBorderInset(
                corners: ordered,
                imageSize: imgSize,
                ratio: activeInsetRatio
            )
            withAnimation(ChekiMotion.small) {
                normalizedCorners = adjusted.map { pt in
                    CGPoint(
                        x: min(max(pt.x / max(1, imgSize.width), 0.01), 0.99),
                        y: min(max(pt.y / max(1, imgSize.height), 0.01), 0.99)
                    )
                }
            }
            if !silent {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                showBanner(L10n.tr("已自動吸附", "自動吸着しました"))
            }
        } else if !silent {
            showBanner(L10n.tr("已重設範圍", "範囲をリセットしました"))
        }
    }

    private func rotateSourceImage90DegreesCounterClockwise() {
        let currentImg = sourceUIImage
        let newSize = CGSize(width: currentImg.size.height, height: currentImg.size.width)
        let renderer = UIGraphicsImageRenderer(size: newSize)
        let rotated = renderer.image { ctx in
            ctx.cgContext.translateBy(x: newSize.width / 2, y: newSize.height / 2)
            ctx.cgContext.rotate(by: -.pi / 2)
            currentImg.draw(in: CGRect(
                x: -currentImg.size.width / 2,
                y: -currentImg.size.height / 2,
                width: currentImg.size.width,
                height: currentImg.size.height
            ))
        }
        sourceUIImage = rotated
        displayProxyUIImage = Self.makeDisplayProxy(from: rotated)
        didRotateSourceImage = true
        let rotatedPts = normalizedCorners.map { pt in
            CGPoint(x: pt.y, y: 1.0 - pt.x)
        }
        normalizedCorners = VisionManager.orderPoints(rotatedPts)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    @MainActor
    private func applyManualQuadCrop() async {
        guard let cgImage = sourceUIImage.cgImage else {
            onClose()
            return
        }

        isProcessingCrop = true
        defer { isProcessingCrop = false }

        let imgSize = CGSize(width: cgImage.width, height: cgImage.height)
        let manualNorm = normalizedCorners.count == 4 ? normalizedCorners : Self.defaultQuadCorners
        let pixelCorners = manualNorm.map { pt in
            CGPoint(x: pt.x * imgSize.width, y: pt.y * imgSize.height)
        }

        let visionManager = VisionManager()
        let chekiFormat: ChekiFilmFormat = {
            switch selectedFormat {
            case .mini: return .mini
            case .square: return .square
            case .wide: return .wide
            case .auto: return .mini
            }
        }()

        let manualDetection = DetectionResult(
            corners: pixelCorners,
            method: .visionNative,
            confidence: 1.0,
            imageSize: imgSize
        )

        if let cropResult = try? await visionManager.perspectiveCorrect(
            image: cgImage,
            corners: pixelCorners,
            detection: manualDetection,
            format: chekiFormat,
            preserveCornerOrder: true
        ) {
            let croppedUIImage = UIImage(cgImage: cropResult.cgImage)
            if let croppedJPEG = croppedUIImage.jpegData(compressionQuality: 0.92),
               let encodedJSON = ChekiItem.encodeNormalizedCorners(manualNorm) {
                var recognizedDate = photo.detectedOCRDate
                if !photo.hasManuallyModifiedDate && recognizedDate == nil {
                    recognizedDate = await visionManager.recognizeDate(from: cropResult.cgImage)?.date
                }
                let resolvedFormat = FilmFormat.resolvedConcreteFormat(
                    preferred: selectedFormat,
                    specName: cropResult.filmSpecification?.format.rawValue,
                    outputSize: cropResult.outputSize
                )
                let sharingEnabled = StoreKitManager.shared.contributionState.isSharingEnabled
                let initialSnapshot = initialCornersSnapshot
                let autoPixelCorners: [CGPoint]? = initialSnapshot.count == 4
                    ? initialSnapshot.map { CGPoint(x: $0.x * imgSize.width, y: $0.y * imgSize.height) }
                    : nil
                Task.detached(priority: .utility) {
                    _ = await ChekiAlignmentTelemetryService.shared.enqueueIfEligible(
                        sourceImage: cgImage,
                        userCorners: pixelCorners,
                        autoDetectedCorners: autoPixelCorners,
                        filmFormat: chekiFormat,
                        isSharingEnabled: sharingEnabled
                    )
                }
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                onApplyManualCrop(
                    croppedJPEG,
                    croppedUIImage,
                    encodedJSON,
                    recognizedDate,
                    resolvedFormat,
                    didRotateSourceImage ? sourceUIImage : nil,
                    borderInsetPercentage
                )
                onClose()
            }
        } else {
            showBanner(L10n.tr("頂點不可交錯", "四隅が交差しています"))
        }
    }

    private func showBanner(_ text: String) {
        withAnimation {
            statusBannerText = text
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            withAnimation {
                if statusBannerText == text {
                    statusBannerText = nil
                }
            }
        }
    }

    private static let defaultQuadCorners: [CGPoint] = [
        CGPoint(x: 0.12, y: 0.12),
        CGPoint(x: 0.88, y: 0.12),
        CGPoint(x: 0.88, y: 0.88),
        CGPoint(x: 0.12, y: 0.88)
    ]

    private static func aspectFitRect(imageSize: CGSize, in viewportSize: CGSize, padding: CGFloat) -> CGRect {
        let availW = max(1, viewportSize.width - padding * 2)
        let availH = max(1, viewportSize.height - padding * 2)
        let imgW = max(1, imageSize.width)
        let imgH = max(1, imageSize.height)
        let scale = min(availW / imgW, availH / imgH)
        let fitW = imgW * scale
        let fitH = imgH * scale
        return CGRect(
            x: (viewportSize.width - fitW) / 2.0,
            y: (viewportSize.height - fitH) / 2.0,
            width: fitW,
            height: fitH
        )
    }

    private static func transformedImageRect(
        baseRect: CGRect,
        viewportSize: CGSize,
        scale: CGFloat,
        pan: CGSize
    ) -> CGRect {
        let clampedPan = clampedPanOffset(pan, baseRect: baseRect, viewportSize: viewportSize, scale: scale)
        let scaledW = baseRect.width * scale
        let scaledH = baseRect.height * scale
        let centerX = viewportSize.width / 2.0 + clampedPan.width
        let centerY = viewportSize.height / 2.0 + clampedPan.height
        return CGRect(
            x: centerX - scaledW / 2.0,
            y: centerY - scaledH / 2.0,
            width: scaledW,
            height: scaledH
        )
    }

    private static func clampedPanOffset(
        _ pan: CGSize,
        baseRect: CGRect,
        viewportSize: CGSize,
        scale: CGFloat
    ) -> CGSize {
        let scaledW = baseRect.width * scale
        let scaledH = baseRect.height * scale
        let maxOffsetX = max(40, (scaledW - viewportSize.width) / 2.0 + 60)
        let maxOffsetY = max(40, (scaledH - viewportSize.height) / 2.0 + 60)
        return CGSize(
            width: min(max(pan.width, -maxOffsetX), maxOffsetX),
            height: min(max(pan.height, -maxOffsetY), maxOffsetY)
        )
    }
}

// MARK: - Preview

#Preview("04. 批次配對工作台 (格狀撲克牌展開 + 多人歸檔)") {
    BatchPairingView()
        .modelContainer(try! ModelContainerProvider.preview(withSampleData: true))
}

