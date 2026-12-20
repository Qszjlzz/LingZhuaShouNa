import XCTest
@testable import SmartPawNest

final class FurniturePlacementTests: XCTestCase {
    func testLegacyLayoutWithoutFurnitureStillDecodes() throws {
        let layout = QuickHomeRecipe().makeTemplate().layout
        let data = try JSONEncoder().encode(layout)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        json.removeValue(forKey: "furniture")
        let decoded = try JSONDecoder().decode(HabitatLayout.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertTrue(decoded.isValid)
        XCTAssertNil(decoded.furniture)
        XCTAssertEqual(decoded.rooms, layout.rooms)
    }

    func testMovingAndTurningKeepStorageIdentityAndRejectOverlap() throws {
        let room = RoomUnit(name: "客厅", kind: .living, floorID: UUID(), x: 0, y: 0, width: 8, depth: 7)
        let first = try XCTUnwrap(FurnitureGeometry.firstAvailable(kind: .cabinet, room: room, placements: []))
        let second = try XCTUnwrap(FurnitureGeometry.firstAvailable(kind: .desk, room: room, placements: [first]))
        let moved = try XCTUnwrap(FurnitureGeometry.moved(first, x: 4, z: 4, room: room, placements: [first, second]))
        XCTAssertEqual(moved.id, first.id)
        XCTAssertEqual(moved.roomID, first.roomID)
        let turned = try XCTUnwrap(FurnitureGeometry.rotated(moved, room: room, placements: [moved, second]))
        XCTAssertEqual(turned.id, first.id)
        XCTAssertEqual(turned.rotation, 1)
        XCTAssertNil(FurnitureGeometry.moved(first, x: second.x, z: second.z, room: room, placements: [first, second]))
        XCTAssertNil(FurnitureGeometry.moved(first, x: -1, z: 1, room: room, placements: [first]))
        XCTAssertNil(FurnitureGeometry.moved(first, x: .nan, z: 1, room: room, placements: [first]))
    }

    func testFreshCopyRemapsFurnitureAndRoomTogether() throws {
        var original = QuickHomeRecipe().makeTemplate().layout
        let room = try XCTUnwrap(original.rooms.first)
        let furniture = try XCTUnwrap(FurnitureGeometry.firstAvailable(kind: .wardrobe, room: room, placements: []))
        original.furniture = [furniture]
        XCTAssertTrue(original.isValid)
        let copy = original.freshCopy()
        let newFurniture = try XCTUnwrap(copy.furniture?.first)
        XCTAssertTrue(copy.isValid)
        XCTAssertNotEqual(newFurniture.id, furniture.id)
        XCTAssertNotEqual(newFurniture.roomID, furniture.roomID)
        XCTAssertEqual(newFurniture.roomID, copy.rooms.first?.id)
        XCTAssertEqual(newFurniture.kind, furniture.kind)
    }
}
