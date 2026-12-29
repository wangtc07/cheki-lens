import Foundation
import UIKit

/// 系統相簿同步時，判斷該重用既有 `PHAsset` 或新建一張。
/// 跨裝置 CloudKit 會把另一台的 `PHAsset.localIdentifier` 同步過來；那些 ID 在本機無效，不能當成「尚未寫入」而再存一次。
nonisolated enum PhotoLibrarySyncMatcher {

    /// 與刪除回退相同：拍攝時間軸容許 ±2.5 秒
    static let dateTolerance: TimeInterval = 2.5
    /// 8×8 average hash 的 Hamming 距離上限；超過就不視為同一張
    static let maxHammingDistance = 12
    /// 從相簿移出多餘副本時用更嚴的門檻，拿不準就不拿掉
    static let duplicateExtraMaxHammingDistance = 6

    struct Candidate: Equatable, Sendable {
        var localIdentifier: String
        var creationDate: Date?
        var pixelWidth: Int
        var pixelHeight: Int
        var visualHash: UInt64?
        var isInTargetAlbum: Bool
    }

    enum Resolution: Equatable, Sendable {
        case reuse(String)
        case create
        /// 重綁既有資產時找不到把握的對應，維持現況、不新建
        case unresolved
    }

    /// 決定同步一張圖時要重用哪一個本機資產。
    /// - Parameters:
    ///   - localIdentifierExists: 目前記錄的 local ID 是否仍能在本機相簿抓到
    ///   - cloudMappedLocalIdentifier: `PHCloudIdentifier` 對回的本機 ID
    ///   - allowCreate: `false` 時只重綁、找不到就 `.unresolved`（啟動重綁用）
    static func resolve(
        localIdentifier: String?,
        localIdentifierExists: Bool,
        cloudMappedLocalIdentifier: String?,
        cloudMappedExists: Bool,
        candidates: [Candidate],
        claimedIdentifiers: Set<String>,
        targetDate: Date,
        targetPixelWidth: Int?,
        targetPixelHeight: Int?,
        targetVisualHash: UInt64?,
        allowCreate: Bool
    ) -> Resolution {
        if let localIdentifier, !localIdentifier.isEmpty, localIdentifierExists {
            return .reuse(localIdentifier)
        }

        if let cloudMappedLocalIdentifier,
           !cloudMappedLocalIdentifier.isEmpty,
           cloudMappedExists,
           !claimedIdentifiers.contains(cloudMappedLocalIdentifier) {
            return .reuse(cloudMappedLocalIdentifier)
        }

        if let matched = bestVisualOrUniqueMatch(
            candidates: candidates,
            claimedIdentifiers: claimedIdentifiers,
            targetDate: targetDate,
            targetPixelWidth: targetPixelWidth,
            targetPixelHeight: targetPixelHeight,
            targetVisualHash: targetVisualHash
        ) {
            return .reuse(matched)
        }

        return allowCreate ? .create : .unresolved
    }

    /// 同一成員相簿裡、與 keeper 幾乎相同的多餘副本。拿不準（缺 hash）就不列入。
    static func duplicateExtraIdentifiers(
        keeper: Candidate,
        candidates: [Candidate],
        claimedIdentifiers: Set<String>
    ) -> [String] {
        guard keeper.isInTargetAlbum, let keeperHash = keeper.visualHash else { return [] }

        return candidates.compactMap { candidate in
            guard candidate.localIdentifier != keeper.localIdentifier else { return nil }
            guard candidate.isInTargetAlbum else { return nil }
            guard !claimedIdentifiers.contains(candidate.localIdentifier) else { return nil }
            guard dimensionsMatch(
                candidate,
                targetPixelWidth: keeper.pixelWidth,
                targetPixelHeight: keeper.pixelHeight
            ) else { return nil }
            guard datesMatch(candidate.creationDate, targetDate: keeper.creationDate ?? Date.distantPast) else {
                return nil
            }
            guard let hash = candidate.visualHash,
                  hammingDistance(keeperHash, hash) <= duplicateExtraMaxHammingDistance else {
                return nil
            }
            return candidate.localIdentifier
        }
    }

    static func bestVisualOrUniqueMatch(
        candidates: [Candidate],
        claimedIdentifiers: Set<String>,
        targetDate: Date,
        targetPixelWidth: Int?,
        targetPixelHeight: Int?,
        targetVisualHash: UInt64?
    ) -> String? {
        let eligible = candidates.filter { candidate in
            guard !candidate.localIdentifier.isEmpty else { return false }
            guard !claimedIdentifiers.contains(candidate.localIdentifier) else { return false }
            guard datesMatch(candidate.creationDate, targetDate: targetDate) else { return false }
            return dimensionsMatch(
                candidate,
                targetPixelWidth: targetPixelWidth,
                targetPixelHeight: targetPixelHeight
            )
        }

        let albumFirst = eligible.filter(\.isInTargetAlbum)
        let pool = albumFirst.isEmpty ? eligible : albumFirst

        if let targetVisualHash {
            let scored: [(id: String, distance: Int)] = pool.compactMap { candidate in
                guard let hash = candidate.visualHash else { return nil }
                let distance = hammingDistance(targetVisualHash, hash)
                guard distance <= maxHammingDistance else { return nil }
                return (candidate.localIdentifier, distance)
            }
            .sorted { lhs, rhs in
                if lhs.distance != rhs.distance { return lhs.distance < rhs.distance }
                return lhs.id < rhs.id
            }

            if let best = scored.first {
                let equallyGood = scored.filter { $0.distance == best.distance }
                if equallyGood.count == 1 {
                    return best.id
                }
            }
        }

        // 沒有可用 hash 時，只有「同一相簿且時間窗內剛好一張」才重用，避免同秒正反面或連拍誤綁
        if targetVisualHash == nil, pool.count == 1, pool[0].isInTargetAlbum {
            return pool[0].localIdentifier
        }

        return nil
    }

    static func datesMatch(_ assetDate: Date?, targetDate: Date) -> Bool {
        guard let assetDate else { return false }
        return abs(assetDate.timeIntervalSince(targetDate)) <= dateTolerance
    }

    static func dimensionsMatch(
        _ candidate: Candidate,
        targetPixelWidth: Int?,
        targetPixelHeight: Int?
    ) -> Bool {
        guard let targetPixelWidth, let targetPixelHeight, targetPixelWidth > 0, targetPixelHeight > 0 else {
            return true
        }
        if candidate.pixelWidth == targetPixelWidth && candidate.pixelHeight == targetPixelHeight {
            return true
        }
        // 允許直橫對調（系統相簿可能依 orientation 回報寬高）
        return candidate.pixelWidth == targetPixelHeight && candidate.pixelHeight == targetPixelWidth
    }

    /// 已指派成員且已進入成員系統相簿後，是否應從最上層 ChekiLens 相簿移出參照。
    /// 只移出 App 管理、且對得上項目的資產；使用者手動放進 ChekiLens、對不上項目的照片留下。
    static func shouldRemoveReferenceFromUnassignedAlbum(
        usesGroupMemberAlbums: Bool,
        hasAssignedMember: Bool,
        isAppManagedAsset: Bool,
        isInUnassignedChekiLensAlbum: Bool,
        isInAssignedMemberAlbum: Bool
    ) -> Bool {
        usesGroupMemberAlbums
            && hasAssignedMember
            && isAppManagedAsset
            && isInUnassignedChekiLensAlbum
            && isInAssignedMemberAlbum
    }

    /// 從最上層 ChekiLens 相簿的資產裡，挑出應移出參照的 App 管理識別碼。
    static func appManagedAssetIdentifiersToDetachFromUnassignedAlbum(
        unassignedAlbumAssetIdentifiers: Set<String>,
        appManagedAssignedAssetIdentifiers: Set<String>,
        assignedMemberAlbumAssetIdentifiers: Set<String>,
        usesGroupMemberAlbums: Bool = true
    ) -> [String] {
        unassignedAlbumAssetIdentifiers
            .filter { identifier in
                shouldRemoveReferenceFromUnassignedAlbum(
                    usesGroupMemberAlbums: usesGroupMemberAlbums,
                    hasAssignedMember: appManagedAssignedAssetIdentifiers.contains(identifier),
                    isAppManagedAsset: appManagedAssignedAssetIdentifiers.contains(identifier),
                    isInUnassignedChekiLensAlbum: true,
                    isInAssignedMemberAlbum: assignedMemberAlbumAssetIdentifiers.contains(identifier)
                )
            }
            .sorted()
    }

    static func hammingDistance(_ lhs: UInt64, _ rhs: UInt64) -> Int {
        (lhs ^ rhs).nonzeroBitCount
    }

    /// 8×8 average hash，供同步比對「是不是同一張拍立得」
    static func averageHash(of image: UIImage) -> UInt64? {
        let size = CGSize(width: 8, height: 8)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let scaled = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        guard let cgImage = scaled.cgImage else { return nil }

        var pixels = [UInt8](repeating: 0, count: 8 * 8)
        let colorSpace = CGColorSpaceCreateDeviceGray()
        guard let context = CGContext(
            data: &pixels,
            width: 8,
            height: 8,
            bitsPerComponent: 8,
            bytesPerRow: 8,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else {
            return nil
        }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: 8, height: 8))

        let average = pixels.reduce(0) { $0 + Int($1) } / max(pixels.count, 1)
        var hash: UInt64 = 0
        for (index, value) in pixels.enumerated() {
            if Int(value) >= average {
                hash |= (1 << UInt64(index))
            }
        }
        return hash
    }
}

