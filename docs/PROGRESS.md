# ChekiLens 開發進度與斷點記錄 (Progress & Task Board)

> **使用說明**：本文件為 ChekiLens 專案之「單一進度事實來源（Single Source of Truth）」。
> AI 代理人或開發者在開始任何工作前，**必須先讀取本文件與** `git status`，確認最新斷點；在完成任何任務後，**必須立即更新此文件之狀態並進行 git commit**。

---

## 📍 最新狀態摘要 (Current Checkpoint)

- **最後更新時間**：2026-12-30
- **進行中的修正**：於 `feat/uiux` 完成 **歸到成員相簿後從最上層 ChekiLens 相簿移出參照**：
  1. **原因**：拍立得一開始沒指定成員時會放進系統最上層 `ChekiLens` 相簿。後來指派成員後，同步會把同一張 `PHAsset` 加進「團體 › 成員」相簿，但不會從 `ChekiLens` 相簿移出參照，因此 Mac／iPhone「照片」裡該相簿仍看得到已歸成員的照片。
  2. **修正**：當項目已指派成員、且正／背面資產已在對應成員系統相簿時，只從最上層 `ChekiLens` 相簿 `removeAssets` 移出參照。不刪照片本身、不從成員相簿移除、不改 App 內資料。沒有成員的照片繼續留在 `ChekiLens`。只處理 App 項目的 front／back asset；使用者手動放進該相簿、對不上項目的照片不動。啟動重綁、`syncItemsToSystemPhotoLibrary`、`addExistingAsset` 與寫入成員相簿後都會走到這段清理。判斷抽成 `PhotoLibrarySyncMatcher.shouldRemoveReferenceFromUnassignedAlbum`。
  3. **驗證**：`PhotoLibraryUnassignedAlbumCleanupTests` 7 項與 `PhotoLibrarySyncMatcherTests` 9 項通過。Debug 編譯通過（Team `YQ96QH9M8W`，CloudKit entitlement 保留）。已安裝並啟動 iPhone 18 Pro Max（`00008160-0018791E3478000A`）與 iPhone 12 mini（`00008101-001259C61440001E`）。打開 App 後，已歸成員的照片應從系統 `ChekiLens` 相簿消失，但仍在成員相簿與 App 裡。Mac「照片」需等 iCloud 照片同步。
- **先前修正**：於 `feat/uiux` 完成 **iCloud 同步後系統相簿不再重複寫入**：
  1. **原因**：`ChekiItem.frontAssetIdentifier` / `backAssetIdentifier` 是各裝置自己的 `PHAsset.localIdentifier`，卻會跟著 CloudKit 同步。18 Pro 新裝並開啟同步後，本機找不到 12 mini 的 ID，`updateOrSaveImage` 與相簿全量同步就把同一張再寫進系統相簿；這些新 ID 再同步回 12 mini 後，12 mini 也會再新建一次。`ChekiCloudAssetService` 先前只看 ID 是否為空，沒確認本機資產是否真的存在。
  2. **修正**：同步時先用本機仍有效的 ID、`PHCloudIdentifier`、同一成員相簿／相近拍攝時間與畫面 hash 找回既有資產，找到就更新、不新建。本機 ID 另存在裝置端，避免被他機 ID 覆寫後失效。啟動重綁只對上既有照片、不新建。拿得準的 App 重複副本只從該成員系統相簿移出，不刪圖庫裡的照片；「最近項目」若仍看得到多餘副本，需手動刪。
  3. **驗證**：`PhotoLibrarySyncMatcherTests` 9 項與 `ChekiCloudAssetServiceTests` 9 項通過（已有本機資產時不再新建；遠端新項目才寫入一次）。Debug 編譯通過（Team `YQ96QH9M8W`，CloudKit entitlement 保留）。已安裝並啟動 iPhone 18 Pro Max（`00008160-0018791E3478000A`）與 iPhone 12 mini（`00008101-001259C61440001E`），兩台皆未鎖屏。
- **先前修正**：於 `feat/uiux` 完成 **批次放大頁刪除鈕改為確認套用並移除右上叉叉**：
  1. **按鈕**：批次工作台點進單張後的放大頁，底部紅色垃圾桶改為白色 `checkmark` 圓鈕（44 pt）。打勾會確認這張照片目前已做的裁切、旋轉、規格與日期修改（操作當下已寫入工作台；若旋轉仍在進行會等寫回完成），然後回到工作台。右上角叉叉已移除，返回仍用點選空白／照片或下拉。此頁不再提供刪除／排除入口；工作台卡片上的排除仍保留。
  2. **驗證**：Debug 編譯通過（Team `YQ96QH9M8W`，CloudKit entitlement 保留）。已安裝並啟動 iPhone 18 Pro Max（`00008160-0018791E3478000A`）與 iPhone 12 mini（`00008101-001259C61440001E`），兩台皆未鎖屏。
- **先前修正**：於 `feat/uiux` 完成 **白平衡不再彈出色溫色調視窗**：
  1. **拿掉的提示**：單張檢視進入白平衡後，照片底部不再疊「點選白色邊框校正白平衡」橫幅（含重置、確認），套用後也不再彈出「白平衡 · 色溫 · 色調」數字膠囊。重置成功的提示同樣不再蓋住照片。批次與其他畫面沒有同樣的彈窗。
  2. **校正仍保留**：底部工具列滴管進入白平衡，點白色邊框仍會校正並寫回系統相簿。確認改由同一顆按鈕（變為 `checkmark`）或右上 `⋯` 的「完成白平衡」。已校正時，重置在右上 `⋯` 的「重置白平衡」，不另加會擋住照片的膠囊。
  3. **驗證**：Debug 編譯通過（Team `YQ96QH9M8W`，CloudKit entitlement 保留）。已安裝並啟動 iPhone 18 Pro Max（`00008160-0018791E3478000A`）與 iPhone 12 mini（`00008101-001259C61440001E`），兩台皆未鎖屏。
- **先前修正**：於 `feat/uiux` 完成 **連續旋轉第二次閃退**：
  1. **原因**：上一輪把旋轉改成像素尺寸與 `scale = 1.0` 後，空白問題消失，但詳情頁 `rotateCurrentFaceQuarterTurn`、裁切頁 `rotateSourceImage90DegreesCounterClockwise` 與批次工作台同名旋轉仍在主執行緒對原圖做全尺寸重繪與 JPEG 編碼。第一次旋轉後記憶體裡留下未壓縮大圖，第二次再配置一份同等點陣並寫回，iPhone 18 Pro Max 這類大圖容易被系統以記憶體壓力結束行程。兩台實機當下沒有新的 ChekiLens `.ips` 或當日 Jetsam 檔，因此以程式路徑與記憶體峰值判定為 jetsam 風險，而不是四角 `orderPoints` 越界。
  2. **修正**：旋轉改到背景執行緒；裁切畫面先轉 1400px 顯示代理圖與四角；寫回長邊上限 4096，連續旋轉尺寸不再放大。詳情頁、裁切頁與批次工作台都走同一套佇列，旋轉中不可用舊底圖裁切。橫式照片可轉回直式，內容與四角跟著轉。
  3. **驗證**：`ImageRotationDisplayTests` 7 項通過（含連續旋轉 6 次尺寸不放大、橫式轉直式、超大圖第二次旋轉仍受長邊上限且畫面有內容、四角連續旋轉仍在範圍內）。已編譯並安裝、啟動 iPhone 18 Pro Max 與 iPhone 12 mini。請在實機把圖二那種厚邊在右的橫式照片轉回直式，並連續旋轉兩次以上確認不再閃退。
