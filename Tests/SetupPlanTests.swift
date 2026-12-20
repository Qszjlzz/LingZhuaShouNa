import Foundation
import SwiftUI
import XCTest
@testable import SmartPawNest

@MainActor
final class SetupPlanTests: XCTestCase {
    func testLaunchSurfaceAndAccentMatchBothAppearanceModes() throws {
        let config = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "UILaunchScreen") as? [String: Any])
        XCTAssertEqual(config["UIColorName"] as? String, "NestLaunchCanvas")
        for (name, expected) in [("NestLaunchCanvas", NestStyle.canvas), ("AccentColor", NestStyle.accent)] {
            let color = try XCTUnwrap(UIColor(named: name))
            for mode in [UIUserInterfaceStyle.light, .dark] {
                let traits = UITraitCollection(userInterfaceStyle: mode)
                let actual = try XCTUnwrap(color.resolvedColor(with: traits).cgColor.components)
                let standard = try XCTUnwrap(UIColor(expected).resolvedColor(with: traits).cgColor.components)
                XCTAssertEqual(actual.count, standard.count)
                for (a, b) in zip(actual, standard) { XCTAssertEqual(a, b, accuracy: 0.004) }
            }
        }
    }

    func testHomeExchangeChangesFloorAndRetainsRoomSizeAfterSaving() throws {
        let recipe = QuickHomeRecipe(style: .loft)
        var plan = SetupPlan()
        let layout = plan.template(for: recipe).layout
        let a = try XCTUnwrap(layout.rooms.first)
        let b = try XCTUnwrap(layout.rooms.last)
        XCTAssertNotEqual(a.floorID, b.floorID)
        plan.sizes[a.name] = 150
        plan.exchange(a.name, b.name, in: layout)
        let saved = HabitatRecord(name: "家", template: plan.template(for: recipe))
        let restored = try saved.decodedLayout()
        XCTAssertTrue(restored.isValid)
        XCTAssertEqual(restored.rooms.first?.name, b.name)
        XCTAssertEqual(restored.rooms.last?.name, a.name)
        XCTAssertEqual(restored.rooms.last?.floorID, restored.floors.last?.id)
        XCTAssertEqual(restored.rooms.last?.width, 12)
        XCTAssertTrue((restored.furniture ?? []).isEmpty)
        let roundTrip = try JSONDecoder().decode(SetupPlan.self, from: JSONEncoder().encode(plan))
        XCTAssertEqual(roundTrip, plan)
    }

    func testActualLayoutShowsEveryConfirmedPlacementOnJustTheCurrentFloor() throws {
        var layout = SetupPlan().template(for: QuickHomeRecipe(style: .loft)).layout
        let first = try XCTUnwrap(layout.floors.first)
        let rooms = layout.rooms.filter { $0.floorID == first.id }
        let room = try XCTUnwrap(rooms.first)
        let upstairs = try XCTUnwrap(layout.rooms.last)
        XCTAssertNotEqual(room.floorID, upstairs.floorID)
        XCTAssertTrue(layout.placements(in: rooms).isEmpty)
        let desk = FurniturePlacement(roomID: room.id, kind: .desk, x: 2, z: 1)
        var cabinet = FurniturePlacement(roomID: room.id, kind: .cabinet, x: 5, z: 3)
        cabinet.rotation = 1
        let bed = FurniturePlacement(roomID: upstairs.id, kind: .bed, x: 2, z: 2)
        layout.furniture = [desk, bed, cabinet]
        XCTAssertTrue(layout.isValid)
        XCTAssertEqual(layout.placements(in: rooms), [desk, cabinet])
        XCTAssertEqual(layout.placements(in: [upstairs]), [bed])
        XCTAssertTrue(layout.placements(in: []).isEmpty)
    }

    func testConfigurableRoomCountsAndExtremeSizesFitWithoutCollisions() {
        for level in [HomeStyle.apartment, .loft] {
            for bed in 0...4 {
                for living in 0...3 {
                    for bath in 0...3 {
                        let recipe = QuickHomeRecipe(style: level, bedrooms: bed, livingRooms: living,
                            bathrooms: bath, includesBalcony: true, includesDining: true, includesEntry: true)
                        let names = recipe.makeTemplate().layout.rooms.map(\.name)
                        let order = Array(names.reversed())
                        let plan = SetupPlan(order: order, sizes: Dictionary(uniqueKeysWithValues: names.enumerated().map {
                            ($0.element, $0.offset.isMultiple(of: 2) ? 150 : 65)
                        }))
                        let layout = plan.template(for: recipe).layout
                        XCTAssertTrue(layout.isValid, "\(bed),\(living),\(bath)")
                        XCTAssertEqual(layout.rooms.map(\.name), order)
                    }
                }
            }
        }
    }

    func testAllDormPositionsAndModelCoordinates() throws {
        var positions = 0
        for capacity in [4, 6, 8] {
            for style in DormBedStyle.allCases {
                for spot in 1...capacity {
                    let recipe = QuickHomeRecipe(kind: .dorm, dormCapacity: capacity, bedStyle: style, selectedSpot: spot)
                    let value = try XCTUnwrap(recipe.sceneConfiguration)
                    let map = try XCTUnwrap(DormIllustration.maps[value.dormModel])
                    XCTAssertEqual(map.count, value.bedFrameCount)
                    let bed = map[value.bedFrame - 1]
                    XCTAssertEqual(bed.point.count, 2)
                    XCTAssertEqual(bed.corners.count, 4)
                    XCTAssertTrue((bed.point + bed.corners.flatMap { $0 }).allSatisfy { (0...100).contains($0) })
                    XCTAssertEqual(value.adjustedSpot(capacity: capacity, style: style), spot)
                    XCTAssertNotNil(UIImage(named: "Dorm-" + value.dormModel))
                    XCTAssertEqual(try HabitatRecord(name: "宿舍", template: recipe.makeTemplate()).decodedLayout().scene, value)
                    for next in [4, 6, 8] {
                        for newStyle in DormBedStyle.allCases {
                            let newSpot = value.adjustedSpot(capacity: next, style: newStyle)
                            XCTAssertTrue((1...next).contains(newSpot))
                            if style == .bunk && newStyle == .bunk { XCTAssertEqual(newSpot % 2, spot % 2) }
                        }
                    }
                    positions += 1
                }
            }
        }
        XCTAssertEqual(positions, 54)
    }

    func testAllWorkShapesAndScreensHaveDistinctAssetsAndRestore() throws {
        var models = Set<String>()
        for shape in DesktopShape.allCases {
            for screen in DesktopScreen.allCases {
                let recipe = QuickHomeRecipe(kind: .workspace, workspaceStyle: .single, desktopShape: shape, desktopScreen: screen)
                let layout = try HabitatRecord(name: "工位", template: recipe.makeTemplate()).decodedLayout()
                let scene = try XCTUnwrap(layout.scene)
                XCTAssertEqual(scene.desktopShape, shape)
                XCTAssertEqual(scene.desktopScreen, screen)
                XCTAssertNotNil(UIImage(named: scene.workModel))
                XCTAssertTrue(layout.isValid)
                XCTAssertTrue((layout.furniture ?? []).isEmpty)
                models.insert(scene.workModel)
            }
        }
        XCTAssertEqual(models.count, 18)
    }

    func testEarlierSceneConfigurationPreservesSeatAndReadsWithoutDeskFields() throws {
        let bytes = Data(#"{"kind":"workspace","dormCapacity":4,"bedStyle":"loftDesk","selectedSpot":6,"workspaceStyle":"sharedSix"}"#.utf8)
        let old = try JSONDecoder().decode(SceneConfiguration.self, from: bytes)
        XCTAssertNil(old.desktopShape)
        XCTAssertEqual(old.selectedSpot, 6)
        XCTAssertEqual(old.summary, "六人长桌 · 6号工位")
        XCTAssertTrue(old.isValid)
    }
}
