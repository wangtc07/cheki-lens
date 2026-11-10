import XCTest
import SwiftData
@testable import ChekiLens

@MainActor
final class ModelContainerProviderTests: XCTestCase {

    func test_makeConfiguration_localVsCloudKit() {
        let localConfig = ModelContainerProvider.makeConfiguration(enableCloudKit: false)
        XCTAssertTrue(String(describing: localConfig.cloudKitDatabase).contains("none"), "未啟用時應為 none")

        let cloudConfig = ModelContainerProvider.makeConfiguration(enableCloudKit: true)
        XCTAssertTrue(String(describing: cloudConfig.cloudKitDatabase).contains("automatic"), "啟用時應為 automatic")
    }

    func test_migrateData_betweenContainers() throws {
        // Arrange
        let sourceContainer = try ModelContainerProvider.preview(withSampleData: false)
        let targetContainer = try ModelContainerProvider.preview(withSampleData: false)

        let group = IdolGroup(name: "乃木坂46")
        let member = IdolMember(stageName: "山下美月", group: group)
        let secondMember = IdolMember(stageName: "久保史緒里", group: group)
        let item = ChekiItem(idolMember: member, assignedMembers: [member, secondMember])
        let memo = ChekiMemo(eventName: "卒コン", chekiItem: item)
        item.memo = memo

        sourceContainer.mainContext.insert(group)
        sourceContainer.mainContext.insert(member)
        sourceContainer.mainContext.insert(secondMember)
        sourceContainer.mainContext.insert(item)
        sourceContainer.mainContext.insert(memo)
        try sourceContainer.mainContext.save()

        // Act
        let result = try ModelContainerProvider.migrateData(from: sourceContainer, to: targetContainer)

        // Assert
        XCTAssertEqual(result.groups, 1)
        XCTAssertEqual(result.members, 2)
        XCTAssertEqual(result.chekis, 1)
        XCTAssertEqual(result.memos, 1)

        let targetGroups = try targetContainer.mainContext.fetch(FetchDescriptor<IdolGroup>())
        let targetMembers = try targetContainer.mainContext.fetch(FetchDescriptor<IdolMember>())
        let targetItems = try targetContainer.mainContext.fetch(FetchDescriptor<ChekiItem>())
        let targetMemos = try targetContainer.mainContext.fetch(FetchDescriptor<ChekiMemo>())

        XCTAssertEqual(targetGroups.count, 1)
        XCTAssertEqual(targetMembers.count, 2)
        XCTAssertEqual(targetItems.count, 1)
        XCTAssertEqual(targetMemos.count, 1)

        let migratedItem = try XCTUnwrap(targetItems.first)
        XCTAssertEqual(migratedItem.id, item.id)
        XCTAssertEqual(migratedItem.idolMember?.id, member.id)
        XCTAssertEqual(migratedItem.idolMember?.group?.id, group.id)
        XCTAssertEqual(migratedItem.assignedMemberIDs, [member.id, secondMember.id])
        XCTAssertEqual(migratedItem.memo?.id, memo.id)
        XCTAssertEqual(targetMemos.first?.chekiItem?.id, item.id)

        // Repeat migration should be idempotent (0 newly migrated)
        let repeatResult = try ModelContainerProvider.migrateData(from: sourceContainer, to: targetContainer)
        XCTAssertEqual(repeatResult.groups, 0)
        XCTAssertEqual(repeatResult.members, 0)
        XCTAssertEqual(repeatResult.chekis, 0)
        XCTAssertEqual(repeatResult.memos, 0)
    }

    func test_createContainer_cloudKitSchemaValidationSucceeds() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ChekiLensCloudKitSchemaTest_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        do {
            var container: ModelContainer? = try ModelContainerProvider.createContainer(
                enableCloudKit: true,
                storeURL: tempDir.appendingPathComponent("cloudkit_test.store")
            )

            let group = IdolGroup(name: "日向坂46")
            let member = IdolMember(stageName: "正源司陽子", tags: ["#4期生"], group: group)
            let item = ChekiItem(idolMember: member)
            let memo = ChekiMemo(eventName: "リアルミーグリ", hashtags: ["#推し"], chekiItem: item)
            group.members = [member]
            member.chekiItems = [item]
            item.memo = memo

            container?.mainContext.insert(group)
            try container?.mainContext.save()

            let fetchedGroups = try container?.mainContext.fetch(FetchDescriptor<IdolGroup>()) ?? []
            XCTAssertEqual(fetchedGroups.count, 1)
            XCTAssertEqual(fetchedGroups.first?.members?.count, 1)
            XCTAssertEqual(fetchedGroups.first?.members?.first?.chekiItems?.count, 1)

            // Explicitly release ModelContainer before deleting tempDir to avoid CoreData/CloudKit teardown errors
            container = nil
        }

        try? FileManager.default.removeItem(at: tempDir)
    }
}
