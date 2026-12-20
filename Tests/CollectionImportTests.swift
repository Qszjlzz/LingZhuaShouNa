import Foundation
import SwiftData
import XCTest
@testable import SmartPawNest

// Frozen pre-change shape. Must remain unchanged so migration is actually tested.
private enum CollectionLegacyV1 {
    @Model final class InspirationRecord {
        var id: UUID
        var title: String
        var sourceURL: String
        var note: String
        @Attribute(.externalStorage) var imageData: Data?
        var createdAt: Date
        init(id: UUID, data: Data) { self.id = id; title = "以前收藏的桌面"; sourceURL = "https://example.com/original"; note = "已有备注"; imageData = data; createdAt = Date(timeIntervalSince1970: 100000) }
    }
}

@MainActor final class CollectionImportTests: XCTestCase {
    func testSharedTextFindsShortURLWithoutChangingOriginalText() throws {
        let text = "45 示例作者 发布了一篇小红书笔记，快来看吧！ https://xhslink.com/a/abc123 ，复制本条信息，打开小红书App查看！"
        XCTAssertEqual(InspirationInput.firstURL(in: text)?.absoluteString, "https://xhslink.com/a/abc123")
        XCTAssertNil(InspirationInput.firstURL(in: "javascript:alert(1)"))
        XCTAssertNil(InspirationInput.firstURL(in: "file:///private/test"))
        XCTAssertEqual(InspirationInput.tags("宿舍, 桌面，宿舍#暖色\n"), ["宿舍", "桌面", "暖色"])
        let shared = InspirationInput.sharedNote(in: "44 【宿舍好物分享|欢迎参观我的宿舍桌面 - 示例作者（在校版） | 小红书 - 你的生活兴趣社区】 https://www.xiaohongshu.com/discovery/item/000000000000000000000001?source=webshare&xsec_token=example&xsec_source=pc_share")
        XCTAssertEqual(shared?.title, "宿舍好物分享|欢迎参观我的宿舍桌面")
        XCTAssertEqual(shared?.author, "示例作者（在校版）")
        XCTAssertNil(InspirationInput.sharedNote(in: "自己写的话，不推测作者"))
    }
    func testLinklessContentCanBeSavedButInvalidURLCannot() {
        XCTAssertTrue(InspirationInput.canSave(title: "", source: "", body: "只是一段灵感", images: []))
        XCTAssertTrue(InspirationInput.canSave(title: "", source: "", body: "", images: [Data([1])]))
        XCTAssertTrue(InspirationInput.canSave(title: "", source: "https://example.com", body: "", images: []))
        XCTAssertFalse(InspirationInput.canSave(title: "", source: "", body: "  ", images: []))
        XCTAssertFalse(InspirationInput.canSave(title: "照片", source: "javascript:alert(1)", body: "", images: [Data([1])]))
    }
    func testPhotoTextTagsAndOriginReopenWithoutNetwork() throws {
        let dir = try temporaryDirectory(); defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("photos.store"), token = UUID()
        let photos = [Data(repeating: 1, count: 20000), Data(repeating: 2, count: 22000)]
        var originalID: UUID?
        do {
            let container = try ModelContainer(for: InspirationRecord.self, configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
            let record = InspirationRecord(title: "图文收藏", sourceURL: "")
            record.images = photos; record.author = "蜡笔小椰"; record.originalText = "物归原位"; record.tagsText = "抽屉,桌面"; record.reactionsText = "🧺"; record.importToken = token
            originalID = record.id; container.mainContext.insert(record); try container.mainContext.save()
        }
        let reopened = try ModelContainer(for: InspirationRecord.self, configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
        let record = try XCTUnwrap(reopened.mainContext.fetch(FetchDescriptor<InspirationRecord>()).first)
        XCTAssertEqual(record.id, originalID); XCTAssertEqual(record.images, photos); XCTAssertEqual(record.tags, ["抽屉", "桌面"])
        XCTAssertEqual(record.originalText, "物归原位"); XCTAssertEqual(record.author, "蜡笔小椰"); XCTAssertEqual(record.importToken, token)
        record.images = []; try reopened.mainContext.save(); XCTAssertNil(record.imageData); XCTAssertNil(record.additionalImagesData)
    }
    func testOldSinglePhotoStoreMigratesWithSameRecordAndPhoto() throws {
        let dir = try temporaryDirectory(); defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("legacy.store"), id = UUID(), data = Data(repeating: 42, count: 24000)
        do {
            let old = try ModelContainer(for: CollectionLegacyV1.InspirationRecord.self, configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
            old.mainContext.insert(CollectionLegacyV1.InspirationRecord(id: id, data: data)); try old.mainContext.save()
        }
        let upgraded = try ModelContainer(for: InspirationRecord.self, configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
        let record = try XCTUnwrap(upgraded.mainContext.fetch(FetchDescriptor<InspirationRecord>()).first)
        XCTAssertEqual(record.id, id); XCTAssertEqual(record.images, [data]); XCTAssertEqual(record.title, "以前收藏的桌面"); XCTAssertEqual(record.note, "已有备注")
        XCTAssertEqual(record.createdAt, Date(timeIntervalSince1970: 100000)); XCTAssertTrue(record.tags.isEmpty)
    }
    func testInboxPreservesDraftUntilExplicitRemovalAndDoesNotDuplicateOnWrite() throws {
        let dir = try temporaryDirectory(); defer { try? FileManager.default.removeItem(at: dir) }
        let draft = CollectionImport(text: "原始分享 https://xhslink.com/a/test", images: [Data([1,2,3])])
        try CollectionInbox.save(draft, to: dir); try CollectionInbox.save(draft, to: dir)
        XCTAssertEqual(try CollectionInbox.read(from: dir), [draft])
        try CollectionInbox.remove(draft.id, from: dir); XCTAssertTrue(try CollectionInbox.read(from: dir).isEmpty)
    }
    private func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true); return url
    }
}
