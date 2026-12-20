import Foundation
import SwiftData
import XCTest
@testable import SmartPawNest

@MainActor
final class HabitatDomainTests: XCTestCase {
    private func room(
        id: UUID = UUID(), floorID: UUID,
        x: Int = 0, y: Int = 0, width: Int = 4, depth: Int = 4
    ) -> RoomUnit {
        RoomUnit(
            id: id, name: "测试房间", kind: .custom, floorID: floorID,
            x: x, y: y, width: width, depth: depth
        )
    }

    func testOverlapOnlyCountsOtherRoomsOnTheSameFloor() {
        let floor = UUID()
        let original = room(floorID: floor)
        let intersection = room(floorID: floor, x: 3, y: 3)
        XCTAssertTrue(RoomGeometry.overlaps(intersection, rooms: [original]))
        XCTAssertFalse(RoomGeometry.validate(intersection, rooms: [original]))

        let sharedEdge = room(floorID: floor, x: 4)
        let sharedCorner = room(floorID: floor, x: 4, y: 4)
        XCTAssertFalse(RoomGeometry.overlaps(sharedEdge, rooms: [original]))
        XCTAssertTrue(RoomGeometry.validate(sharedEdge, rooms: [original]))
        XCTAssertFalse(RoomGeometry.overlaps(sharedCorner, rooms: [original]))
        XCTAssertFalse(RoomGeometry.overlaps(original, rooms: [original]))
        XCTAssertFalse(RoomGeometry.overlaps(room(floorID: UUID()), rooms: [original]))

        let enclosing = room(floorID: floor, width: 12, depth: 12)
        XCTAssertTrue(RoomGeometry.overlaps(original, rooms: [enclosing]))
        XCTAssertTrue(RoomGeometry.overlaps(enclosing, rooms: [original]))
    }

    func testBoundsAndDimensionLimits() {
        let floor = UUID()
        XCTAssertTrue(RoomGeometry.validate(room(floorID: floor, width: 2, depth: 2), rooms: []))
        XCTAssertTrue(RoomGeometry.validate(room(floorID: floor, x: 28, y: 28, width: 12, depth: 12), rooms: []))
        XCTAssertTrue(RoomGeometry.validate(room(floorID: floor, x: 38, y: 38, width: 2, depth: 2), rooms: []))

        let invalid = [
            room(floorID: floor, x: -1),
            room(floorID: floor, y: -1),
            room(floorID: floor, x: 37),
            room(floorID: floor, y: 37),
            room(floorID: floor, width: 1),
            room(floorID: floor, depth: 1),
            room(floorID: floor, width: 13),
            room(floorID: floor, depth: 13),
            room(floorID: floor, x: Int.max),
            room(floorID: floor, width: Int.max)
        ]
        for candidate in invalid {
            XCTAssertFalse(RoomGeometry.validate(candidate, rooms: []), "Accepted \(candidate)")
        }
    }

    func testFindingFreePlacementAndExhaustedFloor() throws {
        let floor = UUID()
        let occupied = room(floorID: floor, width: 12, depth: 12)
        let candidate = try XCTUnwrap(RoomGeometry.firstAvailable(kind: .bedroom, floorID: floor, rooms: [occupied]))
        XCTAssertEqual(candidate.kind, .bedroom)
        XCTAssertEqual(candidate.floorID, floor)
        XCTAssertTrue(RoomGeometry.validate(candidate, rooms: [occupied]))

        var fullFloor: [RoomUnit] = []
        for y in stride(from: 0, to: 40, by: 10) {
            for x in stride(from: 0, to: 40, by: 10) {
                fullFloor.append(room(floorID: floor, x: x, y: y, width: 10, depth: 10))
            }
        }
        XCTAssertNil(RoomGeometry.firstAvailable(kind: .bathroom, floorID: floor, rooms: fullFloor))
        let anotherFloor = UUID()
        XCTAssertNotNil(RoomGeometry.firstAvailable(kind: .bathroom, floorID: anotherFloor, rooms: fullFloor))
    }

