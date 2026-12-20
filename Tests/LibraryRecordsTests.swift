import Foundation
import SwiftData
import UIKit
import XCTest
@testable import SmartPawNest

@MainActor
final class LibraryRecordsTests: XCTestCase {
    func testFileImportAcceptsRealImageAndRejectsInvalidData() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: url) }
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 48, height: 30)).pngData { canvas in
            UIColor.orange.setFill()
            canvas.fill(CGRect(x: 0, y: 0, width: 48, height: 30))
        }
        try photo.write(to: url)
        let converted = await LibraryImageData.readFile(url)
        XCTAssertNotNil(UIImage(data: try XCTUnwrap(converted)))
        try Data("unreadable".utf8).write(to: url)
        let corrupted = await LibraryImageData.readFile(url)
        XCTAssertNil(corrupted)
    }

    func testOrganizingStripCropsOnlyTheCenterAndKeepsTheOriginalImage() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        for (w, h, expectedHeight) in [(80, 80, 20), (48, 96, 12), (160, 24, 24), (81, 41, 20)] {
            let size = CGSize(width: w, height: h)
            let center = CGRect(x: (w - 4 * expectedHeight) / 2, y: (h - expectedHeight) / 2,
                                width: 4 * expectedHeight, height: expectedHeight)
            let data = UIGraphicsImageRenderer(size: size, format: format).pngData { canvas in
                UIColor.black.setFill()
                canvas.fill(CGRect(origin: .zero, size: size))
                UIColor.white.setFill()
                canvas.fill(center)
            }
            let strip = try XCTUnwrap(LibraryImageData.organizingStrip(data))
            XCTAssertEqual(strip.width, 4 * expectedHeight)
            XCTAssertEqual(strip.height, expectedHeight)
            let sample = try XCTUnwrap(CGContext(data: nil, width: strip.width, height: strip.height,
                                                bitsPerComponent: 8, bytesPerRow: strip.width,
                                                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0))
            sample.draw(strip, in: CGRect(origin: .zero, size: center.size))
            let pixels = try XCTUnwrap(sample.data).assumingMemoryBound(to: UInt8.self)
            XCTAssertTrue((0..<(strip.width * strip.height)).allSatisfy { pixels[$0] >= 250 })
            XCTAssertEqual(UIImage(data: data)?.size, size)
        }
        XCTAssertNil(LibraryImageData.organizingStrip(Data()))
    }

    func testBackupRoundTripIncludesPhotosSlotsAndTaskProgress() throws {
        let schema = Schema([HabitatRecord.self, CaptureRecord.self, InspirationRecord.self, InventoryRecord.self])
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = ModelContext(container)
        let h = HabitatRecord(name: "真实家庭", template: QuickHomeRecipe().makeTemplate())
        let desk=UUID()
        var book=SortMove(object:Sighting(name:"书本",box:.zero,score:1),target:"左侧")
        book.itemID=UUID();book.placed=true
        h.deskMemory.remember(book,on:desk)
        context.insert(h)
        let item = InventoryRecord(name: "棉衬衫", imageData: Data([1,2,3]))
        item.storageSlot = .wardrobeHanging; context.insert(item)
        let favorite = InspirationRecord(title: "衣柜整理", sourceURL: "")
        favorite.organizingSteps = [OrganizingStep(title: "分类", completed: true)]
        favorite.organizingAwardedAt = Date(); context.insert(favorite); try context.save()
        let itemID = item.id, homeID = h.id
        let data = try NestBackup.export(from: context)
        try NestBackup.restore(data, in: context)
        let restored = try XCTUnwrap(context.fetch(FetchDescriptor<InventoryRecord>()).first)
        XCTAssertEqual(restored.id, itemID); XCTAssertEqual(restored.imageData, Data([1,2,3]))
        XCTAssertEqual(restored.storageSlot, .wardrobeHanging)
        XCTAssertTrue(try XCTUnwrap(context.fetch(FetchDescriptor<InspirationRecord>()).first).organizingComplete)
        XCTAssertEqual(try context.fetch(FetchDescriptor<HabitatRecord>()).first?.id, homeID)
        let restoredHome=try XCTUnwrap(context.fetch(FetchDescriptor<HabitatRecord>()).first)
        XCTAssertEqual(restoredHome.deskMemory.on(desk).first?.zone,"左侧")
        var invalid = try JSONDecoder().decode(NestBackup.self, from: data); invalid.version = 9
        XCTAssertThrowsError(try NestBackup.restore(JSONEncoder().encode(invalid), in: context))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<InventoryRecord>()), 1)
    }

    func testLegacyDrawerAndWardrobeSlotsPersistWithoutChangingIdentity() throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let store = try ModelContainer(for: InventoryRecord.self, configurations: config)
        let context = ModelContext(store)
        let fid = UUID()
        let old = InventoryRecord(name: "旧耳机", furnitureID: fid, deskDrawerRaw: "upper")
        let id = old.id
        XCTAssertEqual(old.storageSlot, .deskUpper)
        old.storageSlot = .wardrobeHanging
        XCTAssertNil(old.deskDrawerRaw)
        context.insert(old); try context.save()
        let saved = try XCTUnwrap(context.fetch(FetchDescriptor<InventoryRecord>()).first)
        XCTAssertEqual(saved.id, id)
        XCTAssertEqual(saved.storageSlot, .wardrobeHanging)
        saved.storageSlot = nil; try context.save()
        XCTAssertNil(saved.storageSlot)
        XCTAssertEqual(StorageSlot.slots(for: .wardrobe).count, 5)
    }

    func testExistingHabitatStoreExpandsWithoutChangingItsLayout() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("HabitatUpgrade-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appendingPathComponent("SmartPawNest.store")
        var savedID: UUID?
        var savedLayout: Data?
        let photoData = Data(repeating: 0x37, count: 16_384)

        // Match the previous app's single-model store before adding the new libraries.
        do {
            let configuration = ModelConfiguration(url: storeURL, cloudKitDatabase: .none)
            let container = try ModelContainer(for: HabitatRecord.self, configurations: configuration)
            let context = ModelContext(container)
            let record = HabitatRecord(name: "已布置的小屋", template: QuickHomeRecipe().makeTemplate())
            savedID = record.id
            savedLayout = record.layoutData
            context.insert(record)
            try context.save()
        }

        do {
            let configuration = ModelConfiguration(url: storeURL, cloudKitDatabase: .none)
            let container = try ModelContainer(for: HabitatRecord.self, CaptureRecord.self, InspirationRecord.self, InventoryRecord.self, configurations: configuration)
            let context = ModelContext(container)
            let existing = try XCTUnwrap(context.fetch(FetchDescriptor<HabitatRecord>()).first)
            XCTAssertEqual(existing.id, savedID)
            XCTAssertEqual(existing.layoutData, savedLayout)
            XCTAssertTrue(try existing.decodedLayout().isValid)
            XCTAssertTrue(try context.fetch(FetchDescriptor<InventoryRecord>()).isEmpty)
            context.insert(CaptureRecord(imageData: photoData))
            context.insert(InventoryRecord(name: "新物品", location: "书桌"))
            try context.save()
        }

        let configuration = ModelConfiguration(url: storeURL, cloudKitDatabase: .none)
        let container = try ModelContainer(for: HabitatRecord.self, CaptureRecord.self, InspirationRecord.self, InventoryRecord.self, configurations: configuration)
        let context = ModelContext(container)
        XCTAssertEqual(try context.fetch(FetchDescriptor<HabitatRecord>()).first?.layoutData, savedLayout)
        XCTAssertEqual(try context.fetch(FetchDescriptor<CaptureRecord>()).first?.imageData, photoData)
        XCTAssertEqual(try context.fetch(FetchDescriptor<InventoryRecord>()).first?.location, "书桌")
    }

    func testPastedLinksAcceptOnlyCompleteWebURLs() throws {
        let url = try XCTUnwrap(LibraryLink.normalizedURL("  https://www.xiaohongshu.com/explore/example?source=share\n"))
        XCTAssertEqual(url.scheme, "https")
        XCTAssertEqual(url.host, "www.xiaohongshu.com")
        XCTAssertNotNil(LibraryLink.normalizedURL("http://example.com/room"))
        for invalid in ["", "example.com/post", "javascript:alert(1)", "file:///tmp/post", "data:text/plain,post", "https://", "https://example.com/a b", "https://user:password@example.com/post"] {
            XCTAssertNil(LibraryLink.normalizedURL(invalid), invalid)
        }
        XCTAssertEqual(LibraryLink.displayTitle("  ", url: url), "www.xiaohongshu.com")
        XCTAssertEqual(LibraryLink.displayTitle("  书桌分区  ", url: url), "书桌分区")
    }

    func testLocalLibraryReopensEditsAndDeletesWithoutLosingPhotos() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("LibraryRecordsTests-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appendingPathComponent("library.store")
        let imageData = Data(repeating: 0x42, count: 16_384)
        var inspirationID: UUID?
        var itemID: UUID?

        do {
            let container = try makeContainer(url: storeURL)
            let context = ModelContext(container)
            let inspiration = InspirationRecord(title: "桌面分区", sourceURL: "https://example.com/desk", note: "留出写字的位置", imageData: imageData)
            let item = InventoryRecord(name: "画画用的笔", category: "文具", location: "书桌左边抽屉", imageData: imageData)
            inspirationID = inspiration.id
            itemID = item.id
            context.insert(inspiration)
            context.insert(item)
            try context.save()
        }

        do {
            let container = try makeContainer(url: storeURL)
            let context = ModelContext(container)
            let inspiration = try XCTUnwrap(context.fetch(FetchDescriptor<InspirationRecord>()).first)
            let item = try XCTUnwrap(context.fetch(FetchDescriptor<InventoryRecord>()).first)
            XCTAssertEqual(inspiration.id, inspirationID)
            XCTAssertEqual(inspiration.note, "留出写字的位置")
            XCTAssertEqual(inspiration.imageData, imageData)
            XCTAssertEqual(item.id, itemID)
            XCTAssertEqual(item.category, "文具")
            XCTAssertEqual(item.location, "书桌左边抽屉")
            XCTAssertEqual(item.imageData, imageData)
            item.location = "笔筒"
            context.delete(inspiration)
            try context.save()
        }

        do {
            let container = try makeContainer(url: storeURL)
            let context = ModelContext(container)
            XCTAssertTrue(try context.fetch(FetchDescriptor<InspirationRecord>()).isEmpty)
            let item = try XCTUnwrap(context.fetch(FetchDescriptor<InventoryRecord>()).first)
            XCTAssertEqual(item.id, itemID)
            XCTAssertEqual(item.location, "笔筒")
            XCTAssertEqual(item.imageData, imageData)
        }
    }

    func testInventoryKeepsRoomAndFurnitureIdentityWhileRemainingSearchableByOldLocation() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("InventoryFurnitureLink-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appendingPathComponent("library.store")
        let habitatID = UUID(), roomID = UUID(), furnitureID = UUID()

        do {
            let container = try makeContainer(url: storeURL)
            let context = ModelContext(container)
            let linked = InventoryRecord(name: "白色记号笔", category: "文具", location: "书桌左侧抽屉",
                habitatID: habitatID, roomID: roomID, furnitureID: furnitureID, deskDrawerRaw: DeskDrawer.upper.rawValue)
            let legacy = InventoryRecord(name: "旧物品", location: "床头柜")
            context.insert(linked); context.insert(legacy)
            try context.save()
        }

        let reopened = try makeContainer(url: storeURL)
        let context = ModelContext(reopened)
        let values = try context.fetch(FetchDescriptor<InventoryRecord>())
        let linked = try XCTUnwrap(values.first(where: { $0.name == "白色记号笔" }))
        XCTAssertEqual(linked.habitatID, habitatID)
        XCTAssertEqual(linked.roomID, roomID)
        XCTAssertEqual(linked.furnitureID, furnitureID)
        XCTAssertEqual(linked.deskDrawer, .upper)
        XCTAssertEqual(linked.location, "书桌左侧抽屉")
        let legacy = try XCTUnwrap(values.first(where: { $0.name == "旧物品" }))
        XCTAssertNil(legacy.habitatID); XCTAssertNil(legacy.roomID); XCTAssertNil(legacy.furnitureID)
        XCTAssertNil(legacy.deskDrawer)
        XCTAssertEqual(legacy.location, "床头柜")
    }

    func testDrawerLocationUsesCurrentFurnitureNameAndIgnoresDrawerOnOtherKinds() throws {
        let habitat = HabitatRecord(name: "家", template: QuickHomeRecipe().makeTemplate())
        var layout = try habitat.decodedLayout()
        let room = try XCTUnwrap(layout.rooms.first)
        var desk = FurniturePlacement(roomID: room.id, kind: .desk, name: "靠窗书桌", x: 1, z: 1)
        layout.furniture = [desk]
        try habitat.updateLayout(layout)
        let item = InventoryRecord(name: "笔", habitatID: habitat.id, roomID: room.id,
            furnitureID: desk.id, deskDrawerRaw: DeskDrawer.lower.rawValue)
        XCTAssertTrue(LibraryItemLocation.displayName(for: item, in: [habitat]).hasSuffix("靠窗书桌 · 下抽屉"))

        desk.name = "画画桌"
        layout.furniture = [desk]
        try habitat.updateLayout(layout)
        XCTAssertTrue(LibraryItemLocation.displayName(for: item, in: [habitat]).hasSuffix("画画桌 · 下抽屉"))
        XCTAssertEqual(item.furnitureID, desk.id)
        XCTAssertEqual(item.deskDrawer, .lower)

        desk.kind = .cabinet
        layout.furniture = [desk]
        try habitat.updateLayout(layout)
        XCTAssertFalse(LibraryItemLocation.displayName(for: item, in: [habitat]).contains("下抽屉"))
        let detached = InventoryRecord(name: "未归位", deskDrawerRaw: DeskDrawer.upper.rawValue)
        XCTAssertNil(detached.deskDrawerRaw)
    }

    private func makeContainer(url: URL) throws -> ModelContainer {
        let configuration = ModelConfiguration(url: url, cloudKitDatabase: .none)
        return try ModelContainer(for: InspirationRecord.self, InventoryRecord.self, configurations: configuration)
    }
}
