import SwiftUI
import SwiftData
import UIKit

// MARK: - ChekiInfoView (Task 4.6: 06. 情報・備忘 上滑資訊面板)

/// 拍立得資訊與備忘面板
/// - 不顯示重複縮圖（背後主檢視器已呈現拍立得）
/// - 內部資訊（日期、時間、規格、成員、備忘）點擊後可直接修正並即時寫入 SwiftData，無須右上角「完成」按鈕
/// - 日期格式固定為 `yyyy年M月d日 EEEE`（例如 `2025年11月3日 星期一`）
/// - 規格自動歸入三種具體規格之一（`Instax Mini` / `Instax Square` / `Instax Wide`，預設 `Instax Mini`）
/// - 備忘輸入時預設為空白，不自動帶入系統匯入文字
struct ChekiInfoView: View {
    let item: ChekiItem

    @Environment(\.modelContext) private var modelContext
    @Query(sort: \IdolMember.sortOrder, order: .forward) private var idolMembers: [IdolMember]

    @State private var showingQuickCreateMember: Bool = false
    @State private var isEditingDate: Bool = false
    @State private var isEditingTime: Bool = false
    @State private var memoText: String = ""
    @State private var isRecognizingCoverDate: Bool = false
    @State private var dateSyncTask: Task<Void, Never>? = nil
    @FocusState private var isMemoFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // MARK: 1. 拍攝資訊（點擊各列可直接修正）
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L10n.tr("拍攝資訊", "撮影情報"))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 16)

                        VStack(spacing: 0) {
                            // 日期（點擊展開/收合內嵌月曆直接修正，格式：yyyy年M月d日 {星期}）
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                withAnimation(ChekiMotion.toggle) {
                                    isEditingDate.toggle()
                                    if isEditingDate {
                                        isEditingTime = false
                                        isMemoFocused = false
                                    }
                                }
                            } label: {
                                HStack(spacing: 8) {
                                    Text(L10n.tr("日期", "日付"))
                                        .foregroundStyle(.primary)

                                    Spacer()

                                    if isRecognizingCoverDate {
                                        ProgressView()
                                            .controlSize(.small)
                                    }

                                    Text(ChekiItem.formatFullDateWithWeekday(item.displayDate))
                                        .foregroundStyle(isEditingDate ? Color.accentColor : .secondary)
                                        .fontWeight(isEditingDate ? .semibold : .regular)
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 13)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if isEditingDate {
                                Divider().padding(.leading, 16)
                                DatePicker(
                                    L10n.tr("選擇拍攝日期", "撮影日を選択"),
                                    selection: dateSelectionBinding,
                                    displayedComponents: [.date]
                                )
                                .datePickerStyle(.graphical)
                                .environment(\.locale, L10n.formattingLocale)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 4)
                            }

                            Divider().padding(.leading, 16)

                            // 時間（點擊展開/收合時間滾輪直接修正）
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                withAnimation(ChekiMotion.toggle) {
                                    isEditingTime.toggle()
                                    if isEditingTime {
                                        isEditingDate = false
                                        isMemoFocused = false
                                    }
                                }
                            } label: {
                                HStack(spacing: 8) {
                                    Text(L10n.tr("時間", "時刻"))
                                        .foregroundStyle(.primary)

                                    Spacer()

                                    Text(ChekiDetailView.datePillTimeString(from: item.displayDate))
                                        .foregroundStyle(isEditingTime ? Color.accentColor : .secondary)
                                        .fontWeight(isEditingTime ? .semibold : .regular)
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 13)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if isEditingTime {
                                Divider().padding(.leading, 16)
                                DatePicker(
                                    L10n.tr("選擇拍攝時間", "撮影時刻を選択"),
                                    selection: timeSelectionBinding,
                                    displayedComponents: [.hourAndMinute]
                                )
                                .datePickerStyle(.wheel)
                                .labelsHidden()
                                .frame(maxWidth: .infinity)
                                .frame(height: 148)
                                .clipped()
                            }

                            Divider().padding(.leading, 16)

                            // 規格（自動辨識後填入三種其中一種，點擊可直接切換 Instax Mini / Square / Wide）
                            HStack {
                                Text(L10n.tr("規格", "フィルム規格"))
                                    .foregroundStyle(.primary)

                                Spacer()

                                Menu {
                                    ForEach(FilmFormat.concreteFormats, id: \.self) { format in
                                        Button {
                                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                            item.filmFormat = format
                                            item.detectedAspectRatio = format.aspectRatio
                                            try? modelContext.save()
                                        } label: {
                                            HStack {
                                                Text(format.detailDisplayName)
                                                if item.filmFormat.concreteFormat == format {
                                                    Image(systemName: "checkmark")
                                                }
                                            }
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        Text(item.filmFormat.concreteDisplayName)
                                            .foregroundStyle(.secondary)
                                        Image(systemName: "chevron.up.chevron.down")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(.tertiary)
                                    }
                                    .contentShape(Rectangle())
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 13)

                            Divider().padding(.leading, 16)

                            // 成員（與導入時一致的單欄階層多選 Menu：團體 ➔ 成員，點選成員不自動關閉）
                            let assignedMembers = item.assignedMembers(from: idolMembers)
                            HStack(spacing: 8) {
                                Text(L10n.tr("成員", "メンバー"))
                                    .foregroundStyle(.primary)

                                Spacer()

                                Menu {
                                    MemberAssignmentMenuContent(item: item) {
                                        showingQuickCreateMember = true
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        Text(item.assignedMembersDisplayString(from: idolMembers, includeGroupForSingle: true))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                        Image(systemName: "chevron.up.chevron.down")
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(.tertiary)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .menuActionDismissBehavior(.disabled)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 13)

                            if !assignedMembers.isEmpty {
                                Divider().padding(.leading, 16)

                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 6) {
                                        ForEach(assignedMembers) { member in
                                            HStack(spacing: 4) {
                                                Text(member.albumTitle)
                                                    .font(.caption.weight(.medium))
                                                    .foregroundStyle(.primary)
                                                Button {
                                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                                    item.toggleAssignedMember(member, allMembers: idolMembers)
                                                    try? modelContext.save()
                                                    Task { @MainActor in
                                                        await PhotoLibraryManager.shared.syncItemsToSystemPhotoLibrary([item], modelContext: modelContext, onlyAlbumAndDateIfAlreadySynced: true)
                                                    }
                                                } label: {
                                                    Image(systemName: "xmark.circle.fill")
                                                        .font(.system(size: 13))
                                                        .foregroundStyle(.secondary)
                                                }
                                                .buttonStyle(.plain)
                                            }
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 5)
                                            .background(Color(.tertiarySystemFill), in: Capsule())
                                        }

                                        Menu {
                                            MemberAssignmentMenuContent(item: item) {
                                                showingQuickCreateMember = true
                                            }
                                        } label: {
                                            HStack(spacing: 3) {
                                                Image(systemName: "plus")
                                                    .font(.system(size: 10, weight: .bold))
                                                Text(L10n.tr("成員", "メンバー"))
                                                    .font(.caption.weight(.medium))
                                            }
                                            .foregroundStyle(.secondary)
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 5)
                                            .background(Color(.tertiarySystemFill), in: Capsule())
                                        }
                                        .menuActionDismissBehavior(.disabled)
                                    }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 10)
                                }
                            }
                        }
                        .background(
                            Color(.secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                        )
                    }

                    // MARK: 2. 備忘（預設空白，點擊直接輸入並即時儲存）
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L10n.tr("備忘", "メモ"))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 16)

                        TextField(L10n.tr("輸入備忘…", "メモを入力…"), text: $memoText, axis: .vertical)
                            .lineLimit(3...8)
                            .focused($isMemoFocused)
                            .onChange(of: memoText) { _, newValue in
                                saveMemoTextImmediately(newValue)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .background(
                                Color(.secondarySystemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
            .background(Color(.systemGroupedBackground))
            .scrollDismissesKeyboard(.interactively)

            if isMemoFocused {
                HStack {
                    Spacer()

                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        saveMemoTextImmediately(memoText)
                        isMemoFocused = false
                        UIApplication.shared.connectedScenes
                            .compactMap { $0 as? UIWindowScene }
                            .flatMap(\.windows)
                            .forEach { $0.endEditing(true) }
                    } label: {
                        Image(systemName: "checkmark")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 38, height: 38)
                            .background(Color.accentColor, in: Circle())
                            .shadow(color: .black.opacity(0.15), radius: 5, x: 0, y: 2)
                    }
                    .accessibilityLabel(L10n.tr("確認", "確定"))
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 10)
                .background(Color(.systemGroupedBackground))
            }
        }
        .sheet(isPresented: $showingQuickCreateMember) {
            QuickCreateIdolSheet()
        }
        .onChange(of: idolMembers.count) { oldCount, newCount in
            if newCount > oldCount, let newest = idolMembers.last {
                var current = item.assignedMembers(from: idolMembers)
                if !current.contains(where: { $0.id == newest.id }) {
                    current.append(newest)
                    item.setAssignedMembers(current)
                    try? modelContext.save()
                }
            }
        }
        .navigationTitle(L10n.tr("資訊", "情報"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            normalizeLegacyFieldsIfNeeded()
            memoText = sanitizedMemoText(from: item.memo?.noteText)
        }
        .task(id: item.id) {
            await autoRecognizeCoverDateIfNeeded()
            await PhotoLibraryManager.shared.syncItemDateToPhotoLibraryIfNeeded(item, modelContext: modelContext)
        }
        .onDisappear {
            flushPendingPhotoLibraryDateSync()
        }
        .applyAppAppearanceAndLocale()
    }

    // MARK: - Bindings & Persistence Helpers

    /// 日期選擇器 Binding：修改年、月、日，保留原有的時、分、秒，並即時寫入 SwiftData 與同步系統相簿時間軸
    private var dateSelectionBinding: Binding<Date> {
        Binding(
            get: { item.displayDate },
            set: { newDate in
                let merged = ChekiItem.mergeRecognizedDate(newDate, into: item.displayDate)
                item.lockJudgedDate(merged)
                try? modelContext.save()
                schedulePhotoLibraryDateSync()
            }
        )
    }

    /// 時間選擇器 Binding：修改時、分，保留原有的年、月、日，並即時寫入 SwiftData 與同步系統相簿時間軸
    private var timeSelectionBinding: Binding<Date> {
        Binding(
            get: { item.displayDate },
            set: { newTime in
                let cal = Calendar.current
                let dateComps = cal.dateComponents([.year, .month, .day], from: item.displayDate)
                let timeComps = cal.dateComponents([.hour, .minute, .second], from: newTime)
                var mergedComps = DateComponents()
                mergedComps.year = dateComps.year
                mergedComps.month = dateComps.month
                mergedComps.day = dateComps.day
                mergedComps.hour = timeComps.hour
                mergedComps.minute = timeComps.minute
                mergedComps.second = timeComps.second ?? 0
                if let updated = cal.date(from: mergedComps) {
                    item.lockJudgedDate(updated)
                    try? modelContext.save()
                    schedulePhotoLibraryDateSync()
                }
            }
        )
    }

    /// 排程防抖同步拍攝時間至系統相簿（避免滾輪滑動過程中連續頻繁觸發 Photos API）
    private func schedulePhotoLibraryDateSync() {
        dateSyncTask?.cancel()
        dateSyncTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled else { return }
            await PhotoLibraryManager.shared.syncItemDateToPhotoLibrary(item, modelContext: modelContext)
        }
    }

    /// 面板關閉時立即刷新並執行尚未完成的相簿同步
    private func flushPendingPhotoLibraryDateSync() {
        if dateSyncTask != nil {
            dateSyncTask?.cancel()
            dateSyncTask = nil
            Task { @MainActor in
                await PhotoLibraryManager.shared.syncItemDateToPhotoLibrary(item, modelContext: modelContext)
            }
        }
    }

    /// 清除舊版自動塞入的系統匯入文字（「透過批次配對工作台…」），並確保規格落入三種具體規格之一
    private func normalizeLegacyFieldsIfNeeded() {
        var didMutate = false

        // 1. 若舊資料為 `.auto`（自動識別），自動正規化為具體規格（預設 Instax Mini）
        if item.filmFormat == .auto {
            var imgSize: CGSize? = nil
            if let data = item.frontImageData, let img = UIImage(data: data) {
                imgSize = img.size
            }
            let concrete = FilmFormat.resolvedConcreteFormat(
                preferred: .auto,
                specName: nil,
                outputSize: imgSize
            )
            item.filmFormat = concrete
            item.detectedAspectRatio = concrete.aspectRatio
            didMutate = true
        }

        // 2. 若舊資料帶有系統自動產生的匯入說明文字，自動清空讓備忘保持空白
        if let memo = item.memo {
            if let rawNote = memo.noteText, Self.isSystemGeneratedNote(rawNote) {
                memo.noteText = nil
                didMutate = true
            }
            if memo.eventName == "批次配對匯入" {
                memo.eventName = nil
                didMutate = true
            }
            memo.hashtags.removeAll {
                $0 == "#雙面配對" || $0 == "#批次匯入" || $0 == "#單面匯入"
            }
        }

        if didMutate {
            try? modelContext.save()
        }
    }

    private func sanitizedMemoText(from note: String?) -> String {
        guard let note, !Self.isSystemGeneratedNote(note) else { return "" }
        return note
    }

    private static func isSystemGeneratedNote(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.hasPrefix("透過批次配對工作台") || trimmed.hasPrefix("透過批次工作台")
    }

    private func saveMemoTextImmediately(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let memo = item.memo {
            memo.noteText = trimmed.isEmpty ? nil : text
            memo.updatedAt = Date()
        } else if !trimmed.isEmpty {
            let newMemo = ChekiMemo(
                eventName: nil,
                noteText: text,
                hashtags: [],
                chekiItem: item
            )
            item.memo = newMemo
            modelContext.insert(newMemo)
        }
        try? modelContext.save()
    }

    /// 若該拍立得尚未有手寫日期紀錄，自動從拍立得封面辨識手寫日期並填入拍攝日期
    @MainActor
    private func autoRecognizeCoverDateIfNeeded() async {
        guard item.ocrDate == nil, !item.isJudgedDateManuallySet else { return }
        guard let data = item.frontImageData ?? item.originalFrontImageData,
              let uiImage = UIImage(data: data)?.normalizedImage,
              let cgImage = uiImage.cgImage else { return }

        isRecognizingCoverDate = true
        defer { isRecognizingCoverDate = false }

        let visionManager = VisionManager()
        if let ocrResult = await visionManager.recognizeDate(from: cgImage) {
            item.applyAutomaticJudgedDate(ocrResult.date, preservingTimeFrom: item.appOriginalCaptureDate)
            try? modelContext.save()
            await PhotoLibraryManager.shared.syncItemDateToPhotoLibrary(item, modelContext: modelContext)
        } else if let origData = item.originalFrontImageData,
                  origData != data,
                  let origUI = UIImage(data: origData)?.normalizedImage,
                  let origCG = origUI.cgImage,
                  let fallbackResult = await visionManager.recognizeDate(from: origCG) {
            item.applyAutomaticJudgedDate(fallbackResult.date, preservingTimeFrom: item.appOriginalCaptureDate)
            try? modelContext.save()
            await PhotoLibraryManager.shared.syncItemDateToPhotoLibrary(item, modelContext: modelContext)
        }
    }
}