- **先前修正**：於 `feat/uiux` 完成 **連續旋轉後裁切畫面照片變空白**（旋轉改以 `cgImage` 像素尺寸與 `scale = 1.0` 重繪）。
- **更早修正**：於 `feat/uiux` 完成 **相機貼近拍攝自動微距**（虛擬多鏡頭自動微距、無微距機型降級）。
- **更早修正**：已將 `feat/multi-device-icloud-sync` 合併至 `main`，並於 `feat/uiux` 以最小改動完成 **批次配對自動配對策略與新增成員精準套用修正**：
  1. **自動配對策略（先獨立分開、偵測到背面才合併）**：於 `StagingSlotDeckReducer.buildAutoPairedSlots` 與 `BatchPairingView` 調整自動配對模式，匯入／拍攝一開始所有相片皆先維持單張獨立分開，待背景 Vision 偵測到背面（`.likelyBack`）時才將相鄰正反面自動合併為一組雙面 Slot（無背面時不重複重建 Slot ID）。
  2. **新增成員精準套用與頂部成員選擇改為顯式套用**：為 `QuickCreateIdolSheet` 新增 `onCreatedMember` 回呼，移除 `BatchPairingView` 與 `ChekiInfoView` 透過 `onChange(of: idolMembers.count)` 取 `idolMembers.last`（可能誤抓既有成員並覆蓋全部卡片）的舊邏輯；從單張卡片選單新增成員後僅套用該新建成員至點選的那張照片，且於一覽表（`LibraryView`、`AlbumHeroDetailView`、`LibrarySearchView`）、單張檢視（`ChekiDetailView`）與資訊面板（`ChekiInfoView`）新增成員後直接套用至當前照片。另修正批次工作台頂部「成員」選擇器：選取成員時不再自動套用至全部照片，須點擊「全部套用」或「選擇套用」後才實際寫入對應卡片，且歸檔時嚴格依各卡片已套用之成員為準。
  3. **規格與日期彈出卡片最佳化**：移除 `SlotFormatAndDateEditorSheet` 頂部重複的資訊摘要欄，並收緊內距與調整預設 detent 高度至 `640pt`，讓 `iPhone 12 mini` 彈出後即可完整顯示整個日曆與底部操作鈕、不需上滑捲動。
  4. **手寫日期 OCR 精度與格式擴充**：於 `VisionManager+OCR.swift` 新增空間近接兩行文字合併（`combineAdjacentTwoLineObservations`）與左下／右下／上方細條專屬 ROI，完整支援左下／右下兩行手寫日期（如 `2026 / 11♡22`、`2026r / 11x22`）、愛心取代 `0`（`2♡26` → `2026`）、愛心／`x`／`v` 分隔符，以及 8～9 碼連結數字（`20261122`、`202611222`）；`PhotoLibraryDateSyncTests` 全數 6 項測試（含兩行圖檔端對端辨識與 12 種手寫變體解析）通過。
  5. **單元測試驗證**：`StagingSlotDeckReducerTests` 全數 15 項與 `PhotoLibraryDateSyncTests` 全數 6 項測試於 `iPhone 12 mini`（iOS 26.1）模擬器全數通過。
- **當前所屬階段**：Phase 6.6 / UIUX 體驗優化 (`feat/uiux`)
- **當前分支**：`feat/uiux`
- **最新穩定 Git Commit**：將隨本次提交更新於 `feat/uiux`
- **下一動執行指示**：請在 iPhone 與 Mac「照片」查看最上層 `ChekiLens` 相簿：已歸成員的照片應已移出該相簿參照，但仍在成員相簿與 App 內。沒有成員的照片應仍留在 `ChekiLens`。Mac 端若尚未更新，請等 iCloud 照片同步。其後再持續於 `feat/uiux` 進行 UI/UX 優化或接續 **Task 6.3（App 圖示、啟動畫面與 App Store 截圖）**。

---

## 🔄 斷點續傳協議 (Continuation Protocol)

當對話因**每日 AI 額度耗盡 (429 Quota Limit)** 或重啟而中斷時，請遵守以下規則：

1. **恢復開發時的第一句 Prompt**：
  > 「請先閱讀 `docs/PROGRESS.md`，並執行 `git status` 與 `git log -n 3` 檢查最新程式碼狀態。確認目前進度停在哪裡，然後接續執行下一個標記為 `[ ]` 或 `[/]` 的任務。」
2. **原子化原則**：
  - 每次提示只專注完成 **1 個任務**。
  - 完成一個任務後，AI 必須：
  1. 執行編譯/測試驗證。
  2. 更新本文件（將 `[ ]` 改為 `[x]`，並更新上方「最新狀態摘要」）。
  3. 進行 git commit（格式：`feat(模組): 完成 Task X.X 任務內容`）。

---



## 📋 原子微任務清單 (Atomic Tasks)



### 階段 0：環境與規範 (Phase 0: Project Setup)

- [x] **Task 0.1**: 專案目錄初始化、Git 倉庫建立與標準 `.gitignore` 設定
- [x] **Task 0.2**: 建立 AI 代理人開發指引規約 (`AGENTS.md`, `CLAUDE.md`, `.cursorrules`)
- [x] **Task 0.3**: 複製並歸檔需求設計規格 (`cheki_app_design.md`, `cheki_uiux_spec.md`, UI 展示檔)

---



### 階段 1：資料模型與核心架構 (Phase 1: Domain Models & SwiftData)

- [x] **Task 1.1**: 建立 Xcode iOS 專案結構（SwiftUI + SwiftData + iOS 17/18 Target）
- [x] **Task 1.2**: 定義 SwiftData 實體模型
  - `ChekiItem.swift`（正反面圖片資料、拍攝時間、手寫OCR時間、規格比例、邊界偏移率）
  - `IdolGroup.swift`（團體名稱、顏色識別、排序權重）
  - `IdolMember.swift`（成員藝名、本名、頭像圖、標籤、所屬團體關聯）
  - `ChekiMemo.swift`（特典會活動名稱、會話筆記文字、#標籤列表）
- [x] **Task 1.3**: 建立 ModelContainer 預設注入器與預覽假資料生成器（用於 SwiftUI Preview）
- [x] **Task 1.4**: 編寫資料層單元測試（CRUD、正反雙面綁定與級聯刪除）並驗證通過

---



### 階段 2：影像核心演算法 (Phase 2: Vision & Core Image Pipeline)

*參考來源：*`src/image_process/cheki_crop.py`

- [x] **Task 2.1**: 建立 `VisionManager.swift` 核心類別與影像方向/色彩空間預處理
- [x] **Task 2.2**: 實作第一層矩形辨識（`VNDetectRectanglesRequest` 自動錨點偵測）
- [x] **Task 2.3**: 實作第二/三層 Fallback 機制（邊緣偵測與白色相紙外框輪廓求解）
- [x] **Task 2.4**: 實作 `CIPerspectiveCorrection` 透視校正與比例鎖定（Mini: 86×54, Square: 86×72, Wide: 86×108）
- [x] **Task 2.5**: 實作邊界微調偏移（Inset / Outset -3% ~ +3% 矩陣微調）
- [x] **Task 2.6**: 實作底部手寫日期 OCR（`VNRecognizeTextRequest` 指定白邊區域掃描 + Regex 日期解析器）
- [x] **Task 2.7**: 撰寫影像演算法單元測試（72 張實體圖 Benchmark，100% 偵測成功，Xcode 17 項單元測試全數通過）

---



### 階段 2.5：專屬 AI 模型訓練與整合 (Phase 2.5: CoreML Keypoint Model)

*採用方案 B：使用手動標註資料訓練四角關鍵點模型，徹底解決極端環境誤判*

- [x] **Task 2.5.1**: 收集更多樣化的實體照片（如：手持、極端反光、黑色背景、複雜桌面）並放入 `TestData/images`，使用 WebUI 產生 `cheki_annotations.jsonl`
- [x] **Task 2.5.2**: 撰寫 Python 資料擴充腳本 (Data Augmentation)，將數十張原始圖片自動旋轉/扭曲/變色擴充為 1000+ 張訓練集
- [x] **Task 2.5.3**: 撰寫並執行 PyTorch 模型訓練腳本，將訓練完成的模型匯出為 iOS 專屬格式 (`ChekiCornerNet.mlpackage`)
- [x] **Task 2.5.4**: 將 CoreML 模型匯入 Xcode 專案，實作 `VisionManager+CoreML.swift`，直接輸出斜四角座標

---



### 階段 2.8：終極混合式高精度影像辨識引擎 (Phase 2.8: Hybrid Precision Pipeline v2)

*融合 Apple 原生直線精度 (15px 貼齊)、白邊幾何感知、內框外彈策略、背面水平膠帶錨點與 YOLO11-Pose 兜底*

#### 🏗️ 整體架構流程圖 (Overarching Architecture Pipeline)

```
輸入原始照片 (EXIF 物理轉正)
      │
      ▼
[Layer 0: 背面 OCR 快速掃描 (10ms)]
  ├─ 找到 instax / mouth 關鍵字 ──► 【進入背面分支】
  │                                      │
  │                                      ├─ 1. OCR 檢測文字上下方位 ──► 決定 180° 翻正方向
  │                                      ├─ 2. CIDetector / Hough 水平線 ──► 鎖定上下黑膠帶 Y 邊界
  │                                      └─ 3. YOLO11-Pose Bounding Box ──► 鎖定左右 X 邊界
  │                                      └─► 合成高精度背面四角透視校正
  │
  └─ 未找到背面文字 ──► 【進入正面/彩繪分支】
                            │
                            ▼
      [Layer 1: Apple 原生 VNDetectRectanglesRequest (5ms)]
                            │
                            ▼
              [驗證 A: 白邊比例與長寬比感知 (Ratio Sensing)]
                ├─ 【合格 (存在正常白邊)】
                │     │
                │     ▼
                │   [驗證 B: 四邊垂直平行角度檢查 (Orthogonality)]
                │     ├─ 四角夾角接近 90° (±5°) ──► 驗證通過
                │     └─ 某頂點偏斜 ──► [精密二次修正] 局部 ROI 視窗二次 Vision 修正
                │
                └─ 【不合格 (無白邊 / 比例異常)】
                      │
                      ├─ 情況 1: 面積比例過小且接近 4:3 ──► 【誤抓內部相片】
                      │     │
                      │     └─► [內框反推外框策略] 依 Mini/Square/Wide 物理幾何外彈
                      │           └─► 重新送回 [驗證 A] 檢查
                      │
                      └─ 情況 2: 滿版彩繪 / 極暗底漏抓 / 上白邊消失
                            │
                            └─► 【重新判斷: 全圖 YOLO11-Pose Fallback】
                                  └─► 輸出 4 個任意透視關鍵點兜底 (保證 0 嚴重翻車)
                            │
                            ▼
      [終端格式化: 規格感知與防拉伸變形 (Aspect Formatter)]
        ├─ 對角線與有效長寬比比對 ──► 自動判定 Instax Mini (直/橫) / Square / Wide (直/橫)
        ├─ 自動還原真實物理比例輸出 (如 Mini: 540x860 或 860x540)
        └─ 徹底消除橫向或 Wide 被強拉壓扁之問題
```