    func testEveryRoomTypeCanBePlacedAndNamesRemainDistinct() throws {
        let floor = UUID()
        for kind in RoomKind.allCases {
            let first = try XCTUnwrap(RoomGeometry.firstAvailable(kind: kind, floorID: floor, rooms: []))
            let second = try XCTUnwrap(RoomGeometry.firstAvailable(kind: kind, floorID: floor, rooms: [first]))
            XCTAssertTrue(RoomGeometry.validate(first, rooms: []))
            XCTAssertTrue(RoomGeometry.validate(second, rooms: [first]))
            XCTAssertNotEqual(first.id, second.id)
            XCTAssertNotEqual(first.name, second.name)
        }
    }

    func testTemplateCatalogHasValidGeometryAndFloorReferences() {
        var templateIDs = Set<String>()
        for kind in HabitatKind.allCases {
            let styles = kind == .home ? HomeStyle.allCases : [.apartment]
            for style in styles {
                let templates = SpaceTemplate.options(for: kind, style: style)
                XCTAssertFalse(templates.isEmpty)
                XCTAssertTrue(templates.contains { $0.layout.rooms.isEmpty })
                for template in templates {
                    XCTAssertTrue(templateIDs.insert(template.id).inserted)
                    XCTAssertEqual(template.kind, kind)
                    if kind == .home { XCTAssertEqual(template.homeStyle, style) }
                    let layout = template.layout
                    XCTAssertTrue(layout.isValid, "\(template.id): invalid layout")
                    let floorIDs = Set(layout.floors.map(\.id))
                    XCTAssertFalse(layout.floors.isEmpty)
                    XCTAssertEqual(floorIDs.count, layout.floors.count)
                    XCTAssertEqual(Set(layout.rooms.map(\.id)).count, layout.rooms.count)
                    for room in layout.rooms {
                        XCTAssertTrue(floorIDs.contains(room.floorID), "\(template.id): unknown floor")
                        XCTAssertTrue(RoomGeometry.validate(room, rooms: layout.rooms), "\(template.id): invalid room \(room.name)")
                    }
                }
            }
        }
        XCTAssertEqual(templateIDs.count, 16)
    }

    func testLoftTemplatesRetainBothFloorsEvenWhenEmpty() throws {
        let templates = SpaceTemplate.options(for: .home, style: .loft)
        XCTAssertEqual(templates.count, 2)
        for template in templates {
            XCTAssertEqual(template.layout.floors.count, 2)
        }
        let furnished = try XCTUnwrap(templates.first { !$0.layout.rooms.isEmpty })
        XCTAssertEqual(Set(furnished.layout.rooms.map(\.floorID)), Set(furnished.layout.floors.map(\.id)))
        let blank = try XCTUnwrap(templates.first { $0.layout.rooms.isEmpty })
        XCTAssertEqual(blank.layout.floors.map(\.name), ["一层", "二层"])
    }

    func testQuickRecipesKeepEverySelectedRoomAndValidGeometry() {
        for style in HomeStyle.allCases {
            for bedrooms in 0...4 {
                for livingRooms in 0...2 {
                    for bathrooms in 0...3 {
                        let recipe = QuickHomeRecipe(style: style, bedrooms: bedrooms, livingRooms: livingRooms, bathrooms: bathrooms)
                        let template = recipe.makeTemplate()
                        let rooms = template.layout.rooms
                        XCTAssertTrue(template.layout.isValid, "Invalid recipe \(template.id)")
                        XCTAssertEqual(rooms.filter { $0.kind == .bedroom }.count, bedrooms)
                        XCTAssertEqual(rooms.filter { $0.kind == .living }.count, livingRooms)
                        XCTAssertEqual(rooms.filter { $0.kind == .bathroom }.count, bathrooms)
                        XCTAssertEqual(rooms.filter { $0.kind == .kitchen }.count, bedrooms + livingRooms > 0 ? 1 : 0)
                        XCTAssertEqual(template.layout.floors.count, style == .loft ? 2 : 1)
                        XCTAssertEqual(template.id, recipe.makeTemplate().id)
                        XCTAssertTrue(rooms.allSatisfy { $0.x >= 6 && $0.y >= 6 })
                        XCTAssertLessThanOrEqual(rooms.map { $0.x + $0.width }.max() ?? 0, 34)
                        XCTAssertLessThanOrEqual(rooms.map { $0.y + $0.depth }.max() ?? 0, 34)
                    }
                }
            }
        }
    }

