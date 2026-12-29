import XCTest
import UIKit
@testable import ChekiLens

final class PhotoLibrarySyncMatcherTests: XCTestCase {

    private let targetDate = Date(timeIntervalSince1970: 1_720_000_000)

    func test_existingLocalAsset_isReusedWithoutCreating() {
        let resolution = PhotoLibrarySyncMatcher.resolve(
            localIdentifier: "local-front-1",
            localIdentifierExists: true,
            cloudMappedLocalIdentifier: nil,
            cloudMappedExists: false,
            candidates: [],
            claimedIdentifiers: [],
            targetDate: targetDate,
            targetPixelWidth: 810,
            targetPixelHeight: 1290,
            targetVisualHash: 0xABCD,
            allowCreate: true
        )
        XCTAssertEqual(resolution, .reuse("local-front-1"))
    }

    func test_foreignLocalIdentifier_reusesCloudMappedAsset() {
        let resolution = PhotoLibrarySyncMatcher.resolve(
            localIdentifier: "other-device-id",
            localIdentifierExists: false,
            cloudMappedLocalIdentifier: "this-device-id",
            cloudMappedExists: true,
            candidates: [],
            claimedIdentifiers: [],
            targetDate: targetDate,
            targetPixelWidth: 810,
            targetPixelHeight: 1290,
            targetVisualHash: nil,
            allowCreate: true
        )
        XCTAssertEqual(resolution, .reuse("this-device-id"))
    }

    func test_missingIdentifier_uniqueAlbumCandidate_isReused() {
        let candidate = PhotoLibrarySyncMatcher.Candidate(
            localIdentifier: "album-asset-1",
            creationDate: targetDate,
            pixelWidth: 810,
            pixelHeight: 1290,
            visualHash: nil,
            isInTargetAlbum: true
        )
        let resolution = PhotoLibrarySyncMatcher.resolve(
            localIdentifier: "stale-other-device",
            localIdentifierExists: false,
            cloudMappedLocalIdentifier: nil,
            cloudMappedExists: false,
            candidates: [candidate],
            claimedIdentifiers: [],
            targetDate: targetDate,
            targetPixelWidth: 810,
            targetPixelHeight: 1290,
            targetVisualHash: nil,
            allowCreate: true
        )
        XCTAssertEqual(resolution, .reuse("album-asset-1"))
    }

    func test_remoteNewItem_withNoLocalMatch_createsOnce() {
        let resolution = PhotoLibrarySyncMatcher.resolve(
            localIdentifier: nil,
            localIdentifierExists: false,
            cloudMappedLocalIdentifier: nil,
            cloudMappedExists: false,
            candidates: [],
            claimedIdentifiers: [],
            targetDate: targetDate,
            targetPixelWidth: 810,
            targetPixelHeight: 1290,
            targetVisualHash: 0x1111,
            allowCreate: true
        )
        XCTAssertEqual(resolution, .create)
    }

    func test_rebindOnly_withoutMatch_doesNotCreate() {
        let resolution = PhotoLibrarySyncMatcher.resolve(
            localIdentifier: "other-device-id",
            localIdentifierExists: false,
            cloudMappedLocalIdentifier: nil,
            cloudMappedExists: false,
            candidates: [],
            claimedIdentifiers: [],
            targetDate: targetDate,
            targetPixelWidth: 810,
            targetPixelHeight: 1290,
            targetVisualHash: 0x1111,
            allowCreate: false
        )
        XCTAssertEqual(resolution, .unresolved)
    }

    func test_sameSecondFrontAndBack_requireVisualHash() {
        let front = PhotoLibrarySyncMatcher.Candidate(
            localIdentifier: "front-asset",
            creationDate: targetDate,
            pixelWidth: 810,
            pixelHeight: 1290,
            visualHash: 0b1111,
            isInTargetAlbum: true
        )
        let back = PhotoLibrarySyncMatcher.Candidate(
            localIdentifier: "back-asset",
            creationDate: targetDate,
            pixelWidth: 810,
            pixelHeight: 1290,
            visualHash: 0b0000,
            isInTargetAlbum: true
        )

        let withoutHash = PhotoLibrarySyncMatcher.resolve(
            localIdentifier: nil,
            localIdentifierExists: false,
            cloudMappedLocalIdentifier: nil,
            cloudMappedExists: false,
            candidates: [front, back],
            claimedIdentifiers: [],
            targetDate: targetDate,
            targetPixelWidth: 810,
            targetPixelHeight: 1290,
            targetVisualHash: nil,
            allowCreate: true
        )
        XCTAssertEqual(withoutHash, .create, "同秒正反面不可在沒有畫面比對時隨便綁一張")

        let matchFront = PhotoLibrarySyncMatcher.resolve(
            localIdentifier: "other-device",
            localIdentifierExists: false,
            cloudMappedLocalIdentifier: nil,
            cloudMappedExists: false,
            candidates: [front, back],
            claimedIdentifiers: [],
            targetDate: targetDate,
            targetPixelWidth: 810,
            targetPixelHeight: 1290,
            targetVisualHash: 0b1111,
            allowCreate: true
        )
        XCTAssertEqual(matchFront, .reuse("front-asset"))
    }