#### 📋 Phase 2.8 開發任務清單 (Development Checklist)

- [x] **Task 2.8.1**: 實作底片規格感知與防拉伸輸出模組 (`AspectRatioClassifier.swift`)
  - 以四邊形對角線長度比與面積比，精準分類 Instax Mini (直/橫)、Instax Square、Instax Wide (直/橫)
  - 動態指定 `CIPerspectiveCorrection` 的標準輸出解析度，防止橫向與 Wide 被強制拉伸變形（DSCF2190、IMG_1886 驗證通過）
- [x] **Task 2.8.2**: 實作白邊分佈感知與內框反推外框模組 (`FrameExtrapolator.swift`)
  - 分析長短邊比例是否符合內部照片特徵（長寬比接近 1.348）
  - 若檢測到誤抓內部深色畫面，依據富士工業規格（左右4mm、上5mm、下巴19mm）精確外彈還原外框，驗證錯誤率降低 70%~87%（DSCF3716、IMG_7280 驗證通過）
- [x] **Task 2.8.3**: 實作四邊垂直平行驗證與局部 ROI 二次精密修正 (`VisionManager+Refinement.swift`)
  - 計算四邊斜率向量與相鄰邊夾角，自適應偵測偏角大於 4° 的單點異常漂移
  - 針對偏移頂點（如 287136 右上角漂移 69px）利用其餘正交頂點形成的幾何向量精確修正，驗證誤差降低 60%（287136 驗證通過）
- [x] **Task 2.8.4**: 實作背面專用雙重錨點定型模組 (`BacksideDetector.swift`)
  - OCR 檢測頂部 "Don't put in mouth" 與底部 "instax/FUJIFILM" 關鍵字分類背面與 180° 方向判斷
  - 結合橫向跨距錨點與工業標準尺寸幾何定型，實測 6 大實體背面 100% 成功偵測（DSCF0024、0026、0032、0034、0042、IMG_6529 全數通過）
- [x] **Task 2.8.5**: 整合 YOLO11-Pose 作為全圖重判 Fallback 兜底機制 (`VisionManager+Fallback.swift`)
  - 將 YOLO11-Pose 匯出為 iOS 專屬 CoreML 模型 (`ChekiPoseNet.mlpackage`)，以物件語義全圖感知作為 Layer 1.8 兜底防線
  - 針對滿版彩繪（如 DSCF0025.JPG）、極端反光或 Native Vision 漏抓案例精準重判，並經 AspectRatioClassifier 幾何鎖定（DSCF0025 驗證通過）
- [x] **Task 2.8.6**: 驗證與基準回歸測試 (`run_hybrid_benchmark.swift` 全量評測)
  - 在 66 張極端驗證集（含 6 大暗底背面、滿版彩繪、橫向 Wide、傾斜透視）全面執行盲測
  - 達成 66/66 (100.0%) 偵測率、0 重大翻車 (Catastrophic Failures = 0)、背面 6/6 100% 成功命中
  - 輸出全量 4K 裁切成果至 `TestData/benchmark_output_hybrid/`

---



### 階段 2.9：混合辨識引擎精度重構與 11 大瑕疵清零 (Phase 2.9: Precision Engine v2.1 Refactor)

*專項分支：*`feat/vision-precision-refinement`
*目標：徹底修復用戶抽檢發現之 11 大邊界、回退、誤外彈與關鍵點丟失案例，並將該 11 個案例單獨輸出至獨立資料夾供人工驗收*
*防跑偏守門協議 (Anti-Drift Guard)：每一微任務完成後，必須無條件執行* `scripts/verify_no_regression.swift`*，確保 49 張既有正常樣本通過率恆為 100.0%、6 張背面恆為 100.0%，任何非預期飄移即刻觸發回退防護。*

#### 📋 Phase 2.9 開發任務清單 (Development Checklist)

- [x] **Task 2.9.1 (方案 3)**: 實作 Layer 1 雙階段視窗過濾與防回退面積保護 (`VisionManager+Layer1Vision.swift`)
  - 第一階段啟用拍立得黃金比例窗（`0.45 ~ 0.95` 直向與 `1.05 ~ 1.85` 橫向），限制 `maximumObservations = 5`，徹底根除 `IMG_7882` 被 20 個碎雜訊塞滿名額問題
  - 引入面積下限保護（<35% 且長寬比異常時列為可疑），防止 `IMG_3491` 局域截半回退
  - 單元測試 4/4 100% 通過（`IMG_7882` 46.9% 面積 100% 捕獲、`IMG_3491` 由 29% 局域截半成功還原至 61.2% 全卡）
- [x] **Task 2.9.2 (方案 1)**: 實作內外雙輪廓幾何互鎖與外彈反差防護 (`FrameExtrapolator.swift`)
  - 外緣環狀色彩反差檢查（Outer Ring Contrast Gate）：外緣為黑色時嚴禁外彈，徹底根除 `287136` 外框被二次外彈包入黑底問題
  - 邊界溢出剛體投影：當底邊切出螢幕時，以完整之內部相片 4 角幾何推導外框，根治 `DSCF0984` 底邊無實體線問題
  - 修正橫豎下巴方位判定，解決 `DSCF0041 2` 與 `DSCF3696` 邊框分配錯誤
  - 防跑偏審計 100% 通過（49/49 既有樣本 0 飄移，6/6 背面 100% 保持）
- [x] **Task 2.9.3 (方案 2)**: 實作動態正交向量修正與 1D Sobel 梯度邊緣吸附 (`VisionManager+Refinement.swift`)
  - 降低歪斜觸發門檻至 2.0°，以長寬比適配度 (Format Error) 與對角直角偏差取代單純角度比值，徹底消滅 `IMG_1979` 的 TR/BR 互毀誤修 bug
  - 實作沿法向量之 1D Sobel 梯度邊緣吸附，自動鎖定黑白交界階躍線，校正 `287137`、`DSCF0008`、`IMG_7364` 浮起與偏斜頂點
  - 防跑偏審計 100% 通過（66/66 全量通過，49/49 基準樣本 0 飄移，6/6 背面 100% 保持，IMG_1979 異常徹底消除）
- [x] **Task 2.9.4 (方案 4)**: 實作 4 邊直線擬合相交求交點、多輪迭代收斂迴圈與 YOLO 全卡錨點比例修正 (`VisionManager+Refinement.swift`, `VisionManager+Fallback.swift`, `FrameExtrapolator.swift`)
  - 實作 1D Sobel 多點梯度直線擬合與相鄰直線幾何求交點（Line-Fitting Consensus Intersection），引入對邊平行約束保護，徹底消除 `287136` 頂邊斜角、`DSCF0008` 右側 167px 歪斜、`IMG_3491` 左側傾斜與 `IMG_7882` 右上角凹陷
  - 放寬直向 Mini 內框長寬比窗口至 1.20~1.385，精準救回 `DSCF0041 2` 內框誤抓並補全 4 邊完整相紙白框（面積由 7.5M 提升至 12.3M px）
  - 升級 YOLO CoreML 錨點評選演算法（面積與規格契合度加權評分），徹底解決 `IMG_6530` 滿版彩繪左側 500px 截半問題，輸出 6.15M px 標準 Mini 直式卡片
  - 防跑偏審計 100% 通過（66/66 全數命中，49/49 基準樣本 0 飄移，6/6 背面 100% 保持）
