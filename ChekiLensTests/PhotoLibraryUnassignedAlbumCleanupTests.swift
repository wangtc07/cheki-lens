import XCTest
@testable import ChekiLens

final class PhotoLibraryUnassignedAlbumCleanupTests: XCTestCase {

    func test_assignedAssetAlreadyInMemberAlbum_isDetachedFromChekiLensAlbum() {
        XCTAssertTrue(
            PhotoLibrarySyncMatcher.shouldRemoveReferenceFromUnassignedAlbum(
                usesGroupMemberAlbums: true,
                hasAssignedMember: true,
                isAppManagedAsset: true,
                isInUnassignedChekiLensAlbum: true,
                isInAssignedMemberAlbum: true
            )
        )
    }

    func test_unassignedPhoto_staysInChekiLensAlbum() {
        XCTAssertFalse(
            PhotoLibrarySyncMatcher.shouldRemoveReferenceFromUnassignedAlbum(
                usesGroupMemberAlbums: true,
                hasAssignedMember: false,
                isAppManagedAsset: true,
                isInUnassignedChekiLensAlbum: true,
                isInAssignedMemberAlbum: false
            )
        )
    }

    func test_assignedButNotYetInMemberAlbum_staysInChekiLensAlbum() {
        XCTAssertFalse(
            PhotoLibrarySyncMatcher.shouldRemoveReferenceFromUnassignedAlbum(
                usesGroupMemberAlbums: true,
                hasAssignedMember: true,
                isAppManagedAsset: true,
                isInUnassignedChekiLensAlbum: true,
                isInAssignedMemberAlbum: false
            )
        )
    }

    func test_userAddedPhotoNotMatchingAppItem_isNotDetached() {
        XCTAssertFalse(
            PhotoLibrarySyncMatcher.shouldRemoveReferenceFromUnassignedAlbum(
                usesGroupMemberAlbums: true,
                hasAssignedMember: true,
                isAppManagedAsset: false,
                isInUnassignedChekiLensAlbum: true,
                isInAssignedMemberAlbum: true
            )
        )
    }

    func test_groupMemberAlbumsDisabled_keepsAssignedPhotoInChekiLensAlbum() {
        XCTAssertFalse(
            PhotoLibrarySyncMatcher.shouldRemoveReferenceFromUnassignedAlbum(
                usesGroupMemberAlbums: false,
                hasAssignedMember: true,
                isAppManagedAsset: true,
                isInUnassignedChekiLensAlbum: true,
                isInAssignedMemberAlbum: true
            )
        )
    }

    func test_detachList_onlyRemovesAppManagedAssignedAssetsAlreadyInMemberAlbum() {
        let detached = PhotoLibrarySyncMatcher.appManagedAssetIdentifiersToDetachFromUnassignedAlbum(
            unassignedAlbumAssetIdentifiers: [
                "assigned-front",
                "assigned-back",
                "unassigned-front",
                "user-manual-photo",
                "assigned-not-in-member-album"
            ],
            appManagedAssignedAssetIdentifiers: [
                "assigned-front",
                "assigned-back",
                "assigned-not-in-member-album"
            ],
            assignedMemberAlbumAssetIdentifiers: [
                "assigned-front",
                "assigned-back",
                "user-manual-photo"
            ]
        )
        XCTAssertEqual(detached, ["assigned-back", "assigned-front"])
    }

    func test_detachList_whenMemberAlbumsDisabled_isEmpty() {
        let detached = PhotoLibrarySyncMatcher.appManagedAssetIdentifiersToDetachFromUnassignedAlbum(
            unassignedAlbumAssetIdentifiers: ["assigned-front"],
            appManagedAssignedAssetIdentifiers: ["assigned-front"],
            assignedMemberAlbumAssetIdentifiers: ["assigned-front"],
            usesGroupMemberAlbums: false
        )
        XCTAssertTrue(detached.isEmpty)
    }
}