    func testQuickLoftSeparatesBedroomsAndAllowsBothFloorsEmpty() throws {
        let layout = QuickHomeRecipe(style: .loft, bedrooms: 4, livingRooms: 2, bathrooms: 3).makeTemplate().layout
        let lower = try XCTUnwrap(layout.floors.first)
        let upper = try XCTUnwrap(layout.floors.last)
        XCTAssertNotEqual(lower.id, upper.id)
        XCTAssertTrue(layout.rooms.filter { $0.kind == .bedroom }.allSatisfy { $0.floorID == upper.id })
        XCTAssertTrue(layout.rooms.filter { $0.kind != .bedroom }.allSatisfy { $0.floorID == lower.id })

        let blank = QuickHomeRecipe(style: .loft, bedrooms: 0, livingRooms: 0, bathrooms: 0).makeTemplate().layout
        XCTAssertTrue(blank.rooms.isEmpty)
        XCTAssertEqual(blank.floors.count, 2)
        XCTAssertTrue(blank.isValid)
    }

    func testQuickRecipeNonHomeStartsSmallAndClampsUntrustedCounts() {
        let dorm = QuickHomeRecipe(kind: .dorm, style: .loft, bedrooms: 4, livingRooms: 2, bathrooms: 3).makeTemplate()
        XCTAssertEqual(dorm.layout.rooms.filter { $0.kind == .bedroom }.count, 1)
        XCTAssertTrue(dorm.layout.rooms.contains { $0.name == "床下书桌" })
        XCTAssertTrue(dorm.layout.rooms.contains { $0.name == "床边墙面" })
        XCTAssertEqual(dorm.layout.scene?.kind, .dorm)
        XCTAssertEqual(dorm.layout.floors.count, 1)
        XCTAssertNil(dorm.homeStyle)
        var movedDorm = dorm.layout.rooms[0]
        movedDorm.x -= 1
        movedDorm.y -= 1
        XCTAssertTrue(RoomGeometry.validate(movedDorm, rooms: dorm.layout.rooms))
        let work = QuickHomeRecipe(kind: .workspace).makeTemplate()
        XCTAssertEqual(work.layout.rooms.filter { $0.kind == .workspace }.count, 1)
        XCTAssertTrue(work.layout.rooms.contains { $0.name == "桌边收纳" })
        XCTAssertTrue(work.layout.rooms.contains { $0.name == "桌边墙面" })
        XCTAssertEqual(work.layout.scene?.kind, .workspace)
        XCTAssertTrue(work.layout.isValid)
        var movedWork = work.layout.rooms[0]
        movedWork.x -= 1
        movedWork.y -= 1
        XCTAssertTrue(RoomGeometry.validate(movedWork, rooms: work.layout.rooms))

        let bounded = QuickHomeRecipe(bedrooms: Int.max, livingRooms: Int.min, bathrooms: Int.max).makeTemplate()
        XCTAssertTrue(bounded.layout.isValid)
        XCTAssertEqual(bounded.layout.rooms.filter { $0.kind == .bedroom }.count, 4)
        XCTAssertEqual(bounded.layout.rooms.filter { $0.kind == .living }.count, 0)
        XCTAssertEqual(bounded.layout.rooms.filter { $0.kind == .bathroom }.count, 3)
    }