- [x] **Task 2.9.4.1 (專項微調)**: 專項邊界反差探測與自然透視保護 (`VisionManager.swift`, `VisionManager+Refinement.swift`, `VisionManager+Fallback.swift`)
  - `DSCF0041 2`: 於 `FrameExtrapolator` 外彈後串接 `refineQuadrilateral`，自動貼合實體外框邊緣，將右上角頂點向上拉昇 416px 消除歪斜
  - `IMG_3491`: 調整 `skewThresholdDegrees` 至 2.3°，將 2.03° 自然透視收斂識別為正常透視，杜絕破壞性平行四邊形重投射，完整保留左下角真實位置 (401.8px)
  - `IMG_6530`: 於 YOLO Fallback 中引入橫向實體邊界探測（Edge Contrast Snapping），自動探測右側與左側明暗階躍邊界，將右上角向左微調 124px，左邊界向左延伸 75px，完美重現滿版彩繪
  - 防跑偏審計 100% 通過（66/66 全數命中，49/49 基準樣本 0 飄移，6/6 背面 100% 保持）
- [x] **Task 2.9.4.2 (專項微調 II)**: 淺色桌面階躍差自適應、橫向大下巴限制與 Wide 自然透視保護 (`VisionManager+Refinement.swift`)
  - `IMG_1908`, `IMG_1921`, `IMG_2142`, `IMG_2279`, `IMG_3902` (淺色木紋桌): 實作越界安全 Luminance 取樣，杜絕 $Y < 0$ 偽造黑底階躍，並將 Sobel 梯度採樣升級為階躍差自適應 ($\Delta I \ge 25.0$)，徹底消除頂邊被誤吸附至 $Y = 0.0$ 的 230px 桌面留白問題
  - `DSCF2190`: 限制深搜僅在直向且比例異常時啟用 (`isPortrait && currentRatio < 1.50`)，橫向 Mini 嚴格使用 25px 邊緣微調，消除 187px 頂部歪斜，完美還原水平直角卡片
  - `IMG_1886`: 放寬橫向 Wide 規格自然透視門檻至 3.5° (`!isPortrait && ratio <= 1.35`)，杜絕破壞性平行四邊形重投射，右下角 (BR) 完整保留真實位置 (3671.3px)
  - `DSCF0984`: 左右兩側邊界擬合微調，右側白邊寬度還原為 174px，左側 196px，對稱平衡
  - 防跑偏審計 100% 通過（66/66 全數命中，49/49 基準樣本 0 飄移，6/6 背面 100% 保持）
- [x] **Task 2.9.5 (驗收)**: 專項瑕疵驗收、全量基準測試與新舊版本對照導出 (`scripts/run_hybrid_benchmark.swift`, `scripts/export_comparison.swift`)
  - 建立專屬輸出資料夾 `TestData/benchmark_output_problematic_cases/`，同步導出全量 65 張修復圖供人工驗收
  - 全量 66 張驗證集盲測，確認指標與視覺皆優於 `main` 分支（全量命中 100%，基準 49/49 零漂移，背面 6/6 保持）
  - 建立新舊版本雙向對照導出工具 (`scripts/export_comparison.swift`)，將當前 Commit 與 `ff7d866` 全量成對導出至 `TestData/benchmark_comparison/`（以 `_current.jpg` 與 `_ff7d866.jpg` 後綴區分）方便使用者逐圖比對
- [x] **Task 2.9.6 (滿版塗鴉跨邊專項優化)**: 實作外框 25 射線 RANSAC 直線擬合與背景盒文字誤判防護 (`VisionManager+Refinement.swift`, `VisionManager.swift`, `BacksideDetector.swift`, `scripts/benchmark_60_painted_and_pairs.swift`)
  - 切出專項分支 `feat/vision-painted-border-refinement`
  - 針對 `DSCF0029.JPG`（綠紅 `#` 格紋跨邊彩繪 + 貼紙遮擋內框）、`DSCF0073.JPG`（粗黑麥克筆跨邊）、`DSCF0012.JPG`（粉紅字跨邊）因跨邊筆觸切斷矩形輪廓導致 `VNDetectRectanglesRequest` 僅抓到局部碎片（`14.0%` / `4.1%` 面積）或嚴重梯形歪斜（`26.2°`）之問題，實作 `detectOuterPerimeterQuad`：由畫面四邊向內發射 25 道掃描射線，支援「深色背景階躍」與「陰影溝槽至白邊階躍」雙重邊緣步階檢測，並透過 RANSAC + OLS 直線擬合精準求解相紙四角交點（`DSCF0029.JPG` 由 `14.0%` 碎片還原至 `87.6%` 完整相紙、比例 `1.572`）
  - 於 `BacksideDetector.swift` 加入面積佔比（`>= 18%`）與拍立得長寬比守門，防止桌角背景之 `instax` 底片盒局部文字（如 `DSCF0050.JPG`、`DSCF0059.JPG`）誤觸發背面分支
  - 完成 `/Users/tcwang/Documents/ChekiLens/TestData/images` 60 張綜合基準測試（12 張滿版塗鴉正面 + 6 張拍立得反面 + 42 張拍立得正面 = 60/60 100.0% 通過）與既有 66 張防跑偏回歸測試（66/66 100.0% 零回退）

---



### 階段 3：iOS 系統相簿與權限管理 (Phase 3: Photos Framework Sync)

- [x] **Task 3.1**: 封裝 `PhotoLibraryManager.swift`（PHPhotoLibrary 授權狀態處理）
- [x] **Task 3.2**: 實作自動建立相簿階層結構（`ChekiLens` › `團體` › `成員` 資料夾）
- [x] **Task 3.3**: 實作同秒寫入機制（正面與背面照片賦予同秒 `creationDate` 緊鄰存入相簿）
- [x] **Task 3.4**: 實作 OCR 日期回寫相簿時間軸（使用手寫日期取代翻拍當日時間）

---



### 階段 4：UI 介面開發 (Phase 4: SwiftUI Views - iOS 18 HIG)

*參考來源：*`docs/ui/` *僅作功能架構參考，實作嚴格遵循 Apple HIG 原生 SwiftUI 與 Apple 相簿設計規範*

- [x] **Task 4.1**: 實作「01. 歡迎導引輪播 (`OnboardingView.swift`)」（Apple 標準功能展示、3D 翻轉與 86×54 正位互動展示、相簿與相機權限引導）
- [x] **Task 4.2**: 實作「02. 典藏與相冊首頁 (`LibraryView.swift` / `ContentView.swift`)」
  - 底部導覽列比照 Apple 原生相簿：左側膠囊切換「全部 / 相冊」，右側獨立圓形「搜尋 (`Tab(role: .search)`)」按鈕，「設定」收納至右上角 `⋯` 選單
  - 「相冊」採用 Apple 相簿 1:1 圓角滿版封面磚（左下角白字疊加標題），頂部保留「團體 | 成員」分段控制（移除下方個人數字膠囊列）
  - 基本相簿構造為 `團體 > 成員`，切換頂部「成員」可無視團體階層直接展開全部成員；點開相冊後呈現全幅 Hero 封面 + 緊密縮圖網格
  - 擴充 `PreviewData` 測試資料集（3 個團體、6 位成員、13 張含正反雙面與未分類之拍立得、備忘錄與 `#標籤`）
- [x] **Task 4.3**: 實作「03. 即時相機掃描 (`CameraScannerView.swift`)」（採用 Apple 原生相機介面規範）
  - AVFoundation 相機預覽流（含模擬器擬真取景器 Fallback）
  - 3×3 九宮格 ＋ 綠色拍立得虛線追蹤框 ＋ 點擊對焦黃框 ＋ `.5 / 1× / 2` 倍率切換圈
  - 頂部曝光指示（`-0.3`）與閃燈控制、底部黃字模式轉盤（防反光 / 拍照 / 正反雙面）與雙環白色快門鈕
- [x] **Task 4.4**: 實作「04. ペアリング 批次配對工作台 (`BatchPairingView.swift`)」（嚴格遵循 Apple iOS 18 原生 HIG 規範）
  - `PhotosPicker` 多選匯入（`maxSelectionCount: nil` 不設張數上限）與工作台內追加照片
  - 原生 Segmented Control 三段模式切換（`直接執行` / `自動配對` / `手動配對`）與成員、相紙規格選單
  - Apple Vision 雙正面防呆警示、正反順序顛倒提示、一鍵自動修正、左滑（`swipeActions`）解除配對與對調手勢
  - 內建 8 張工作台測試照片組（含雙正面與正反顛倒警示案例），並將 `PreviewData` 擴充至 4 個團體、9 位成員、20 張拍立得
- [x] **Task 4.5**: 實作「05. 写真詳細 單張全螢幕檢視 (`ChekiDetailView.swift`)」（嚴格遵循 Apple iOS 18 原生相簿單張檢視規範）
  - 頂部半透明毛玻璃日期時間藥丸（`9月17日 · 16:26 · 成員名稱`）＋ 左上圓形返回鈕 ＋ 右上 `⋯` 選單
  - 底部縮圖膠卷 (Filmstrip Scrubber) 橫向滾動切換、左右滑動翻頁、點擊全螢幕沉浸模式
  - Apple Photos 標準 5 大工具列按鈕（分享、愛心 `#最愛`、ℹ️ 資訊面板、邊界與比例調整、垃圾桶刪除）
  - 3D Y 軸 180° 翻轉動畫（雙擊或點選右上角翻轉膠囊查看背面手寫簽名；單面拍立得支援直接補上背面或一鍵生成測試手寫背面）
  - 擴充 `PreviewData` 拍立得正反面渲染器（加入擬真背面手寫感謝留言、`FUJIFILM instax` 標記與正面下巴手寫日期簽名）