/// 本機專屬的系統相簿 local ID。CloudKit 仍可能覆寫 `ChekiItem` 上的跨裝置欄位，這裡保留這台裝置自己對上的 ID。
nonisolated enum PhotoAssetLocalIdentityStore {
    private static let frontPrefix = "cheki.localPhotoAsset.front."
    private static let backPrefix = "cheki.localPhotoAsset.back."

    static func frontIdentifier(for itemID: UUID) -> String? {
        let value = UserDefaults.standard.string(forKey: frontPrefix + itemID.uuidString)
        guard let value, !value.isEmpty else { return nil }
        return value
    }

    static func backIdentifier(for itemID: UUID) -> String? {
        let value = UserDefaults.standard.string(forKey: backPrefix + itemID.uuidString)
        guard let value, !value.isEmpty else { return nil }
        return value
    }

    static func setFrontIdentifier(_ identifier: String?, for itemID: UUID) {
        set(identifier, key: frontPrefix + itemID.uuidString)
    }

    static func setBackIdentifier(_ identifier: String?, for itemID: UUID) {
        set(identifier, key: backPrefix + itemID.uuidString)
    }

    private static func set(_ identifier: String?, key: String) {
        if let identifier, !identifier.isEmpty {
            UserDefaults.standard.set(identifier, forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }
}
