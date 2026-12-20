import XCTest
import SwiftData
@testable import SmartPawNest

@MainActor final class UnifiedLibraryTests: XCTestCase {
    private func memoryStore() throws -> ModelContainer {
        try ModelContainer(for: HabitatRecord.self, InventoryRecord.self, InspirationRecord.self, CaptureRecord.self,
                           configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
    }
    func testTruePositionSurvivesPlanAndBackupAndFollowsRoomRename() throws {
        let store = try memoryStore()
        let context = store.mainContext
        let home = HabitatRecord(name: "宿舍", template: QuickHomeRecipe(kind: .dorm).makeTemplate())
        var layout = try home.decodedLayout()
        let room = try XCTUnwrap(layout.rooms.first)
        let desk = FurniturePlacement(roomID: room.id, kind: .desk, x: 2, z: 1)
        layout.furniture = [desk]
        try home.updateLayout(layout)
        context.insert(home)
        let picture = CaptureRecord(imageData: Data([1,2,3]))
        context.insert(picture)
        let item = InventoryRecord(name: "深色 耳机", location: "书包")
        item.stateRaw = ItemState.lent.rawValue
        item.sourceCaptureID = picture.id
        context.insert(item)
        let target = InventoryPlacement(habitat: home.id, room: room.id, furniture: desk.id, slot: .deskLower)
        let valid = try XCTUnwrap(target.resolved(in: [home]))
        try valid.commit(to: item, planOnly: true)
        try context.save()
        XCTAssertEqual(item.location, "书包")
        XCTAssertNil(item.furnitureID)
        XCTAssertEqual(item.plannedLocation?.slot, .deskLower)
        XCTAssertTrue(item.matches("深色耳机"))
        XCTAssertFalse(item.matches("蓝色耳机"))
        XCTAssertTrue(InventoryRecord(name: "ＡＰＰＬＥ").matches(" apple "))
        let photoID = picture.id
        let data = try NestBackup.export(from: context)
        try NestBackup.restore(data, in: context)
        let restored = try XCTUnwrap(context.fetch(FetchDescriptor<InventoryRecord>()).first)
        let parent = try XCTUnwrap(context.fetch(FetchDescriptor<HabitatRecord>()).first)
        XCTAssertEqual(restored.location, "书包")
        XCTAssertEqual(restored.sourceCaptureID, photoID)
        XCTAssertEqual(restored.stateRaw, ItemState.lent.rawValue)
        XCTAssertEqual(restored.plannedLocation, valid)
        try valid.commit(to: restored)
        XCTAssertEqual(restored.storageSlot, .deskLower)
        XCTAssertNil(restored.plannedLocation)
        layout.rooms[0].name = "个人区域"
        try parent.updateLayout(layout)
        XCTAssertEqual(LibraryItemLocation.displayName(for: restored, in: [parent]), "宿舍 · 个人区域 · 书桌 · 下抽屉")
        var wrong = target
        wrong.slot = .wardrobeTop
        XCTAssertNil(wrong.resolved(in: [parent]))
        wrong = target; wrong.furniture = UUID()
        XCTAssertNil(wrong.resolved(in: [parent]))
        try InventoryPlacement().commit(to: restored)
        XCTAssertTrue(restored.isPendingPlacement)
        XCTAssertNil(restored.storageSlot)
        XCTAssertNil(restored.habitatID)
    }

    func testOldFieldsAreOptionalAndBadMoveNeverReplacesData() throws {
        let store = try memoryStore()
        let context = store.mainContext
        let record = InventoryRecord(name: "纸盒")
        context.insert(record)
        let home = HabitatRecord(name: "空间", template: QuickHomeRecipe().makeTemplate())
        home.archivedAt = Date()
        context.insert(home)
        try context.save()
        let data = try NestBackup.export(from: context)
        var archive = try JSONDecoder().decode(NestBackup.self, from: data)
        XCTAssertNotNil(archive.habitats.first?.archived)
        XCTAssertNil(archive.items.first?.plan)
        archive.items[0].plan = Data([0,1])
        XCTAssertThrowsError(try NestBackup.restore(JSONEncoder().encode(archive), in: context))
        XCTAssertEqual(try context.fetch(FetchDescriptor<InventoryRecord>()).first?.name, "纸盒")
    }

    func testCompletionCanRewardExactlyOnceAndCannotOverspend() throws {
        let home = HabitatRecord(name: "小家", template: QuickHomeRecipe().makeTemplate())
        let another = HabitatRecord(name: "另一间", template: QuickHomeRecipe().makeTemplate())
        let homes = [home, another]
        let id = UUID()
        var session = OrganizingSession(kind: .desk, kindConfirmed: true, phase: .working, source: .manual, analyzed: true)
        session.add(group: .daily)
        XCTAssertFalse(GrowthBalance.reward(id, for: session, in: homes))
        let first = try XCTUnwrap(session.stages.first)
        session.setStatus(.done, for: first.id)
        XCTAssertTrue(GrowthBalance.reward(id, for: session, in: homes))
        XCTAssertFalse(GrowthBalance.reward(id, for: session, in: [another, home]))
        XCTAssertEqual(GrowthBalance.balance(homes), 10)
        XCTAssertTrue(GrowthBalance.upgrade(home, among: homes))
        XCTAssertEqual(home.windowLevel, 2)
        XCTAssertEqual(GrowthBalance.balance(homes), 0)
        XCTAssertFalse(GrowthBalance.upgrade(home, among: homes))
        XCTAssertTrue(GrowthBalance.reward(UUID(), for: session, in: homes))
        XCTAssertTrue(GrowthBalance.upgrade(home, among: homes))
        XCTAssertTrue(GrowthBalance.reward(UUID(), for: session, in: homes))
        XCTAssertFalse(GrowthBalance.upgrade(home, among: homes))
        XCTAssertEqual(home.windowLevel, 3)
        XCTAssertEqual(GrowthBalance.balance(homes), 10)
    }

    private func createFurnishedHome(_ context: ModelContext) throws -> (HabitatRecord, FurniturePlacement) {
        let home = HabitatRecord(name: "小家", template: QuickHomeRecipe(kind: .home).makeTemplate())
        var layout = try home.decodedLayout()
        let room = try XCTUnwrap(layout.rooms.first)
        let desk = try XCTUnwrap(FurnitureGeometry.firstAvailable(kind: .desk, room: room, placements: []))
        layout.furniture = [desk]
        try home.updateLayout(layout)
        context.insert(home)
        try context.save()
        return (home, desk)
    }

    func testStorageKeyCompatibilityAndNames() throws {
        let old = Data("\"desk-lower\"".utf8)
        XCTAssertEqual(try JSONDecoder().decode(StorageSlot.self, from: old), .deskLower)
        XCTAssertEqual(try JSONEncoder().encode(StorageSlot.deskLower), old)
        XCTAssertThrowsError(try JSONDecoder().decode(StorageSlot.self, from: Data("\"section-invalid\"".utf8)))
        XCTAssertNil(StorageSlot(rawValue: "desk-unknown"))
        let container = try memoryStore()
        let context = container.mainContext
        let (home, desk) = try createFurnishedHome(context)
        let original = home.layoutData
        var sections = desk.sections
        sections[0].name = " 上 抽 屉 "
        XCTAssertThrowsError(try LocationChanges.edit(desk, sections: sections, in: home, context: context))
        XCTAssertThrowsError(try LocationChanges.edit(desk, sections: [], in: home, context: context))
        sections = desk.sections + [.init(id: .wardrobeTop, name: "其他")]
        XCTAssertThrowsError(try LocationChanges.edit(desk, sections: sections, in: home, context: context))
        XCTAssertEqual(original, home.layoutData)
        XCTAssertFalse(OrganizingTarget.choices(in: [home]).isEmpty)
        home.archivedAt = Date()
        XCTAssertTrue(OrganizingTarget.choices(in: [home]).isEmpty)
    }

    func testRenameSectionRoundTripAndProtectOccupancy() throws {
        let container = try memoryStore()
        let context = container.mainContext
        let (home, desk) = try createFurnishedHome(context)
        let slot = StorageSlot.custom()
        var sections = desk.sections + [.init(id: slot, name: "文件夹")]
        try LocationChanges.edit(desk, sections: sections, in: home, context: context)
        let edited = try XCTUnwrap(home.decodedLayout().furniture?.first)
        let book = InventoryRecord(name: "笔记本")
        context.insert(book)
        let location = InventoryPlacement(habitat: home.id, room: desk.roomID, furniture: desk.id, slot: slot)
        let destination = try XCTUnwrap(location.resolved(in: [home]))
        try destination.commit(to: book, planOnly: true)
        try context.save()
        XCTAssertThrowsError(try LocationChanges.edit(edited, sections: desk.sections, in: home, context: context))
        try destination.commit(to: book)
        try context.save()
        XCTAssertThrowsError(try LocationChanges.edit(edited, sections: desk.sections, in: home, context: context))
        sections[sections.count - 1].name = " 笔记本夹 "
        try LocationChanges.edit(edited, sections: sections, in: home, context: context)
        XCTAssertTrue(book.location.hasSuffix(" · 笔记本夹"))
        let backup = try NestBackup.export(from: context)
        try NestBackup.restore(backup, in: context)
        let recovered = try XCTUnwrap(context.fetch(FetchDescriptor<InventoryRecord>()).first)
        let parent = try XCTUnwrap(context.fetch(FetchDescriptor<HabitatRecord>()).first)
        XCTAssertEqual(recovered.storageSlot, slot)
        XCTAssertTrue(LibraryItemLocation.displayName(for: recovered, in: [parent]).hasSuffix("笔记本夹"))
        let unit = try XCTUnwrap(parent.decodedLayout().furniture?.first)
        try InventoryPlacement().commit(to: recovered)
        try context.save()
        try LocationChanges.edit(unit, sections: desk.sections, in: parent, context: context)
        XCTAssertNil(location.resolved(in: [parent]))
    }

    func testTransferAndClearOnlyDanglingPlans() throws {
        let container = try memoryStore()
        let context = container.mainContext
        let (home, desk) = try createFurnishedHome(context)
        let (other, unit) = try createFurnishedHome(context)
        let note = InventoryRecord(name: "手账", imageData: Data([1,2,3]))
        let second = InventoryRecord(name: "杯子", location: "茶几")
        context.insert(note)
        context.insert(second)
        let original = InventoryPlacement(habitat: home.id, room: desk.roomID, furniture: desk.id, slot: .deskUpper)
        let destination = InventoryPlacement(habitat: other.id, room: unit.roomID, furniture: unit.id, slot: .deskLower)
        try original.commit(to: note)
        try original.commit(to: second, planOnly: true)
        try context.save()
        XCTAssertThrowsError(try LocationChanges.remove(home: home, furniture: desk, transfer: original, context: context))
        other.archivedAt = Date()
        XCTAssertThrowsError(try LocationChanges.remove(home: home, furniture: desk, transfer: destination, context: context))
        other.archivedAt = nil
        try LocationChanges.remove(home: home, furniture: desk, transfer: destination, context: context)
        XCTAssertEqual(note.habitatID, other.id)
        XCTAssertEqual(note.storageSlot, .deskLower)
        XCTAssertEqual(note.imageData, Data([1,2,3]))
        XCTAssertNil(second.plannedLocationData)
        XCTAssertEqual(second.location, "茶几")
        XCTAssertTrue(try home.decodedLayout().furniture?.isEmpty == true)
        other.rewardedTaskIDs = [UUID(), UUID()]
        other.growthSpent = 10
        try context.save()
        try LocationChanges.remove(home: other, furniture: nil, transfer: nil, context: context)
        XCTAssertEqual(GrowthBalance.balance([home]), 10)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<HabitatRecord>()), 1)
        XCTAssertTrue(note.isPendingPlacement)
        XCTAssertNil(note.habitatID)
        XCTAssertNil(note.roomID)
        XCTAssertNil(note.deskDrawer)
        XCTAssertTrue(note.location.contains("下抽屉"))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<InventoryRecord>()), 2)
        XCTAssertEqual(note.imageData, Data([1,2,3]))
    }

    func testRoomPlanSurvivesUnrelatedTransferAndProtectsOnlyItsDestination() throws {
        let store = try memoryStore()
        let context = store.mainContext
        let (home, desk) = try createFurnishedHome(context)
        let (destination, piece) = try createFurnishedHome(context)
        let item = InventoryRecord(name: "笔记本")
        context.insert(item)
        try InventoryPlacement(habitat: home.id, room: desk.roomID, furniture: desk.id).commit(to: item)
        let planned = InventoryPlacement(habitat: destination.id, room: piece.roomID)
        try planned.commit(to: item, planOnly: true)
        try context.save()
        try LocationChanges.remove(home: home, furniture: desk, transfer: InventoryPlacement(location: "书包"), context: context)
        XCTAssertEqual(item.location, "书包")
        XCTAssertEqual(item.plannedLocation, planned)
        XCTAssertTrue(LocationChanges.hasPlan(for: piece.roomID, in: destination.id, items: [item]))
        XCTAssertFalse(LocationChanges.hasPlan(for: piece.roomID, in: home.id, items: [item]))
        try planned.commit(to: item)
        XCTAssertFalse(LocationChanges.hasPlan(for: piece.roomID, in: destination.id, items: [item]))
    }

    func testEveryFurnitureDirectionAndPendingSource() throws {
        let room = RoomUnit(name: "卧室", kind: .bedroom, floorID: UUID(), x: 0, y: 0, width: 6, depth: 6)
        for kind in FurnitureKind.allCases {
            for facing in 0..<4 {
                let value = try XCTUnwrap(FurnitureGeometry.firstAvailable(kind: kind, room: room, placements: [], facing: facing))
                XCTAssertEqual(value.rotation, facing)
                XCTAssertTrue(FurnitureGeometry.validate(value, room: room, placements: []))
            }
        }
        let container = try memoryStore()
        let context = container.mainContext
        let (home, desk) = try createFurnishedHome(context)
        let item = InventoryRecord(name: "票据", habitatID: home.id, roomID: desk.roomID, furnitureID: desk.id)
        item.storageSlot = .deskUpper
        context.insert(item)
        try InventoryPlacement(location: "玄关").commit(to: item, planOnly: true)
        try context.save()
        try LocationChanges.remove(home: home, furniture: desk, transfer: nil, context: context)
        XCTAssertTrue(item.isPendingPlacement)
        XCTAssertEqual(item.plannedLocation?.location, "玄关")
        XCTAssertNil(item.roomID)
        XCTAssertNil(item.furnitureID)
        XCTAssertNil(item.storageSlot)
        XCTAssertTrue(LibraryItemLocation.displayName(for: item, in: [home]).contains("待归位"))
    }

    func testConditionsAndPauseRetainCompletedPlacements() throws {
        var session = OrganizingSession(kind: .desk, kindConfirmed: true, phase: .working, source: .manual, analyzed: true)
        session.add(group: .daily)
        session.add(group: .study)
        session.add(group: .storage)
        let first = try XCTUnwrap(session.pending)
        session.setStatus(.done, for: first.id)
        session.setAvailable(.tray, true)
        session.setAvailable(.rightBack, false)
        session.setConditions(.init(goal: "  放得下笔记本  ", note: " 左手写字 ", leaveLeft: true, avoidBox: true))
        XCTAssertEqual(session.conditions?.goal, "放得下笔记本")
        XCTAssertFalse(session.possiblePositions.contains(.tray))
        XCTAssertFalse(session.possiblePositions.contains(.leftBack))
        XCTAssertFalse(session.possiblePositions.contains(.leftFront))
        XCTAssertFalse(session.possiblePositions.contains(.rightBack))
        XCTAssertEqual(session.stages.first(where: { $0.id == first.id })?.position, first.position)
        session.setConditions(.init())
        XCTAssertNil(session.conditions)
        XCTAssertFalse(session.possiblePositions.contains(.rightBack))
        XCTAssertTrue(session.possiblePositions.contains(.leftFront))
        session.pause(note: "明天继续")
        var restored = try XCTUnwrap(OrganizingSession.read(JSONEncoder().encode(session)))
        XCTAssertTrue(restored.isPaused)
        XCTAssertEqual("明天继续", restored.resumeNote)
        let next = restored.pending?.id
        restored.resume(note: "拿一个文件夹")
        XCTAssertFalse(restored.isPaused)
        XCTAssertEqual(restored.pending?.id, next)
        XCTAssertEqual(restored.completed, 1)
        XCTAssertEqual("拿一个文件夹", restored.resumeNote)
    }

    func testReviewStaysProvisionalAndResetUsesNewIDsAndNoStaleMeasurements() throws {
        var value = OrganizingSession(kind: .desk, kindConfirmed: true, phase: .working, source: .manual, analyzed: true)
        value.add(group: .study, title: "讲义")
        value.add(group: .daily)
        let id = try XCTUnwrap(value.pending?.id)
        let partial = value.completion(finishing: id)
        XCTAssertEqual(value.completed, 0)
        XCTAssertEqual(partial.completed, 1)
        XCTAssertEqual(partial.deferred, 1)
        XCTAssertTrue(partial.isPaused)
        XCTAssertFalse(partial.isFinished)
        XCTAssertNil(partial.dailyReset(sourceID: UUID(), target: nil))
        value = partial
        value.resume(note: "")
        let last = try XCTUnwrap(value.pending)
        var final = value.completion(finishing: last.id)
        XCTAssertFalse(value.isFinished)
        XCTAssertTrue(final.isFinished)
        XCTAssertFalse(final.isPaused)
        final.after = Data([1,2,3])
        final.savedCollectionID = UUID()
        final.confirmed.insert(.drawer)
        let sourceID = UUID()
        let fresh = try XCTUnwrap(final.dailyReset(sourceID: sourceID, target: nil))
        XCTAssertTrue(fresh.isActive)
        XCTAssertEqual(fresh.baselineID, sourceID)
        XCTAssertTrue(fresh.confirmed.isEmpty)
        XCTAssertNil(fresh.savedCollectionID)
        XCTAssertNil(fresh.after)
        XCTAssertNil(fresh.surface)
        XCTAssertNil(fresh.shelfSlot)
        XCTAssertEqual(fresh.reference?.image, final.after)
        XCTAssertEqual(fresh.stages.count, 2)
        XCTAssertTrue(fresh.stages.contains(where: { $0.title == "讲义" }))
        XCTAssertTrue(Set(fresh.stages.map(\.id)).isDisjoint(with: Set(final.stages.map(\.id))))
    }

    func testRawSnapshotExcludesOtherStoresAndKeepsSourceBytes() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = folder.appending(path: "SmartPawNest.store")
        for name in ["SmartPawNest.store", "SmartPawNest.store-wal", "Other.store", "Draft.json", "SmartPawNest.store.backup"] {
            try Data(name.utf8).write(to: folder.appending(path: name))
        }
        try FileManager.default.createDirectory(at: folder.appending(path: ".SmartPawNest_SUPPORT"), withIntermediateDirectories: true)
        let files = try RawStorageSnapshot.members(of: store)
        XCTAssertEqual(Set(files.map(\.lastPathComponent)), ["SmartPawNest.store", "SmartPawNest.store-wal", ".SmartPawNest_SUPPORT"])
        let bytes = try RawStorageSnapshot.archive(files)
        XCTAssertTrue(bytes.starts(with: [0x50, 0x4b, 0x03, 0x04]))
        XCTAssertEqual(try Data(contentsOf: store), Data("SmartPawNest.store".utf8))
        XCTAssertThrowsError(try RawStorageSnapshot.archive([]))
    }
}