- [x] **Task 4.6**: 實作「06. 情報・備忘 上滑資訊面板 (`ChekiInfoView.swift`)」
  - 移除卡片上方重複縮圖與右上角「完成」按鈕，所有欄位（日期、時間、規格、成員、備忘）點擊後可直接於面板內修正並即時寫入 SwiftData
  - 拍攝日期統一使用 `yyyy年M月d日 EEEE`（`yyyy年y月m日 {星期}`）格式呈現，支援展開內嵌月曆與時間滾輪直接調整
  - 升級 `VisionManager+OCR.swift`（全圖 + 上/下 ROI + 高反差雙語辨識 + 手寫數字與符號容錯），於匯入/拍攝及檢視時自動辨識拍立得封面手寫日期並填入拍攝日期
  - 相紙規格自動辨識後歸入三種具體規格之一（`Instax Mini` / `Instax Square` / `Instax Wide`，預設 `Instax Mini`），支援點擊直接切換
  - 備忘輸入預設保持空白（不自動塞入系統匯入文字）
  - 匯入 10 張真實手寫日期拍立得（`DSCF0073.JPG`, `DSCF0010.JPG`, `193422_DSCF1405.JPG` 等）至 iOS 原生系統相簿供匯入日期辨識測試
  - 裁切照片全面改為**原地修改原圖（In-place Edit，絕不新增重複照片）**，透過 `originalFrontImageData` / `originalBackImageData` 與 Apple Photos `PHContentEditingInput` + `PHContentEditingOutput` 完整保留原始未裁切底圖，並提供「復原為原始圖片（取消裁切）」一鍵還原功能
- [x] **Task 4.7**: 實作「07. 設定與 Pro 買斷 (`SettingsView.swift`)」
  - **Apple 原生系統設定風格（iOS 26+ HIG，5 大圓角卡片群組）**：比照 iOS「設定」App 之經典 Inset Grouped 規格，包含圓角卡片區塊、左側彩色背景 SF Symbol 圖示與右側原生控制項（開關、滑桿、選單）
  - **Pro 終身買斷卡片（頂部購買入口）**：漸層深藍紫尊爵橫幅（NT$120 / ¥600 終身買斷、4K 無限制、Mode B 雙角度去反光、去浮水印等權益說明與解鎖按鈕，為 Phase 5 商業化預留進入點與購買狀態回饋）
  - **第 1 組：相簿雙向同步與時間軸策略 (Photos Sync & Timeline)**：
    - 相簿雙向同步總開關（`autoSyncToPhotos`）
    - 正反面時間軸排序策略（「正面與背面相同時間（同一秒）」緊密相鄰 vs 「背面自動延後 1 秒」確保正面永遠在左側）
    - 同步刪除偏好（在 App 內刪除拍立得時，是否詢問一併自 iOS 原生照片圖庫中刪除）
    - 手寫日期覆寫 EXIF 拍攝時間開關（`overwriteExifDateWithOCR`）
  - **第 2 組：匯入與 OCR 手寫日期辨識偏好 (Import & Recognition)**：
    - 匯入時自動辨識日期開關（Toggle：開啟時批次匯入/拍照後背景自動執行 OCR 填入，關閉時節省電力與處理資源）
    - 手寫日期預設年份補全規則（若拍立得僅寫 `9/17` 或 `'24.9.17`，當年份缺失時預設以「相片匯入當年度」或拍攝年度補全）
  - **第 3 組：照片儲存格式偏好 (Storage & Export Format)**：
    - 儲存模式：保留原圖格式（固定原圖不轉換） vs 新建副檔（可自由選擇指定格式）
    - 支援格式切換：`原圖格式 (不轉換)` vs `HEIC (節省空間)` vs `JPEG (最佳相容性)` vs `無失真 PNG (典藏專用)`
  - **第 4 組：相機與影像處理偏好 (Scan & Image Processing)**：
    - 預設相紙規格（`Auto 智慧偵測` / `Instax Mini` / `Instax Square` / `Instax Wide`）
    - 自動邊界微調 (Inset / Outset) 滑桿與快速預設（`-2% 去陰影` / `0% 標準外框` / `+2% 完整留白`）
    - 反光對策模式（`Mode A 單張智慧抑制` / `Mode B 雙角度合成 (Pro 專屬)`）
  - **第 5 組：一般與關於 (General & About)**：
    - 外觀模式（跟隨系統 / 深色 / 淺色）
    - 重新顯示新手導引教學按鈕
    - 版本資訊與「恢復購買項目 (Restore Purchases)」按鈕

---



### 階段 5：商業化與進階功能 (Phase 5: StoreKit 2 & Polish)

- [x] **Task 5.1**: 封裝 `StoreKitManager.swift`（Non-Consumable NT$120 / ¥600 終身買斷商品、JWS 本機簽章驗證、`Transaction.currentEntitlements` 與 `Transaction.updates` 交易監聽、`AppStore.sync()` 恢復購買）
- [x] **Task 5.2**: 實作每日 1 張 4K 高畫質免費額度計數器（`UserDefaults` 儲存、跨日自動重置、`0/1 → 1/1` 已使用進度顯示、於系統分享面板實際點擊 `Save Images` / 完成分享時才消耗額度，且額度用完後自動將匯出圖片降為長邊 960px + JPEG 0.72 之 SNS 夠用畫質並加上右下角浮水印）
- [x] **Task 5.3**: 實作免費版與 Pro 版分級機制（免費版：原生相簿不裁切但可同步相簿分類與時間軸、只能在 App 內加上 `ChekiWatermarkOverlayView` 浮水印查看裁切後照片、分享或輸出時透過 `ChekiWatermarkRenderer` 加上浮水印；Pro 版：原生相簿非破壞性原地裁切、原畫質無損輸出、完全移除浮水印）
- [x] **Task 5.4**: 實作 Mode B 雙角度去反光合成管線（Pro 專屬功能：`VisionManager+AntiGlare.swift` 實作 Mode A 單張高光抑制與 Mode B 雙角度各自透視校正、`VNTranslationalImageRegistrationRequest` 亞像素平移對位、內部相片鏡面反光差異權重遮罩、高斯盒式羽化平滑與白邊/手寫簽名保護融合；整合至 `CameraScannerView` 兩段式防反光連拍與 `ChekiDetailView` 右上選單匯入第二角度照片去反光合成）

---



### 階段 6：端到端整合與發布準備 (Phase 6: QA & Release)

- [x] **Task 6.1**: 實機測試與效能調校（實機部署至 iPhone 12 mini `ジェ`；補齊 `CameraScannerView` 所有拍攝模式自動同步寫入 iOS 原生相簿 `Photos.app`；將 Mode B 雙角度去反光升級為「第 1 張拍完立即背景預處理 + 1440px 快速正面四角偵測 + 540px 配準代理 + 270×430 O(1) 滑動視窗權重遮罩 + Core Image GPU `CIBlendWithMask` 單次 4K 渲染 + 取景器追蹤每 6 幀節流」，消除 4K CPU 迴圈瓶頸）
- [x] **Task 6.2**: 支援深色/淺色模式、動態字級 (Dynamic Type) 與日文 (`ja`)／繁體中文 (`zh-Hant`) 雙語系切換（預設自動匹配 iOS 系統語系，並可於「設定 › 一般與關於 › 語言」即時切換繁中／日文）
  - 拍照/匯入後修改成員（`⋯` 選單、資訊欄、相簿長按選單）改為與批次工作台一致的「團體 ➔ 成員」多層選單，並含「新增成員…」（`MemberAssignmentMenuContent`；模型僅單一成員）

---



### 階段 6.5：實機體驗回饋與相冊／調色擴充待辦清單 (Phase 6.5: UX & Album Polish Todo List)