    func testEveryDormMapRetainsItsPersonAndOwnEditableAreas() throws {
        for capacity in [4, 6, 8] {
            for bedStyle in DormBedStyle.allCases {
                for spot in 1...capacity {
                    let template = QuickHomeRecipe(
                        kind: .dorm, dormCapacity: capacity, bedStyle: bedStyle, selectedSpot: spot
                    ).makeTemplate()
                    let scene = try XCTUnwrap(template.layout.scene)
                    XCTAssertEqual(scene.dormCapacity, capacity)
                    XCTAssertEqual(scene.bedStyle, bedStyle)
                    XCTAssertEqual(scene.selectedSpot, spot)
                    XCTAssertEqual(scene.spotCount, capacity)
                    XCTAssertEqual(scene.bedFrameCount, bedStyle == .bunk ? capacity / 2 : capacity)
                    XCTAssertTrue(template.layout.isValid, template.id)
                    XCTAssertEqual(template.layout.rooms.filter { $0.kind == .bedroom }.count, 1)
                    XCTAssertTrue(template.layout.rooms.contains { $0.kind == .workspace })
                    XCTAssertTrue(template.layout.rooms.contains { $0.name == "床边墙面" })
                    XCTAssertEqual(template.layout.floors.count, 1)
                    if bedStyle == .loftDesk {
                        XCTAssertTrue(template.layout.rooms.contains { $0.name == "床下书桌" })
                    }
                }
            }
        }
        let upper = SceneConfiguration(kind: .dorm, dormCapacity: 6, bedStyle: .bunk, selectedSpot: 5)
        let lower = SceneConfiguration(kind: .dorm, dormCapacity: 6, bedStyle: .bunk, selectedSpot: 6)
        XCTAssertEqual(upper.spotTitle(for: upper.selectedSpot), "3号床架 · 上铺")
        XCTAssertEqual(lower.spotTitle(for: lower.selectedSpot), "3号床架 · 下铺")
        XCTAssertNotEqual(upper.summary, lower.summary)

        let bounded = QuickHomeRecipe(kind: .dorm, dormCapacity: Int.max, selectedSpot: Int.max).makeTemplate()
        XCTAssertEqual(bounded.layout.scene?.dormCapacity, 4)
        XCTAssertEqual(bounded.layout.scene?.selectedSpot, 4)
        XCTAssertTrue(bounded.layout.isValid)
    }

    func testWorkspaceMapsKeepAValidSelectedSeatWhenModelsChange() throws {
        for style in WorkspaceStyle.allCases {
            for spot in 1...style.spotCount {
                let template = QuickHomeRecipe(kind: .workspace, selectedSpot: spot, workspaceStyle: style).makeTemplate()
                let scene = try XCTUnwrap(template.layout.scene)
                XCTAssertEqual(scene.workspaceStyle, style)
                XCTAssertEqual(scene.selectedSpot, spot)
                XCTAssertEqual(scene.spotCount, style.spotCount)
                XCTAssertTrue(template.layout.isValid)
                XCTAssertNil(template.homeStyle)
                XCTAssertEqual(template.layout.rooms.filter { $0.kind == .workspace }.count, 1)
            }
        }
        let smaller = QuickHomeRecipe(kind: .workspace, selectedSpot: 6, workspaceStyle: .single).makeTemplate()
        XCTAssertEqual(smaller.layout.scene?.selectedSpot, 1)
        let negative = QuickHomeRecipe(kind: .workspace, selectedSpot: Int.min).makeTemplate()
        XCTAssertEqual(negative.layout.scene?.selectedSpot, 1)
    }

    func testOptionalHomeCornersPreserveOriginalModulesAndAlwaysFit() {
        for style in HomeStyle.allCases {
            for bedrooms in 0...4 {
                for livingRooms in 0...2 {
                    for bathrooms in 0...3 {
                        let base = QuickHomeRecipe(style: style, bedrooms: bedrooms, livingRooms: livingRooms, bathrooms: bathrooms)
                        let original = base.makeTemplate().layout
                        for options in 0..<8 {
                            var recipe = base
                            recipe.includesBalcony = options & 1 != 0
                            recipe.includesDining = options & 2 != 0
                            recipe.includesEntry = options & 4 != 0
                            let template = recipe.makeTemplate()
                            let layout = template.layout
                            XCTAssertTrue(layout.isValid, template.id)
                            XCTAssertEqual(layout.rooms.filter { $0.kind == .balcony }.count, recipe.includesBalcony ? 1 : 0)
                            XCTAssertEqual(layout.rooms.filter { $0.kind == .dining }.count, recipe.includesDining ? 1 : 0)
                            XCTAssertEqual(layout.rooms.filter { $0.kind == .hall }.count, recipe.includesEntry ? 1 : 0)
                            XCTAssertEqual(layout.rooms.count, original.rooms.count + options.nonzeroBitCount)
                            XCTAssertNil(layout.scene)
                            // Adding a corner must not rearrange the family's existing puzzle.
                            for (old, new) in zip(original.rooms, layout.rooms) {
                                XCTAssertEqual(old.name, new.name)
                                XCTAssertEqual(old.kind, new.kind)
                                XCTAssertEqual(old.x, new.x)
                                XCTAssertEqual(old.y, new.y)
                                XCTAssertEqual(old.width, new.width)
                                XCTAssertEqual(old.depth, new.depth)
                            }
                            if style == .loft {
                                XCTAssertTrue(layout.rooms.filter { [.balcony, .dining, .hall].contains($0.kind) }.allSatisfy { $0.floorID == layout.floors.first?.id })
                            }
                        }
                    }
                }
            }
        }
    }