extension UnifiedLibraryTests {
    func testWindowPurchasesPreserveSingleTransactionsThroughDeletionAndBackup() throws {
        let container = try memoryStore()
        let context = container.mainContext
        let (first, _) = try createFurnishedHome(context)
        let (second, _) = try createFurnishedHome(context)
        first.name = "一楼"
        first.rewardedTaskIDs = [UUID(), UUID(), UUID(), UUID()]
        first.growthSpent = 10 // No itemized records in an older store.
        XCTAssertTrue(GrowthBalance.upgrade(first, among: [first, second]))
        XCTAssertTrue(GrowthBalance.upgrade(first, among: [first, second]))
        XCTAssertFalse(GrowthBalance.upgrade(first, among: [first, second]))
        let entries = try first.windowUpgrades()
        XCTAssertEqual(entries.map(\.level), [2, 3])
        XCTAssertEqual(Set(entries.map(\.id)).count, 2)
        XCTAssertEqual(entries.map(\.spaceName), ["一楼", "一楼"])
        let sourceID = first.id
        first.name = "楼下"
        try context.save()
        try LocationChanges.remove(home: first, furniture: nil, transfer: nil, context: context)
        XCTAssertEqual(try second.windowUpgrades(), entries)
        XCTAssertEqual(second.growthSpent, 30)
        XCTAssertEqual(GrowthBalance.balance([second]), 10)
        let exported = try NestBackup.export(from: context)
        try NestBackup.restore(exported, in: context)
        let result = try XCTUnwrap(context.fetch(FetchDescriptor<HabitatRecord>()).first)
        XCTAssertEqual(try result.windowUpgrades(), entries)
        XCTAssertEqual(try result.windowUpgrades().first?.habitatID, sourceID)
        XCTAssertEqual(GrowthBalance.balance([result]), 10)
        var invalid = try JSONDecoder().decode(NestBackup.self, from: exported)
        invalid.habitats[0].purchases = try JSONEncoder().encode([entries[0], entries[0]])
        XCTAssertThrowsError(try invalid.validate())
        invalid.habitats[0].purchases = try JSONEncoder().encode(entries)
        invalid.habitats[0].growthSpent = 10
        XCTAssertThrowsError(try invalid.validate())
        invalid.habitats[0].purchases = nil
        XCTAssertNoThrow(try invalid.validate())
    }

    func testLinkedLocationUsesIdentityInsteadOfStaleLabelWhenEditing() throws {
        let container = try memoryStore()
        let (home, desk) = try createFurnishedHome(container.mainContext)
        let original = InventoryPlacement(habitat: home.id, room: desk.roomID, furniture: desk.id,
                                          slot: .deskUpper, location: "旧家 · 书桌")
        let changed = try XCTUnwrap(original.resolved(in: [home]))
        XCTAssertNotEqual(original.location, changed.location)
        XCTAssertTrue(original.isSamePlace(as: changed))
        var otherSlot = changed
        otherSlot.slot = .deskLower
        XCTAssertFalse(original.isSamePlace(as: otherSlot))
        XCTAssertFalse(original.isSamePlace(as: InventoryPlacement(location: changed.location)))
        XCTAssertFalse(InventoryPlacement(location: "右").isSamePlace(as: InventoryPlacement(location: "左")))
        XCTAssertTrue(InventoryPlacement(location: " 右 ").isSamePlace(as: InventoryPlacement(location: "右")))
    }
}