- [x] **Task 6.5.1 (區塊 1)**: 拍照/匯入後修改成員升級為「多層多選選單」（支援一張拍立得指派多位成員、點選成員時不會自動關閉選單、點擊旁邊 Lose Focus 才關閉）
- [x] **Task 6.5.2 (區塊 2)**: 相冊專輯長按選單與漢堡選單擴充（新增「攝影追加」與「從相冊讀入」，並於長按與漢堡選單兩邊追加「修改成員名（成員層級）」與「修改團體名（團體層級）」）
- [x] **Task 6.5.3 (區塊 3)**: 點開成員相冊時格狀顯示加上小圓角，並修正雙指縮放體驗（消除縮放閃黑畫面、主圖下方雙指縮放期間即時跟手縮放、雙指放開才確認切換欄數且過渡動畫更順暢緩慢）
- [x] **Task 6.5.4 (區塊 4)**: 成員相冊追加最後一格顯示 `+` 號（從 App 內挑選既有照片加入相冊，介面比照系統匯入但將 `コレクション` 改為 `相冊`，且「全部」支援過濾「未分類」與「選成員（雙層多選選單）」）
- [x] **Task 6.5.5 (區塊 5)**: 成員層級與團體層級漢堡選單重構（移除追加成員選項，改為「排序方法：名稱 / 客製（長按相冊卡片可拖動排序）」與「顯示方式：格狀 / 清單（左圖右名稱）」）
- [x] **Task 6.5.6 (區塊 6)**: 導覽列右上按鈕 UI 統一（團體層級、成員層級、全部展開顯示右上按鈕統一改為黑色系統白字風格，且專輯頁面右上的漢堡選單與 `+` 號整合為單一膠囊型按鈕）
- [x] **Task 6.5.7 (區塊 7)**: 單獨檢視拍立得時，下方工具列的修改按鈕統一改用白色（不再單獨使用黃色）
- [x] **Task 6.5.8 (區塊 8)**: 系統相簿調色同步更新与點選白色部分自動白平衡（點開照片或 App 重啟/喚醒時同步系統相簿調色修改；新增「點選白色部分校正白平衡」Core Image 色溫/色調自動校正並同步寫入系統相簿紀錄）
- [x] **Task 6.5.9 (區塊 9)**: 相冊內單張檢視時，左右滑動與底部膠卷修正為「僅顯示此相冊的內容與當前排序」
- [x] **Task 6.5.10 (區塊 10)**: 移除測試用的測試資料設定與入口（移除啟動自動注入假資料、系統相簿 10 張測試圖寫入、8 張批次測試組與設定內免費額度重置按鈕），僅保留 Pro 狀態切換
- [x] **Task 6.5.11 (區塊 11)**: 單張圖片檢視往下滑取消回到一覽時，相片跟隨手移動縮小，且放開時圖片平滑縮回一覽中原本位置（與系統相簿同功能，支援在單張檢視中左右滑動切換後縮回新照片對應格位）
- [x] **Task 6.5.12 (區塊 12)**: 全域中日文固定文字精簡優化（移除非必要括號 `(...)`／`（...）` 改以 `·` 分隔或省略、當圖示已表達新增／刪除／變更語意時省略「を追加／新增／から読み込む」等冗贅動詞、消除硬編碼換行 `\n` 保持單行精簡呈現）
- [x] **Task 6.5.13 (區塊 13)**: 全頁面頂部漢堡選單與小按鈕 UI 統一採用液態玻璃半透明元件（移除原本頂部深灰不透明圓鈕／膠囊底色，將圖庫首頁、相冊頁、團體與成員相冊內頁、單張全螢幕檢視、四點透視裁切、批次配對工作台與專業相機之頂部／底部小按鈕全面升級為與底部 TabBar 及搜尋頁一致的 iOS 26 `.glassEffect(.regular.interactive())` 液態玻璃設計）
- [x] **Task 6.5.14 (區塊 14)**: 備忘輸入時於鍵盤上方加入勾勾確認按鈕（`ToolbarItemGroup(placement: .keyboard)` 右側 `checkmark` 圓形確認鈕，點擊後立即儲存備忘並收合關閉鍵盤，同時支援捲動互動收合鍵盤）
- [x] **Task 6.5.15 (區塊 15)**: 共用 UI 元件重構與 4 項介面一致性修正（建立 `AlbumChrome.swift` 與 `MemberHierarchyMenuContent` 共用元件：將所有成員多選選單統一為與匯入工作台一致的單欄雙層階層式選單且點選不自動關閉；將所有拍照追加入口與長按選單統一收斂至共用 `AppIcons.cameraAddImage`（原生 SF Symbol `camera`）；將 `InAppAlbumPhotoPickerSheet` 頂部取消／確認按鈕改為 `xmark` / `checkmark` 符號消除日文擁擠；將 `AlbumsRootView` 與 `GroupMembersAlbumView` 右上導覽按鈕統一為共用 `AlbumNavTrailingToolbar` 液態玻璃膠囊）
- [x] **Task 6.5.16**: 原始拍攝日期排序，以及關閉相機後使用與讀入相同的配對工作台（每張快門獨立進入工作台，正背面、日期、成員邏輯與批次讀入一致；`originalCapturedAt` 只存在 App）

---



### 階段 6.6：UI／UX 一致性重整 (Phase 6.6: iOS 26 UI Consistency Pass)

*規範來源：`docs/UI_AGENT_GUIDELINES.md`（所有 UI 任務動手前必讀；偏差清單見該文件 §9，編號 A1～A14）*
*原則：遵循 Apple HIG／iOS 26 Liquid Glass，但不強制全透明——需要辨識狀態處使用語意色；跨畫面按鈕尺寸／位置一致；縮放手勢統一為「跟手縮放，放開才定位」。*

- [x] **Task 6.6.0**: 全面 UI 稽核並建立 UI 修正代理人規範文件（`docs/UI_AGENT_GUIDELINES.md`；並於 `AGENTS.md`、`.cursorrules`、`CLAUDE.md` 加入指標）
- [x] **Task 6.6.1**: 建立 `ChromeMetrics`（圓鈕／膠囊高度 44 pt、邊距、圖示字級）與共用 `ChromeCircleButton`、`ChromeCapsuleButton`、`CloseToolbarButton`（xmark）、`ConfirmToolbarButton`（checkmark）；將 4 套重複玻璃修飾器合併為 `Chrome.swift` 單一來源（對應 A1。呼叫端尺寸維持原值，iPhone 12 mini 上 `chrome.library.camera` 與 `chrome.library.filter` 皆為 36×36 pt、同一水平線）
- [x] **Task 6.6.2**: 全 App 工具列／chrome 的「取消／完成」文字改為 `xmark`／`checkmark` 圖示，消除日文過長導致標題不置中（對應 A2；alert／confirmationDialog 與「選擇套用」內容按鈕保留文字。iPhone 12 mini 日文：設定打勾鈕寬 ≤ 52 pt，新增成員 sheet 標題與導覽列中線誤差 ≤ 12 pt）
- [x] **Task 6.6.3**: 批次工作台 ↔ 單張預覽 ↔ 裁切編輯頁的頂部與底部 chrome 對齊：關閉鈕與底部圓鈕／膠囊改為 44 pt 液態玻璃，裁切頁底部改為同高玻璃膠囊（對應 A3、A4、A5。iPhone 12 mini frame：預覽關閉、裁切、旋轉 44×44，日期膠囊同高且 midY 誤差 ≤ 1 pt；裁切關閉 44×44、底部旋轉高 44）
- [x] **Task 6.6.4**: 相機畫面狀態色與頂部 chrome：閃光燈／補光燈開啟為黃色、九宮格與進階控制啟用狀態不再只靠透明度、頂部圖示統一 44 pt 玻璃（對應 A6。iPhone 12 mini：閃光燈、九宮格、關閉皆 44×44、同一水平線；關閉為白、自動為黃）
- [x] **Task 6.6.5**: 單張檢視返回鈕與底部工具列、選取模式底部列統一為 44 pt（移除橫向 30 pt 與 48 pt 例外）（對應 A7、A8。iPhone 12 mini：返回與更多、底部分享與刪除、選取列分享與刪除皆 44×44 且左右同一水平線）
- [x] **Task 6.6.6**: 建立 `ChekiMotion` 動畫 token 並取代各畫面散寫的 spring／snappy 參數、支援「減少動態效果」（對應 A11。`spring`／`snappy` 數字只留在 `ChekiMotion.swift`；減少動態效果時為 `.easeInOut(0.15)`。iPhone 12 mini 全部頁仍可開啟，右上圓鈕維持 36×36）
- [x] **Task 6.6.7**: 抽出 `GridPinchZoom`（以成員頁 `AlbumHeroDetailView.pinchZoomGesture` 為基準），「全部」頁改為跟手縮放、放開才定位，成員頁改由共用元件驅動（對應 A9。門檻單元測試 3 項通過。iPhone 12 mini：預設 3 欄，放大放開後為 1 欄）
- [x] **Task 6.6.8**: 「相冊」頁（團體／成員封面磚）新增雙指縮放並沿用 `GridPinchZoom`，欄數偏好以 `@AppStorage` 保存並與漢堡選單同步（對應 A10。欄數 1／2／3，預設 2，鍵 `albumCoverColumnCount`。iPhone 12 mini：選單設 2 欄後，放大放開為 1 欄，且沒有誤開相冊）
- [x] **Task 6.6.9 (驗收)**: 依規範文件 §11 逐項驗收（繁中／日文、淺色／深色、iPhone 12 mini／大螢幕、跨畫面按鈕無跳動），並更新 §9 全部標示完成（iPhone 12 mini 與 iPhone 17 Pro Max：日文淺色、繁中深色下右上圓鈕 36×36 且同一水平線。橫向未另拍截圖）
- [x] **後續修正**: 相冊「選擇」改為與全部頁相同的滑動多選（`ApplePhotosDragSelectOverlay`，格狀與清單皆用畫面座標命中）。並在 UI 準則 §6.1 寫明：多選必須沿用這個覆蓋層，不能只做點選（A12）