    func testSceneChoiceSurvivesCopiesJSONAndLegacyLayoutsStillDecode() throws {
        let template = QuickHomeRecipe(kind: .dorm, dormCapacity: 8, bedStyle: .bunk, selectedSpot: 6).makeTemplate()
        let copied = template.layout.freshCopy()
        XCTAssertEqual(copied.scene, template.layout.scene)
        XCTAssertTrue(Set(copied.rooms.map(\.id)).isDisjoint(with: template.layout.rooms.map(\.id)))
        let encoded = try JSONEncoder().encode(copied)
        XCTAssertEqual(try JSONDecoder().decode(HabitatLayout.self, from: encoded), copied)
        let record = HabitatRecord(name: "我的宿舍", template: template)
        XCTAssertEqual(try record.decodedLayout().scene, template.layout.scene)

        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        object.removeValue(forKey: "scene")
        let legacy = try JSONDecoder().decode(HabitatLayout.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(legacy.scene)
        XCTAssertTrue(legacy.isValid)

        var invalid = copied
        invalid.scene?.selectedSpot = 99
        XCTAssertFalse(invalid.isValid)
        let invalidData = try JSONEncoder().encode(invalid)
        XCTAssertFalse(try JSONDecoder().decode(HabitatLayout.self, from: invalidData).isValid)
    }

    func testFreshCopyReplacesAllIdentitiesAndPreservesRoomProperties() throws {
        let original = try XCTUnwrap(SpaceTemplate.options(for: .home, style: .loft).first).layout
        let copy = original.freshCopy()
        XCTAssertEqual(copy.rooms.count, original.rooms.count)
        XCTAssertEqual(copy.floors.count, original.floors.count)
        XCTAssertTrue(Set(copy.rooms.map(\.id)).isDisjoint(with: original.rooms.map(\.id)))
        XCTAssertTrue(Set(copy.floors.map(\.id)).isDisjoint(with: original.floors.map(\.id)))
        for (oldFloor, newFloor) in zip(original.floors, copy.floors) {
            XCTAssertEqual(oldFloor.name, newFloor.name)
            let oldRooms = original.rooms.filter { $0.floorID == oldFloor.id }
            let newRooms = copy.rooms.filter { $0.floorID == newFloor.id }
            XCTAssertEqual(oldRooms.count, newRooms.count)
            for (oldRoom, newRoom) in zip(oldRooms, newRooms) {
                var expected = oldRoom
                expected.id = newRoom.id
                expected.floorID = newFloor.id
                XCTAssertEqual(expected, newRoom)
            }
        }
    }

    func testFurnitureIdentityFollowsFreshRoomCopiesAndLegacyLayoutsDecodeEmpty() throws {
        let floor = FloorUnit(name: "一层")
        let sourceRoom = room(floorID: floor.id, width: 8, depth: 8)
        let cabinet = try XCTUnwrap(FurnitureGeometry.firstAvailable(kind: .cabinet, room: sourceRoom, placements: []))
        var layout = HabitatLayout(rooms: [sourceRoom], floors: [floor], furniture: [cabinet])
        XCTAssertTrue(layout.isValid)

        let copy = layout.freshCopy()
        let copiedCabinet = try XCTUnwrap(copy.furniture?.first)
        XCTAssertNotEqual(copiedCabinet.id, cabinet.id)
        XCTAssertNotEqual(copiedCabinet.roomID, cabinet.roomID)
        XCTAssertEqual(copiedCabinet.roomID, copy.rooms.first?.id)
        XCTAssertTrue(copy.isValid)

        let data = try JSONEncoder().encode(layout)
        XCTAssertEqual(try JSONDecoder().decode(HabitatLayout.self, from: data), layout)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "furniture")
        let legacy = try JSONDecoder().decode(HabitatLayout.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(legacy.furniture)
        XCTAssertTrue(legacy.isValid)
        layout.furniture = []
        XCTAssertTrue(layout.isValid)
    }

    func testFurniturePlacementRespectsRoomBoundsAndOtherFurniture() throws {
        let floor = FloorUnit(name: "一层")
        let room = room(floorID: floor.id, width: 8, depth: 8)
        let desk = try XCTUnwrap(FurnitureGeometry.firstAvailable(kind: .desk, room: room, placements: []))
        XCTAssertTrue(FurnitureGeometry.validate(desk, room: room, placements: [desk]))
        XCTAssertNil(FurnitureGeometry.moved(desk, x: -1, z: desk.z, room: room, placements: [desk]))
        let overlapping = try XCTUnwrap(FurnitureGeometry.firstAvailable(kind: .cabinet, room: room, placements: [desk]))
        XCTAssertFalse(abs(overlapping.x - desk.x) < (overlapping.width + desk.width) / 2 + 0.03 &&
                       abs(overlapping.z - desk.z) < (overlapping.depth + desk.depth) / 2 + 0.03)
        XCTAssertNil(FurnitureGeometry.moved(overlapping, x: desk.x, z: desk.z, room: room, placements: [desk, overlapping]))
        // A long edge placed against the wall needs room before turning.
        XCTAssertNil(FurnitureGeometry.rotated(overlapping, room: room, placements: [desk, overlapping]))
        let centered = try XCTUnwrap(FurnitureGeometry.moved(overlapping, x: 4, z: 4, room: room, placements: [desk, overlapping]))
        let rotated = try XCTUnwrap(FurnitureGeometry.rotated(centered, room: room, placements: [desk, centered]))
        XCTAssertEqual(rotated.rotation, 1)
        XCTAssertEqual(rotated.id, overlapping.id)
        XCTAssertTrue(FurnitureGeometry.validate(rotated, room: room, placements: [desk, rotated]))
    }

    func testJSONRoundTripAndCorruptionAreExplicit() throws {
        let template = try XCTUnwrap(SpaceTemplate.options(for: .home, style: .loft).first)
        let record = HabitatRecord(name: "我的家", template: template)
        let layout = try record.decodedLayout()
        let data = try JSONEncoder().encode(layout)
        XCTAssertEqual(try JSONDecoder().decode(HabitatLayout.self, from: data), layout)

        let anotherRecord = HabitatRecord(name: "另一个家", template: template)
        XCTAssertNotEqual(record.id, anotherRecord.id)
        XCTAssertTrue(Set(layout.rooms.map(\.id)).isDisjoint(with: try anotherRecord.decodedLayout().rooms.map(\.id)))

        let corruptedData = Data("{broken layout".utf8)
        record.layoutData = corruptedData
        XCTAssertThrowsError(try record.decodedLayout())
        XCTAssertEqual(record.layoutData, corruptedData)
    }

    func testDecodableInvalidLayoutsAreRejectedBeforeRendering() throws {
        let floor = FloorUnit(name: "一层")
        let valid = HabitatLayout(rooms: [room(floorID: floor.id)], floors: [floor])
        XCTAssertTrue(valid.isValid)
        XCTAssertTrue(HabitatLayout(rooms: [], floors: [floor]).isValid)
        XCTAssertFalse(HabitatLayout(rooms: [], floors: []).isValid)

        var invalidLayouts = [
            HabitatLayout(rooms: valid.rooms, floors: []),
            HabitatLayout(rooms: valid.rooms, floors: [floor, floor]),
            HabitatLayout(rooms: [valid.rooms[0], valid.rooms[0]], floors: [floor]),
            HabitatLayout(rooms: [room(floorID: UUID())], floors: [floor]),
            HabitatLayout(rooms: [room(floorID: floor.id, x: Int.max)], floors: [floor]),
            HabitatLayout(rooms: [room(floorID: floor.id, y: Int.min)], floors: [floor]),
            HabitatLayout(rooms: [room(floorID: floor.id, width: Int.max)], floors: [floor]),
            HabitatLayout(rooms: [room(floorID: floor.id, depth: Int.max)], floors: [floor]),
            HabitatLayout(rooms: [room(floorID: floor.id, width: -1)], floors: [floor]),
            HabitatLayout(rooms: [room(floorID: floor.id), room(floorID: floor.id, x: 1)], floors: [floor])
        ]
        // Invalid neighbour geometry must be rejected before examining intersections.
        invalidLayouts.append(HabitatLayout(rooms: [
            room(floorID: floor.id), room(floorID: floor.id, x: Int.max, width: Int.max)
        ], floors: [floor]))
        for original in invalidLayouts {
            let decoded = try JSONDecoder().decode(HabitatLayout.self, from: JSONEncoder().encode(original))
            XCTAssertEqual(decoded, original)
            XCTAssertFalse(decoded.isValid, "Accepted a decodable but invalid layout: \(decoded)")
        }
    }

    func testUpdatingLayoutKeepsTheHabitatIdentity() throws {
        let template = try XCTUnwrap(SpaceTemplate.options(for: .dorm, style: .apartment).first)
        let record = HabitatRecord(name: "我的宿舍", template: template)
        let id = record.id
        let createdAt = record.createdAt
        var partial = try record.decodedLayout()
        partial.rooms.removeAll()
        try record.updateLayout(partial)
        XCTAssertEqual(record.id, id)
        XCTAssertEqual(record.createdAt, createdAt)
        XCTAssertGreaterThanOrEqual(record.updatedAt, createdAt)
        XCTAssertEqual(try record.decodedLayout(), partial)
    }

    func testLocalStoreReopensEmptyAndPartiallyBuiltHabitats() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("HabitatDomainTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appendingPathComponent("habitats.store")
        let blankTemplate = try XCTUnwrap(SpaceTemplate.options(for: .home, style: .loft).first { $0.layout.rooms.isEmpty })
        var savedLayouts: [UUID: HabitatLayout] = [:]

        do {
            let configuration = ModelConfiguration(url: storeURL, cloudKitDatabase: .none)
            let container = try ModelContainer(for: HabitatRecord.self, configurations: configuration)
            let context = ModelContext(container)
            let empty = HabitatRecord(name: "先留个位置", template: blankTemplate)
            let partial = HabitatRecord(name: "只搭好一间", template: blankTemplate)
            var partialLayout = try partial.decodedLayout()
            let firstFloor = try XCTUnwrap(partialLayout.floors.first)
            partialLayout.rooms = [try XCTUnwrap(RoomGeometry.firstAvailable(kind: .bedroom, floorID: firstFloor.id, rooms: []))]
            try partial.updateLayout(partialLayout)
            context.insert(empty)
            context.insert(partial)
            savedLayouts[empty.id] = try empty.decodedLayout()
            savedLayouts[partial.id] = partialLayout
            try context.save()
        }

        do {
            let configuration = ModelConfiguration(url: storeURL, cloudKitDatabase: .none)
            let reopened = try ModelContainer(for: HabitatRecord.self, configurations: configuration)
            let context = ModelContext(reopened)
            let records = try context.fetch(FetchDescriptor<HabitatRecord>())
            XCTAssertEqual(records.count, 2)
            for record in records {
                XCTAssertEqual(record.kind, .home)
                XCTAssertEqual(record.homeStyle, .loft)
                let layout = try record.decodedLayout()
                XCTAssertEqual(layout, savedLayouts[record.id])
                XCTAssertEqual(layout.floors.count, 2)
                XCTAssertTrue(layout.rooms.count == 0 || layout.rooms.count == 1)
                let upstairs = try XCTUnwrap(layout.floors.last)
                XCTAssertTrue(layout.rooms.filter { $0.floorID == upstairs.id }.isEmpty)
            }
        }
    }
}