    func test_claimedAsset_isNotStolenByAnotherItem() {
        let candidate = PhotoLibrarySyncMatcher.Candidate(
            localIdentifier: "already-bound",
            creationDate: targetDate,
            pixelWidth: 810,
            pixelHeight: 1290,
            visualHash: 0x22,
            isInTargetAlbum: true
        )
        let resolution = PhotoLibrarySyncMatcher.resolve(
            localIdentifier: nil,
            localIdentifierExists: false,
            cloudMappedLocalIdentifier: nil,
            cloudMappedExists: false,
            candidates: [candidate],
            claimedIdentifiers: ["already-bound"],
            targetDate: targetDate,
            targetPixelWidth: 810,
            targetPixelHeight: 1290,
            targetVisualHash: 0x22,
            allowCreate: true
        )
        XCTAssertEqual(resolution, .create)
    }

    func test_duplicateExtras_onlyWhenHashMatchesAndUnclaimed() {
        let keeper = PhotoLibrarySyncMatcher.Candidate(
            localIdentifier: "keeper",
            creationDate: targetDate,
            pixelWidth: 810,
            pixelHeight: 1290,
            visualHash: 0xFFFF_0000_FFFF_0000,
            isInTargetAlbum: true
        )
        let duplicate = PhotoLibrarySyncMatcher.Candidate(
            localIdentifier: "dup",
            creationDate: targetDate.addingTimeInterval(0.4),
            pixelWidth: 810,
            pixelHeight: 1290,
            visualHash: 0xFFFF_0000_FFFF_0000,
            isInTargetAlbum: true
        )
        let otherPhoto = PhotoLibrarySyncMatcher.Candidate(
            localIdentifier: "other",
            creationDate: targetDate,
            pixelWidth: 810,
            pixelHeight: 1290,
            visualHash: 0x0000_FFFF_0000_FFFF,
            isInTargetAlbum: true
        )
        let claimedDup = PhotoLibrarySyncMatcher.Candidate(
            localIdentifier: "claimed-dup",
            creationDate: targetDate,
            pixelWidth: 810,
            pixelHeight: 1290,
            visualHash: 0xFFFF_0000_FFFF_0000,
            isInTargetAlbum: true
        )

        let extras = PhotoLibrarySyncMatcher.duplicateExtraIdentifiers(
            keeper: keeper,
            candidates: [keeper, duplicate, otherPhoto, claimedDup],
            claimedIdentifiers: ["claimed-dup"]
        )
        XCTAssertEqual(extras, ["dup"])
    }

    func test_averageHash_identicalImagesMatch_andDifferentImagesDiverge() {
        let leftDark = makeSplitImage(left: .black, right: .white)
        let leftDarkAgain = makeSplitImage(left: .black, right: .white)
        let rightDark = makeSplitImage(left: .white, right: .black)

        let hash = PhotoLibrarySyncMatcher.averageHash(of: leftDark)
        let hashAgain = PhotoLibrarySyncMatcher.averageHash(of: leftDarkAgain)
        let otherHash = PhotoLibrarySyncMatcher.averageHash(of: rightDark)

        XCTAssertNotNil(hash)
        XCTAssertEqual(hash, hashAgain)
        XCTAssertNotEqual(hash, otherHash)
    }

    private func makeSplitImage(left: UIColor, right: UIColor) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 60))
        return renderer.image { ctx in
            left.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 20, height: 60))
            right.setFill()
            ctx.fill(CGRect(x: 20, y: 0, width: 20, height: 60))
        }
    }
}