---

### 階段 6.7：系統相簿初始批次導入 (Phase 6.7: System Album Batch Import)

- [x] **Task 6.7.1**: 實作 `SystemAlbumExplorerService`（取得 iOS 系統資料夾與相簿階層樹狀結構、讀取相簿縮圖與原圖封包、重複 Asset 檢驗、同名正規化比對、以及關閉邊緣偵測時的長寬比規格推斷；6 項單元測試全數通過）
- [x] **Task 6.7.2**: 實作 `SystemAlbumSelectionSheet`（步驟 1：資料夾與相簿階層式挑選介面、三態資料夾全選／部分選取狀態機 `SystemAlbumSelectionState`、包含每本相簿／資料夾／全域獨立「邊緣偵測」開關與搜尋過濾；6 項單元測試全數通過）
- [x] **Task 6.7.3**: 實作 `StagingImportShelfView`（步驟 2：工作台團體與成員卡片展示、卡片內相片讀入進度狀態機 `StagingCardLoadPhase`、支援關閉邊緣偵測時保留原圖並執行長寬比判定與 OCR 之 `StagingAlbumPhotoProcessor`、以及批次圈選成員歸類團體與重新命名；5 項單元測試全數通過）
- [x] **Task 6.7.4**: 整合 `BatchPairingView` 供成員卡片點入深層編輯（步驟 3：建立 `StagingSlotDeckReducer` 純函式配對狀態機，支援點入讀入完成的成員卡片檢視所有照片預覽、拖放與雙擊外框手動配對背面、拆開／對調、剔除雜圖與調整規格／日期並回寫至成員卡片；13 項單元測試全數通過）
- [x] **Task 6.7.5**: 實作 `AlbumImportCommitEngine`（步驟 4：最終確認正式匯入，自動合併既有同名團體與成員並將未分類同名成員晉升歸入團體、略過已匯入的重複相片 Asset ID、寫入 SwiftData 並顯示雙語結果摘要；5 項單元測試全數通過）
- [x] **Task 6.7.6**: 掛載全處進入點（實作 `SystemAlbumBatchImportFlowSheet` 與 `SystemAlbumBatchImportFlowState` 總流程狀態機，並串接 Onboarding 第 3 頁完成後引導提示、相簿庫空狀態按鈕、相冊頁漢堡選單／空狀態與設定頁常駐匯入入口；4 項流程狀態機測試與 Phase 6.7 全數 39 項單元測試通過）
- [x] **Task 6.7.7**: 系統相簿批次導入體驗優化（1. 資料夾預設全收合；2. 掃描加速：僅讀取首圖與相簿名稱，不在探索階段枚舉數千張 Asset，並在載入畫面提供取消中斷機制；3. 延遲解析 Asset ID 至工作台階段；4. 工作台相片卡片右上角提供 ✕ 快速排除、支援多選批次排除、全選/取消全選、放大預覽一鍵排除、以及相冊卡片排除；全量 120+ 項單元測試通過並成功安裝至 iPad 實機）
- [x] **Task 6.8**: UI/UX 統一與邊界微調滑桿即時預覽（1. 放大單張預覽底部「規格與日期」簡化為圓形日曆 icon，外觀與尺寸對齊 44 pt 玻璃圓鈕；2. 邊界微調全域預設保留於 SettingsView，單張照片與 ChekiItem 支援個別設定專屬獨立微調程度；3. 雙裁切編輯器 UI 全面統一為浮動液態玻璃風格，移除 ChekiDetailView 底部平鋪深黑條與扁平按鈕；4. 點選「邊界微調」後畫布平滑漸變切換為裁切後透視校正之即時畫面，底部出現 -3.0%~+3.0% 玻璃滑桿微調與最右側 ✓ 確認鈕；新增 BorderInsetAdjustmentTests 驗證個別微調持久化與幾何可逆性，全量單元測試通過）

---

### 階段 7：多裝置 iCloud 同步與最近刪除相冊 (Phase 7: Multi-Device iCloud Sync & Recently Deleted)

*詳細架構規格與訪談結論詳見：`docs/ICLOUD_SYNC_ROADMAP.md`*

#### 階段 7.1：資料模型與 CloudKit 相容性重構
- [x] **Task 7.1.1**: 重構 `ChekiItem`、`IdolGroup`、`IdolMember`、`ChekiMemo` 屬性宣告，全量補齊屬性預設值與相容性檢查，新增 `cloudIdentifier`、`backCloudIdentifier`、`deletedAt`、`lastModifiedAt`、`thumbnailData` 欄位與 30 天軟刪除管理方法（13 項單元測試全數通過）。
- [x] **Task 7.1.2**: 實作 `PHCloudIdentifier` 轉換工具與相片跨裝置尋址模組 (`PhotoCloudIdentifierMapper.swift`)，包含批次雙向查表、空白防禦與 `MockPhotoCloudIdentifierMapper` 測試實作（4 項單元測試全數通過）。

#### 階段 7.2：雙模式 ModelContainer 與動態切換引擎
- [x] **Task 7.2.1**: 封裝 `CloudKitSyncManager.swift`，管理 iCloud 帳號狀態監測 (`CKContainer.accountStatus`)、純 Swift Concurrency 監聽、同步狀態機（閒置/同步中/成功/錯誤）與最後同步時間戳記（3 項單元測試全數通過）。
- [x] **Task 7.2.2**: 升級 `ModelContainerProvider.swift`，支援根據 Pro 資格與使用者開關動態切換本機 Store (`.none`) 與 CloudKit Store (`.automatic`)、失敗優雅降級保護，並實作既有本機 SQLite 資料自動遷移合併至 CloudKit 容器（2 項單元測試全數通過）。
- [x] **Task 7.2.3**: 支援 iPadOS 17.7 與 iOS 17.0+ 部署相容（調整 Deployment Target 至 17.0，為 `ContentView` 與 `LibraryView` 引入 `#available(iOS 18.0, *)` 雙版本條件分支，全量單元測試 73 項全數通過）。

#### 階段 7.3：雙軌圖片管理與隨選快取管線
- [x] **Task 7.3.1**: 實作 `ChekiImageCacheManager.swift`（支援輕量縮圖生成、本機快取目錄存儲、LRU 空間管理與一鍵清除暫存快取；6 項單元測試全數通過，累計 79 項單元測試通過）。
- [x] **Task 7.3.2**: 實作 `ChekiCloudAssetService.swift`（負責 CloudKit Asset 背景隨選下載；若本機啟用「相簿同步」但系統相簿未啟用 iCloud 照片時，於圖檔下載後自動寫入該裝置系統相簿；7 項單元測試全數通過，累計 86 項單元測試通過）。
- [x] **Task 7.3.3**: 整合 `ChekiDetailView` 與相片加載元件，優先尋址本機系統相簿，Fallback 走 CloudKit 隨選快取，載入期間顯示平滑過渡動畫（全量單元測試 86 項全數通過）。

#### 階段 7.4：嚴格鏡像刪除、30 天「最近刪除」相冊與復原機制
- [x] **Task 7.4.1**: 在 `ChekiItem` 引入 `deletedAt: Date?` 軟刪除欄位與 Predicate，實作 `ChekiTrashManager` 30 天自動過期硬刪除管線、App 啟動/喚醒自動清除、快取清理與圖庫軟刪除過濾（9 項單元測試全數通過，累計 95 項單元測試通過）。
- [x] **Task 7.4.2**: 實作 App 內「最近刪除」相冊 UI（`RecentlyDeletedView.swift`，比照 Apple 相簿工具相冊，支援剩餘天數倒數「還有 29 天」、單張復原/永久刪除、選取模式滑動多選、批次復原與批次立即永久刪除，4 項單元測試全數通過，累計 99 項單元測試通過）。
- [x] **Task 7.4.3**: 實作雲端遠端刪除監聽器（`ChekiMirrorDeletionManager.swift`，當遠端刪除且本機開啟「同步刪除系統相簿」時非同步刪除對應的 `PHAsset`；若遠端復原亦自動還原至系統相簿，5 項單元測試全數通過，累計 104 項單元測試通過）。
- [x] **Task 7.4.4**: 撰寫多裝置並行修改、軟刪除同步與復原合併之單元測試（包含雙向編輯、離線更新與 LWW 合併，7 項單元測試全數通過，Phase 7 累計 111 項單元測試全數通過）。

#### 階段 7.5：UI 介面與設定控制面板
- [x] **Task 7.5.1**: 在 `SettingsView` 新增「iCloud 多裝置同步」獨立圓角卡片群組（帳號狀態指示燈、Pro 狀態與解鎖引導、同步 Toggle、最後同步相對時間、手動立即同步按鈕、快取大小與清除暫存快取二次確認對話框，5 項單元測試全數通過，累計 116 項單元測試通過）。
- [x] **Task 7.5.2**: 多語系字串補齊（繁體中文與日文，含 `InfoPlist.xcstrings`、核心服務錯誤訊息及剩餘介面文案，並通過 `MultiDeviceAndLocalizationTests` 驗證）與 iPad / 多裝置佈局適配（`ChekiDetailLayout`、`ChekiDetailView` Popover 分享錨點、`BatchPairingLayout` 響應式欄數、`StagingImportShelfView` 4 欄網格、`OnboardingView` 520pt 置中與 `LibraryView` 巢狀篩選選單防 iPad Popover 溢位）。

#### 階段 7.6：端到端整合驗證與實機多裝置驗收
- [x] **Task 7.6.1**: 單元測試與回歸測試驗證（模型架構、遷移邏輯、快取機制、CloudIdentifier 映射與多裝置在地化；`iPhone 18 Pro` 與 `iPad Pro 13-inch (M5)` 雙模擬器 `ChekiLensTests` 均 161/161 全數通過，UI 核心回歸於 iPhone 5/5、iPad 4/4 通過並完成 §10 UI 規範稽核）。
- [x] **Task 7.6.2**: 模擬器與多設備真實 CloudKit 測試環境聯調驗收（完成 Optional 關聯修正、`UIBackgroundModes = remote-notification`、`ChekiLensApp.init()` 監聽初始化時序與 `NSPersistentCloudKitContainer` Mirroring 真實事件同步狀態；驗證 `Debug-iphoneos` 簽章與 `iCloud.wangtc07.ChekiLens` / `aps-environment` 權限，並成功安裝與啟動至 `iPhone 12 mini` [iOS 26.6.2] 與 `iPad 6th gen` [iPadOS 17.7.11] 雙實機）。

---

### 階段 8：社群模型優化與隱私共享計畫 (Phase 8: Community Model Optimization & Privacy Telemetry)

*詳細端到端 Mermaid 流程圖與序列圖詳見：`docs/COMMUNITY_MODEL_PIPELINE.md`*

#### 🏗️ 端側去識別化上傳、全自動訓練與 OTA 熱更新流程圖

```
[階段 1：iOS 裝置端隱私去識別化與佇列回傳]
用戶手動微調四角並儲存 (ChekiDetailView / BatchPairingView)
      │
      ├─ 未開啟共享 ──► 僅儲存本機裁切，結束
      │
      └─ 已開啟共享（或購買 NT$60 / ¥300 半價 Pro 永久鎖定）
            │
            ▼
      [QuadCornerGeometry 順時針凸包與面積佔比檢驗]
            │
            ▼
      [ChekiPrivacyMaskService 端側四重去識別化]
        ├─ 1. 長邊等比例降採樣至 640px
        ├─ 2. 遮蔽四邊形中央 76% 肖像與簽名區（僅留外圍 12% 相紙白邊與桌面背景）
        ├─ 3. VNDetectFaceRectanglesRequest 偵測背景殘留人臉並塗黑
        └─ 4. 重新編碼純淨 JPEG（抹除 GPS / TIFF / 拍攝時間與設備 EXIF）
            │
            ▼
      [ChekiAlignmentTelemetryService 離線佇列持久化與背景批次上傳]
            │
            ▼
[階段 2：GitHub Actions 自動化訓練與守門管線 (Mode C / macos-14)]
      │
      ▼
[scripts/ingest_community_annotations.py 批次驗收]
  ├─ 二次幾何凸包檢驗 + sampleId 冪等去重
  └─ 合併寫入 TestData/cheki_annotations.jsonl 與 TestData/images
      │
      ▼
[累積新增樣本達標 ──► 啟動訓練與編譯]
  ├─ 1. scripts/data_augmentation.py 擴充訓練與驗證集
  ├─ 2. scripts/train_yolo_pose.py 微調 YOLO11n-Pose 匯出 ChekiPoseNet.mlpackage
  └─ 3. xcrun coremlcompiler compile 預編譯為 ChekiPoseNet.mlmodelc
      │
      ▼
[evaluate_golden_gate 黃金測試集守門員]
  ├─ 平均角點誤差退步 或 <95% 樣本小於 8.0px ──► 中止發布，保留上一版模型
  └─ 精準度優於現有基準 ──► 打包 ChekiPoseNet.mlmodelc.zip + 計算 SHA256 產出 ota_manifest.json
                                │
                                ▼
                  [自動發布至 GitHub Release (model-latest)]
                                │
                                ▼
[階段 3：iOS 端免更新 App 之 OTA 模型熱更新與推理]
      │
      ▼
[ChekiOTAModelStore.applyRemoteManifestIfNeeded]
  ├─ 1. 比對遠端 version（相同則直接略過下載）
  ├─ 2. 背景下載壓縮包並以 CryptoKit.SHA256 驗證完整性（不符則拒絕安裝）
  └─ 3. 原子替換 Application Support/ChekiModels/ChekiPoseNet.mlmodelc
      │
      ▼
[VisionManager.resolvePoseModelURL 優先載入熱更新模型（異常時自動退回 Bundle 內建模型）]
      │
      ▼
[階段 4：Coarse-to-Fine 第二階段原圖 4K 局部邊緣吸附 (VisionManager.snapQuadToFullResEdges)]
  ├─ 1. 避開圓角於四邊 14%~86% 區段採樣 15 組法向量剖面
  ├─ 2. 自適應平台對比度 + 1D Sobel 階躍搜尋 + 3 點拋物線亞像素內插
  ├─ 3. 向相紙白邊內側微收緊 1.5px（消除鏡頭模糊過渡帶造成的背景外露縫隙）
  └─ 4. RANSAC 剔除跨邊塗鴉/手指遮擋離群點 + PCA 正交直線擬合求四線交點
```

- [x] **Task 8.1**: 實作端側隱私去識別化與幾何檢驗引擎 (`ChekiPrivacyMaskService.swift`) 與單元測試（`QuadCornerGeometry` 四角凸多邊形與長寬比邊界檢驗、640px 降採樣、內部 76% 肖像與簽名區遮蔽並保留外圍 12% 邊框、Vision 人臉遮罩、EXIF/GPS 抹除與 4 項單元測試通過）。
- [x] **Task 8.2**: 實作四角調整回傳與本機佇列服務 (`ChekiAlignmentTelemetryService.swift`) 與 OTA 模型熱更新載入介面（背景上傳佇列、JSONL 格式相容封包與 `VisionManager+Fallback.swift` 優先載入 `Application Support/ChekiModels/` 動態編譯模型；3 項單元測試全數通過）。
- [x] **Task 8.3**: 擴充 `StoreKitManager.swift` 與社群貢獻半價 Pro 授權鎖定狀態機 (`CommunityContributionPolicy.swift`)（支援 `com.chekilens.pro.contributor` 半價買斷商品、UserDefaults 永久鎖定共享開關不可關閉、Restore Purchases 自動還原綁定狀態与 4 項單元測試通過）。
- [x] **Task 8.4**: 實作 `SettingsView`「社群模型優化與半價 Pro」設定區塊、端側去識別化即時預覽 Sheet 與裁切儲存觸發掛載（整合 `ChekiDetailView` 與 `BatchPairingView` 四角儲存回傳、中日雙語字串與 `UI_AGENT_GUIDELINES` 稽核通過）。
- [x] **Task 8.5**: 撰寫後端共享樣本清洗匯入與 YOLO11-Pose 增量微調腳本 (`scripts/ingest_community_annotations.py`)、GitHub Actions 全自動排程訓練與 OTA 發布 Workflow (`.github/workflows/community_model_retrain.yml`) 與 `ChekiOTAModelStore` 遠端 Manifest SHA256 校驗熱更新（`--self-test` 與全量 12 項 Phase 8 單元測試通過）。
- [x] **Task 8.6**: 實作第二階段 Coarse-to-Fine 原圖局部亞像素邊緣吸附 (`VisionManager.snapQuadToFullResEdges`) 與 YOLO11-Pose 4 關鍵點解碼整合（消除 640px/1280px 降採樣裁切縫隙、支援中亮度桌面與跨邊塗鴉 RANSAC 防護；新增 `FullResEdgeSnapperTests` 3 項單元測試全數通過）。

---

- [ ] **Task 6.3**: 建立 App 圖示、啟動畫面與 App Store 截圖產生流程（暫排在 Phase 6.7 之後）