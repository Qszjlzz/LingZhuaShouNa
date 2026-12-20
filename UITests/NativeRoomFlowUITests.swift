import XCTest

final class NativeRoomFlowUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor
    func testRemovingFurniturePreservesInventoryAsPending() throws {
        let app = XCUIApplication(bundleIdentifier: "com.qszjlzz.smartpaw.nest")
        app.launchArguments = ["--ui-testing", "--reset-ui-testing-store", "--seed-desk-room", "--seed-linked-item"]
        app.launch()
        let home = records(prefix: "space-", in: app).firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 10)); home.tap()
        let furniture = furnitureButtons(in: app).firstMatch
        XCTAssertTrue(furniture.waitForExistence(timeout: 8)); furniture.tap()
        tap("remove-furniture", in: app)
        tap("review-removal", in: app)
        let confirmation = app.buttons["确认移除"].firstMatch
        XCTAssertTrue(confirmation.waitForExistence(timeout: 12))
        confirmation.tap()
        XCTAssertTrue(app.buttons["empty-room-add-furniture"].waitForExistence(timeout: 8))
        app.terminate(); app.launchArguments = ["--ui-testing"]; app.launch()
        let restored = records(prefix: "space-", in: app).firstMatch
        XCTAssertTrue(restored.waitForExistence(timeout: 10)); restored.tap()
        XCTAssertTrue(app.buttons["empty-room-add-furniture"].waitForExistence(timeout: 8))
        selectTab("物品", in: app)
        tap("pending-items-filter", in: app)
        let item = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "item-", "Pending Notebook")).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 8)); assertContent(["待归位"], of: item)
    }

    @MainActor
    func testWardrobeSlotSavesAndLocatesAfterRelaunch() async throws {
        let app = freshApp()
        tap("environment-home", in: app); tap("onboarding-next", in: app); tap("onboarding-next", in: app); tap("confirm-layout", in: app); tap("create-space", in: app)
        assertEmptyNativeRoom(in: app)
        let bedroom = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "house-room-", "主卧")).firstMatch
        XCTAssertTrue(bedroom.waitForExistence(timeout: 8)); bedroom.tap()
        tap("add-furniture", in: app); tap("add-furniture-wardrobe", in: app)
        tap("save-furniture", in: app)
        tap("open-furniture-storage", in: app)
        XCTAssertTrue(app.buttons["wardrobe-3d-door-double"].waitForExistence(timeout: 12))
        tap("wardrobe-3d-door-double", in: app); tap("wardrobe-3d-slot-hanging", in: app)
        XCTAssertTrue(app.buttons["wardrobe-3d-slot-hanging"].isSelected)
        XCTAssertTrue(app.buttons["wardrobe-add-item"].wait(for: \.isHittable, toEqual: true, timeout: 8))
        XCTAssertEqual(records(prefix: "wardrobe-item-", in: app).count, 0)
        try await Task.sleep(for: .seconds(1))
        try capture("P13-wardrobe", in: app)
        tap("wardrobe-add-item", in: app)
        let name = app.textFields["item-name"]; XCTAssertTrue(name.waitForExistence(timeout: 8)); name.tap(); name.typeText("Cotton Shirt")
        tap("save-item", in: app)
        XCTAssertTrue(app.buttons["wardrobe-add-item"].waitForExistence(timeout: 8))
        app.terminate(); app.launchArguments = ["--ui-testing"]; app.launch()
        selectTab("物品", in: app)
        let item = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "item-", "Cotton Shirt")).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 8)); assertContent(["挂衣区"], of: item); item.tap()
        tap("locate-item", in: app)
        XCTAssertTrue(app.buttons["wardrobe-add-item"].waitForExistence(timeout: 10))
        let hanging = app.buttons["wardrobe-3d-slot-hanging"]
        XCTAssertTrue(hanging.isSelected)
        let shirt = records(prefix: "wardrobe-item-", in: app).firstMatch
        XCTAssertTrue(shirt.waitForExistence(timeout: 12))
        XCTAssertTrue(shirt.label.contains("Cotton Shirt"))
        for control in [hanging, app.buttons["wardrobe-add-item"], shirt] {
            XCTAssertTrue(control.wait(for: \.isHittable, toEqual: true, timeout: 12))
            XCTAssertLessThanOrEqual(control.frame.maxY, app.tabBars.firstMatch.frame.minY + 1)
        }
        try await Task.sleep(for: .seconds(1))
        attachWardrobeScreenshot("P15-wardrobe", app: app)
        let other = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'wardrobe-3d-slot-' AND identifier != 'wardrobe-3d-slot-hanging'")).firstMatch
        XCTAssertTrue(other.isHittable)
        other.tap()
        XCTAssertTrue(shirt.waitForNonExistence(timeout: 8))
        hanging.tap()
        XCTAssertTrue(shirt.waitForExistence(timeout: 8))
        tap("wardrobe-furniture-items", in: app)
        let all = app.buttons["storage-slot-all"]
        XCTAssertTrue(all.waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["storage-slot-wardrobe-hanging"].isSelected)
        tap("wardrobe-door-left", in: app)
        XCTAssertTrue(all.isSelected)
        XCTAssertTrue(records(prefix: "stored-item-", in: app).firstMatch.label.contains("Cotton Shirt"))
        tap("storage-done", in: app)
        XCTAssertTrue(app.buttons["wardrobe-add-item"].waitForNonExistence(timeout: 8))
        XCTAssertFalse(hanging.isSelected)
        hanging.tap()
        XCTAssertTrue(shirt.waitForExistence(timeout: 8))
        shirt.tap()
        assertContent(["衣柜", "挂衣区"], of: element("item-detail-location", in: app))
    }

    @MainActor
    func testDeskVisualStateSequence() async throws {
        let app = XCUIApplication(bundleIdentifier: "com.qszjlzz.smartpaw.nest")
        app.launchArguments = ["--ui-testing", "--reset-ui-testing-store", "--seed-desk-room"]
        app.launch()
        let home = records(prefix: "space-", in: app).firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 14))
        home.tap()
        let scene = element("native-room-scene", in: app)
        XCTAssertTrue(scene.waitForExistence(timeout: 12))
        try await Task.sleep(for: .seconds(2))
        attachWardrobeScreenshot("visual-00-room", app: app)
        scene.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.45)).tap()
        XCTAssertTrue(app.buttons["desk-back-to-room"].waitForExistence(timeout: 8))
        try await Task.sleep(for: .seconds(3))
        attachWardrobeScreenshot("visual-01-desk", app: app)
        scene.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.51)).tap()
        assertContent(["上抽屉"], of: app.buttons["desk-add-item"])
        try await Task.sleep(for: .seconds(3))
        attachWardrobeScreenshot("visual-02-upper", app: app)
        scene.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.575)).tap()
        XCTAssertTrue(app.buttons["desk-add-item"].waitForNonExistence(timeout: 8))
        try await Task.sleep(for: .seconds(2))
        attachWardrobeScreenshot("visual-03-closed", app: app)
        scene.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.55)).tap()
        assertContent(["下抽屉"], of: app.buttons["desk-add-item"])
        try await Task.sleep(for: .seconds(3))
        attachWardrobeScreenshot("visual-04-lower", app: app)
        tap("desk-back-to-room", in: app)
        XCTAssertTrue(app.buttons["desk-back-to-room"].waitForNonExistence(timeout: 8))
        try await Task.sleep(for: .seconds(3))
        attachWardrobeScreenshot("visual-05-room", app: app)
        let selected = element("selected-furniture", in: app)
        let placement = try XCTUnwrap(selected.value as? String)
        assertContent(["立体房间"], of: scene)
        scene.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.45)).tap()
        XCTAssertTrue(app.buttons["desk-back-to-room"].waitForExistence(timeout: 8))
        try await Task.sleep(for: .seconds(1))
        XCTAssertFalse(app.buttons["desk-add-item"].exists)
        assertContent(["抽屉已关闭"], of: scene)
        attachWardrobeScreenshot("visual-06-reopened", app: app)
        tap("desk-back-to-room", in: app)
        XCTAssertTrue(selected.waitForExistence(timeout: 10))
        XCTAssertEqual(selected.value as? String, placement)
    }

    @MainActor
    func testDeskDrawerRespondsToModelTapAndKeepsSavedItem() async throws {
        let app = XCUIApplication(bundleIdentifier: "com.qszjlzz.smartpaw.nest")
        app.launchArguments = ["--ui-testing", "--reset-ui-testing-store", "--seed-desk-room"]
        app.launch()
        app.launchArguments = ["--ui-testing"]
        let home = records(prefix: "space-", in: app).firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 14))
        home.tap()
        let desk = furnitureButtons(in: app).firstMatch
        XCTAssertTrue(desk.waitForExistence(timeout: 12))
        let deskID = String(desk.identifier.dropFirst("furniture-".count))

        let scene = element("native-room-scene", in: app)
        XCTAssertTrue(scene.waitForExistence(timeout: 12))
        try await Task.sleep(for: .seconds(2))
        attachWardrobeScreenshot("desk-00-room", app: app)
        scene.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.45)).tap()
        XCTAssertTrue(app.buttons["desk-back-to-room"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["desk-add-item"].exists)
        XCTAssertFalse(app.navigationBars.firstMatch.isHittable)
        XCTAssertFalse(app.tabBars.firstMatch.isHittable)
        try await Task.sleep(for: .seconds(2))
        attachWardrobeScreenshot("desk-01-closed", app: app)

        scene.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.51)).tap()
        let add = app.buttons["desk-add-item"]
        assertContent(["上抽屉"], of: add)
        try await Task.sleep(for: .seconds(1))
        attachWardrobeScreenshot("desk-02-open", app: app)
        add.tap()
        let name = app.textFields["item-name"]
        makeHittable(name, in: app)
        name.tap()
        name.typeText("Notebook")
        let entered = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "Notebook"), object: name)
        XCTAssertEqual(XCTWaiter.wait(for: [entered], timeout: 15), .completed)
        assertContent(["书桌", "上抽屉"], of: element("item-location-picker", in: app))
        tap("save-item", in: app)
        XCTAssertTrue(app.buttons["desk-back-to-room"].waitForExistence(timeout: 8))
        assertContent(["上抽屉已打开", "1 件物品"], of: scene)
        try await Task.sleep(for: .seconds(2))
        attachWardrobeScreenshot("desk-03-saved", app: app)

        tap("desk-back-to-room", in: app)
        XCTAssertTrue(app.buttons["desk-back-to-room"].waitForNonExistence(timeout: 8))
        let selection = element("selected-furniture", in: app)
        XCTAssertTrue(selection.waitForExistence(timeout: 5))
        let placement = try XCTUnwrap(selection.value as? String).split(separator: "|")
        XCTAssertEqual(placement.count, 4)
        XCTAssertEqual(String(placement[0]), deskID)
        XCTAssertEqual(try XCTUnwrap(Double(placement[1])), 3.85, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(Double(placement[2])), 1.25, accuracy: 0.001)
        XCTAssertEqual(Int(placement[3]), 0)
        try await Task.sleep(for: .seconds(1))
        attachWardrobeScreenshot("desk-05-returned-room", app: app)
        selectTab("物品", in: app)
        let item = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "item-", "Notebook")).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 8))
        assertContent(["Notebook", "上抽屉"], of: item)
        let identifier = item.identifier
        app.terminate(); app.launch()
        selectTab("物品", in: app)
        assertContent(["Notebook", "上抽屉"], of: app.buttons[identifier])
    }

    @MainActor
    func testLowerDrawerStoresAndLocatesAfterRelaunch() async throws {
        let app = XCUIApplication(bundleIdentifier: "com.qszjlzz.smartpaw.nest")
        app.launchArguments = ["--ui-testing", "--reset-ui-testing-store", "--seed-desk-room"]
        app.launch()
        let home = records(prefix: "space-", in: app).firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 15))
        home.tap()
        let scene = element("native-room-scene", in: app)
        XCTAssertTrue(scene.waitForExistence(timeout: 15))
        try await Task.sleep(for: .seconds(2))
        scene.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.45)).tap()
        XCTAssertTrue(app.buttons["desk-back-to-room"].waitForExistence(timeout: 12))
        try await Task.sleep(for: .seconds(2))
        scene.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.55)).tap()
        assertContent(["下抽屉"], of: app.buttons["desk-add-item"])
        assertContent(["下抽屉已打开", "0 件物品"], of: scene)
        try await Task.sleep(for: .seconds(2))
        try capture("P13-lower", in: app)
        tap("desk-add-item", in: app)
        enter("Ruler", in: app.textFields["item-name"], app: app)
        assertContent(["书桌", "下抽屉"], of: element("item-location-picker", in: app))
        tap("save-item", in: app)
        XCTAssertTrue(app.buttons["desk-back-to-room"].waitForExistence(timeout: 12))
        assertContent(["下抽屉已打开", "1 件物品"], of: scene)
        app.terminate()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        selectTab("物品", in: app)
        let item = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "item-", "Ruler")).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 12))
        assertContent(["书桌", "下抽屉"], of: item)
        let recordID = String(item.identifier.dropFirst("item-".count))
        item.tap()
        assertContent(["书桌", "下抽屉"], of: element("item-detail-location", in: app))
        try capture("P26-lower", in: app)
        tap("locate-item", in: app)
        XCTAssertTrue(app.buttons["desk-add-item"].waitForExistence(timeout: 15))
        assertContent(["下抽屉已打开", "1 件物品"], of: scene)
        try await Task.sleep(for: .seconds(2))
        tap("desk-legacy-items", in: app)
        let lower = app.buttons["storage-slot-desk-lower"]
        XCTAssertTrue(lower.waitForExistence(timeout: 10))
        XCTAssertTrue(lower.isSelected)
        let stored = app.buttons["stored-item-" + recordID]
        assertContent(["Ruler", "下抽屉"], of: stored)
        try capture("P15-lower", in: app)
        tap("storage-slot-desk-upper", in: app)
        XCTAssertTrue(stored.waitForNonExistence(timeout: 6))
        tap("storage-done", in: app)
        assertContent(["上抽屉已打开", "0 件物品"], of: scene)
        assertContent(["上抽屉"], of: app.buttons["desk-add-item"])
        tap("desk-legacy-items", in: app)
        XCTAssertTrue(app.buttons["storage-slot-desk-upper"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["storage-slot-desk-upper"].isSelected)
        lower.tap()
        XCTAssertTrue(stored.waitForExistence(timeout: 6))
        tap("storage-done", in: app)
        assertContent(["下抽屉已打开", "1 件物品"], of: scene)
    }

    @MainActor
    func testDeskOverviewTapAndBothDrawerFaces() async throws {
        let app = XCUIApplication(bundleIdentifier: "com.qszjlzz.smartpaw.nest")
        app.launchArguments = ["--ui-testing", "--reset-ui-testing-store", "--seed-desk-room"]
        app.launch()
        let home = records(prefix: "space-", in: app).firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 14))
        home.tap()
        let scene = element("native-room-scene", in: app)
        XCTAssertTrue(scene.waitForExistence(timeout: 12))
        try await Task.sleep(for: .seconds(2))
        scene.coordinate(withNormalizedOffset: CGVector(dx: 0.28, dy: 0.72)).tap()
        XCTAssertFalse(app.buttons["desk-back-to-room"].exists)
        scene.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.45)).tap()
        XCTAssertTrue(app.buttons["desk-back-to-room"].waitForExistence(timeout: 8))
        try await Task.sleep(for: .seconds(2))

        let add = app.buttons["desk-add-item"]
        scene.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.55)).tap()
        assertContent(["下抽屉"], of: add)
        try await Task.sleep(for: .seconds(2))
        attachWardrobeScreenshot("desk-04-lower-open", app: app)
        scene.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.62)).tap()
        XCTAssertTrue(add.waitForNonExistence(timeout: 8))
        try await Task.sleep(for: .seconds(1))

        scene.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.51)).tap()
        assertContent(["上抽屉"], of: add)
        try await Task.sleep(for: .seconds(2))
        scene.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.575)).tap()
        XCTAssertTrue(add.waitForNonExistence(timeout: 8))
        try await Task.sleep(for: .seconds(1))
        tap("desk-back-to-room", in: app)
        XCTAssertTrue(app.buttons["desk-back-to-room"].waitForNonExistence(timeout: 8))
        assertContent(["立体房间"], of: scene)
        let selection = element("selected-furniture", in: app)
        let originalPlacement = try XCTUnwrap(selection.value as? String)
        let start = scene.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.45))
        start.press(forDuration: 0.2, thenDragTo: start.withOffset(CGVector(dx: 35, dy: 10)))
        let moved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value != %@", originalPlacement), object: selection)
        XCTAssertEqual(XCTWaiter.wait(for: [moved], timeout: 5), .completed)
        XCTAssertFalse(app.buttons["desk-back-to-room"].exists)
    }

    @MainActor
    func testBedroomWardrobeCameraAndDoorsRemainInTheRoom() async throws {
        let app = freshApp()
        tap("environment-home", in: app)
        tap("onboarding-next", in: app)
        tap("onboarding-next", in: app)
        tap("confirm-layout", in: app)
        tap("create-space", in: app)
        assertEmptyNativeRoom(in: app)

        let bedroom = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "house-room-", "主卧")).firstMatch
        XCTAssertTrue(bedroom.waitForExistence(timeout: 8))
        bedroom.tap()
        tap("add-furniture", in: app)
        tap("add-furniture-bed", in: app)
        tap("save-furniture", in: app)
        tap("add-furniture", in: app)
        tap("add-furniture-wardrobe", in: app)
        tap("save-furniture", in: app)

        let selection = element("selected-furniture", in: app)
        XCTAssertTrue(selection.waitForExistence(timeout: 8))
        let placement = try XCTUnwrap(selection.value as? String)
        XCTAssertEqual(furnitureButtons(in: app).count, 2)
        try await Task.sleep(for: .seconds(1))
        attachWardrobeScreenshot("bedroom-01-overview", app: app)
        let light = app.buttons["room-lighting"]
        let previous = light.label
        tap("room-lighting", in: app)
        XCTAssertNotEqual(light.label, previous)
        try await Task.sleep(for: .seconds(1))
        attachWardrobeScreenshot(light.label.contains("白天") ? "P09-night" : "P09-day", app: app)
        tap("room-lighting", in: app)
        XCTAssertEqual(light.label, previous)
        XCTAssertEqual(selection.value as? String, placement)
        tap("open-furniture-storage", in: app)
        let scene = element("native-room-scene", in: app)
        assertContent(["立体衣柜正面"], of: scene)
        let rightDoor = app.buttons["wardrobe-3d-door-shelves"]
        assertContent(["已关闭"], of: rightDoor)
        XCTAssertFalse(app.buttons["wardrobe-3d-slot-shelf2"].exists)
        try await Task.sleep(for: .seconds(1))
        attachWardrobeScreenshot("bedroom-02-wardrobe-front", app: app)
        tap("wardrobe-3d-door-double", in: app)
        XCTAssertTrue(app.buttons["wardrobe-3d-slot-hanging"].waitForExistence(timeout: 5))
        tap("wardrobe-3d-door-shelves", in: app)
        tap("wardrobe-3d-slot-shelf2", in: app)
        XCTAssertTrue(app.buttons["wardrobe-3d-slot-shelf2"].isSelected)
        assertContent(["右侧层架", "第二层"], of: element("wardrobe-3d-selected-slot", in: app))
        try await Task.sleep(for: .seconds(1))
        for key in ["top", "hanging", "shelf1", "shelf2", "shelf3"] {
            let slot = app.buttons["wardrobe-3d-slot-" + key]
            XCTAssertTrue(slot.isHittable)
            XCTAssertGreaterThanOrEqual(slot.frame.minX, app.frame.minX + 16)
            XCTAssertLessThanOrEqual(slot.frame.maxX, app.frame.maxX - 16)
            XCTAssertGreaterThanOrEqual(slot.frame.height, 43)
        }
        attachWardrobeScreenshot("bedroom-03-second-shelf", app: app)
        tap("wardrobe-furniture-items", in: app)
        let shelf = app.buttons["storage-slot-wardrobe-shelf2"]
        XCTAssertTrue(shelf.waitForExistence(timeout: 12))
        XCTAssertTrue(shelf.wait(for: \.isHittable, toEqual: true, timeout: 8))
        XCTAssertTrue(shelf.isSelected)
        assertContent(["记在第二层"], of: app.buttons["storage-add-first-item"])
        let frontShelf = app.buttons["wardrobe-slot-right-2"]
        XCTAssertTrue(frontShelf.waitForExistence(timeout: 10))
        XCTAssertTrue(frontShelf.isSelected)
        XCTAssertTrue(app.buttons["storage-slot-all"].isHittable)
        XCTAssertTrue(app.buttons["storage-slot-wardrobe-top"].isHittable)
        XCTAssertTrue(app.buttons["storage-slot-wardrobe-shelf3"].isHittable)
        try capture("P15-shelf-list", in: app)
        tap("storage-slot-wardrobe-hanging", in: app)
        let hanger = app.buttons["wardrobe-slot-hang"]
        XCTAssertTrue(hanger.waitForExistence(timeout: 8))
        XCTAssertTrue(hanger.isSelected)
        XCTAssertFalse(frontShelf.isSelected)
        assertContent(["记在挂衣区"], of: app.buttons["storage-add-first-item"])
        frontShelf.tap()
        XCTAssertTrue(shelf.isSelected)
        assertContent(["记在第二层"], of: app.buttons["storage-add-first-item"])
        tap("storage-done", in: app)
        XCTAssertTrue(app.buttons["wardrobe-3d-slot-shelf2"].isSelected)
        tap("wardrobe-3d-door-double", in: app)
        XCTAssertTrue(app.buttons["wardrobe-3d-slot-hanging"].waitForNonExistence(timeout: 6))
        tap("wardrobe-furniture-items", in: app)
        tap("storage-slot-wardrobe-hanging", in: app)
        tap("storage-done", in: app)
        let hanging = app.buttons["wardrobe-3d-slot-hanging"]
        XCTAssertTrue(hanging.waitForExistence(timeout: 8))
        XCTAssertTrue(hanging.isSelected)
        XCTAssertFalse(app.buttons["wardrobe-3d-slot-shelf2"].isSelected)
        assertContent(["挂衣区"], of: element("wardrobe-3d-selected-slot", in: app))
        tap("wardrobe-back-to-room", in: app)

        assertContent(["立体房间"], of: scene)
        XCTAssertEqual(selection.value as? String, placement)
        XCTAssertEqual(furnitureButtons(in: app).count, 2)
        try await Task.sleep(for: .seconds(1))
        attachWardrobeScreenshot("bedroom-04-return", app: app)

        tap("open-furniture-storage", in: app)
        tap("wardrobe-furniture-items", in: app)
        XCTAssertTrue(app.buttons["storage-add-first-item"].waitForExistence(timeout: 12))
        XCTAssertEqual(records(prefix: "stored-item-", in: app).count, 0)
        XCTAssertTrue(app.buttons["storage-slot-all"].isSelected)
        let done = app.buttons["storage-done"]
        tap("storage-done", in: app)
        XCTAssertTrue(done.waitForNonExistence(timeout: 8))
    }

    @MainActor
    func testWardrobeFrontOpensFromExistingRoomAndShowsDistinctLocations() throws {
        let app = freshApp()
        tap("environment-home", in: app)
        tap("onboarding-next", in: app)
        tap("onboarding-next", in: app)
        tap("confirm-layout", in: app)
        tap("create-space", in: app)
        assertEmptyNativeRoom(in: app)

        tap("add-furniture", in: app)
        tap("add-furniture-wardrobe", in: app)
        tap("save-furniture", in: app)
        let selection = element("selected-furniture", in: app)
        XCTAssertTrue(selection.waitForExistence(timeout: 8))
        let originalPlacement = try XCTUnwrap(selection.value as? String)
        XCTAssertEqual(furnitureButtons(in: app).count, 1)
        let openStorage = app.buttons["open-section-list"]
        makeHittable(openStorage, in: app)
        attachWardrobeScreenshot("wardrobe-01-room-selection", app: app)
        openStorage.tap()

        XCTAssertTrue(element("wardrobe-front-example", in: app).waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["wardrobe-slot-top"].exists)
        attachWardrobeScreenshot("P13-front", app: app)

        tap("wardrobe-door-left", in: app)
        XCTAssertTrue(app.buttons["wardrobe-slot-top"].waitForExistence(timeout: 5))
        tap("wardrobe-slot-top", in: app)
        XCTAssertTrue(app.buttons["wardrobe-slot-top"].isSelected)

        tap("wardrobe-door-right", in: app)
        tap("wardrobe-slot-right-2", in: app)
        XCTAssertTrue(app.buttons["wardrobe-slot-right-2"].isSelected)
        assertContent(["右侧层架区", "第二层"], of: element("wardrobe-selected-location", in: app))
        XCTAssertTrue(app.buttons["storage-slot-wardrobe-shelf2"].isSelected)
        attachWardrobeScreenshot("P13-doors", app: app)

        tap("storage-add-item", in: app)
        XCTAssertTrue(app.textFields["item-name"].waitForExistence(timeout: 8))
        assertContent(["我的小家", "衣柜", "第二层"], of: element("item-location-picker", in: app))
        XCTAssertTrue(app.buttons["取消"].firstMatch.exists)
        app.buttons["取消"].firstMatch.tap()
        tap("wardrobe-door-middle", in: app)
        XCTAssertTrue(app.buttons["wardrobe-slot-top"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["storage-slot-wardrobe-shelf2"].isSelected)
        tap("wardrobe-door-right", in: app)
        XCTAssertTrue(element("wardrobe-selected-location", in: app).waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["storage-slot-all"].isSelected)
        tap("storage-slot-wardrobe-top", in: app)
        XCTAssertTrue(app.buttons["wardrobe-slot-top"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["wardrobe-slot-top"].isSelected)
        tap("storage-done", in: app)
        XCTAssertTrue(selection.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["wardrobe-back-to-room"].exists)
        XCTAssertEqual(selection.value as? String, originalPlacement)
        XCTAssertEqual(furnitureButtons(in: app).count, 1)
    }

    private func attachWardrobeScreenshot(_ name: String, app: XCUIApplication) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    @MainActor
    func testHomeCabinetAndLinkedItemSurviveRelaunchAndLibrarySearch() throws {
        let app = freshApp()
        let expectedLocation = ["我的小家", "客厅", "收纳柜"]
        assertInitialStage(in: app)
        tap("environment-home", in: app)
        XCTAssertTrue(app.buttons["environment-home"].isSelected)
        try capture("home-01-environment-choice", in: app)

        tap("onboarding-next", in: app)
        assertTitle("选择户型", in: app)
        XCTAssertTrue(app.staticTexts["bedrooms-count"].label.contains("2"))
        XCTAssertTrue(app.staticTexts["living-rooms-count"].label.contains("1"))
        XCTAssertTrue(app.staticTexts["bathrooms-count"].label.contains("1"))
        XCTAssertTrue(app.segmentedControls.buttons["单层"].isSelected)
        XCTAssertFalse(app.buttons["create-space"].exists)
        try capture("home-02-configuration", in: app)

        tap("onboarding-next", in: app)
        assertTitle("调整布局", in: app)
        tap("confirm-layout", in: app)
        assertReadySummary(containing: ["2室", "1厅", "1卫", "1层"], in: app)
        try capture("home-03-ready", in: app)
        tap("create-space", in: app)
        assertEmptyNativeRoom(in: app)
        try capture("home-04-empty-native-room", in: app)

        tap("add-furniture", in: app)
        XCTAssertTrue(app.buttons["add-furniture-cabinet"].waitForExistence(timeout: 5))
        try capture("home-05-furniture-tray", in: app)
        tap("add-furniture-cabinet", in: app)
        tap("save-furniture", in: app)

        let selectedFurniture = element("selected-furniture", in: app)
        XCTAssertTrue(selectedFurniture.waitForExistence(timeout: 5))
        let initialPlacement = try XCTUnwrap(selectedFurniture.value as? String)
        let furnitureUUID = try XCTUnwrap(initialPlacement.split(separator: "|").first).description
        let furnitureIdentifier = "furniture-\(furnitureUUID)"
        XCTAssertEqual(furnitureButtons(in: app).count, 1)
        XCTAssertTrue(app.buttons[furnitureIdentifier].label.contains("收纳柜"))
        XCTAssertTrue(selectedFurniture.staticTexts["0 件物品"].exists)
        let scene = element("native-room-scene", in: app)
        let start = scene.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.56))
        let finish = start.withOffset(CGVector(dx: 45, dy: 65))
        start.press(forDuration: 0.2, thenDragTo: finish)
        let moved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value != %@", initialPlacement), object: selectedFurniture)
        XCTAssertEqual(XCTWaiter.wait(for: [moved], timeout: 5), .completed, "拖动应真实改变家具位置")
        tap("rotate-furniture", in: app)
        let placementSnapshot = try XCTUnwrap(selectedFurniture.value as? String)
        XCTAssertTrue(placementSnapshot.hasSuffix("|1"), "有空位后应能转向")
        makeHittable(app.buttons["open-furniture-storage"], in: app)
        try capture("home-06-cabinet-in-room", in: app)

        tap("open-furniture-storage", in: app)
        XCTAssertTrue(app.buttons["storage-add-first-item"].waitForExistence(timeout: 5))
        XCTAssertEqual(records(prefix: "stored-item-", in: app).count, 0)
        try capture("home-07-empty-cabinet-storage", in: app)
        tap("storage-add-first-item", in: app)

        enter("Blue notebook", in: app.textFields["item-name"], app: app)
        enter("Books", in: app.textFields["item-category"], app: app)
        assertContent(expectedLocation, of: element("item-location-picker", in: app))
        XCTAssertFalse(app.textFields["item-location"].exists, "从柜子添加时应绑定家具，而非手动填写位置")
        XCTAssertTrue(app.buttons["save-item"].isEnabled)
        try capture("home-08-linked-item-editor", in: app)
        tap("save-item", in: app)

        let storedItem = records(prefix: "stored-item-", in: app).firstMatch
        XCTAssertTrue(storedItem.waitForExistence(timeout: 5))
        let storedItemIdentifier = storedItem.identifier
        let itemIdentifier = "item-" + String(storedItemIdentifier.dropFirst("stored-item-".count))
        XCTAssertTrue(storedItem.label.contains("Blue notebook"))
        XCTAssertEqual(records(prefix: "stored-item-", in: app).count, 1)
        try capture("home-09-notebook-in-cabinet", in: app)
        storedItem.tap()
        assertContent(["Books"], of: element("item-detail-category", in: app))
        assertContent(expectedLocation, of: element("item-detail-location", in: app))
        try capture("home-10-linked-item-detail", in: app)

        app.terminate()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        let space = records(prefix: "space-", in: app)
            .matching(NSPredicate(format: "label == %@", "我的小家，继续布置")).firstMatch
        XCTAssertTrue(space.waitForExistence(timeout: 8), "未重置测试数据库时应恢复已保存的家")
        XCTAssertEqual(records(prefix: "space-", in: app).count, 1)
        XCTAssertFalse(app.buttons["environment-home"].exists)
        try capture("home-11-relaunched-space-card", in: app)
        space.tap()

        XCTAssertTrue(element("native-room-scene", in: app).waitForExistence(timeout: 8))
        XCTAssertEqual(furnitureButtons(in: app).count, 1)
        tap(furnitureIdentifier, in: app)
        XCTAssertEqual(element("selected-furniture", in: app).value as? String, placementSnapshot,
                       "重启后应恢复同一件柜子及其位置和转向")
        XCTAssertTrue(element("selected-furniture", in: app).staticTexts["1 件物品"].exists)
        makeHittable(app.buttons["open-furniture-storage"], in: app)
        try capture("home-12-restored-cabinet", in: app)
        tap("open-furniture-storage", in: app)
        XCTAssertTrue(app.buttons[storedItemIdentifier].waitForExistence(timeout: 5),
                      "重启后同一件物品仍应属于同一件柜子")
        XCTAssertTrue(app.buttons[storedItemIdentifier].label.contains("Blue notebook"))
        XCTAssertEqual(records(prefix: "stored-item-", in: app).count, 1)
        try capture("home-13-restored-cabinet-contents", in: app)

        tap("完成", in: app)
        selectTab("物品", in: app)
        search("No matching notebook", in: app)
        XCTAssertFalse(app.buttons[itemIdentifier].exists)
        search("Blue notebook", in: app)
        let libraryItem = app.buttons[itemIdentifier]
        XCTAssertTrue(libraryItem.waitForExistence(timeout: 5), "物品库应检索到柜子里保存的同一条记录")
        assertContent(["Blue notebook", "Books"] + expectedLocation, of: libraryItem)
        try capture("home-14-library-search-result", in: app)
        libraryItem.tap()
        assertContent(expectedLocation, of: element("item-detail-location", in: app))
        try capture("home-15-library-item-location", in: app)
    }

    @MainActor
    func testDormUsesThreeStagesAndCreatesOnlyPersonalAreas() throws {
        let app = freshApp()
        assertInitialStage(in: app)
        tap("environment-dorm", in: app)
        XCTAssertTrue(app.buttons["environment-dorm"].isSelected)
        try capture("dorm-01-environment-choice", in: app)

        tap("onboarding-next", in: app)
        assertTitle("选择床位", in: app)
        tap("下一个房型", in: app)
        tap("下一个床型", in: app)
        tap("scene-spot-5", in: app)
        XCTAssertEqual(sceneSpots(in: app).count, 4, "八人上下铺应有四个床架")
        XCTAssertTrue(app.buttons["scene-spot-5"].isSelected)
        XCTAssertFalse(app.buttons["scene-spot-6"].exists, "铺位由单独的上、下铺按钮选择")
        XCTAssertEqual(app.buttons["scene-spot-5"].label, "3号床架 · 上铺")
        assertContent(["8人间", "左排", "靠窗", "上铺"], of: element("selected-scene-spot", in: app))
        XCTAssertFalse(app.buttons["create-space"].exists)
        try capture("dorm-02-bunk-configuration", in: app)

        tap("onboarding-next", in: app)
        assertReadySummary(containing: ["8人间", "左排", "靠窗", "上铺", "普通上下铺"], in: app)
        try capture("dorm-03-ready", in: app)
        tap("create-space", in: app)
        assertEmptyNativeRoom(in: app)
        assertPersonalAreas(["我的床位", "书桌一角", "床边墙面", "衣柜一角"], in: app)
        try capture("dorm-04-empty-personal-room", in: app)
    }

    @MainActor
    func testWorkspaceUsesThreeStagesAndCreatesOnlyPersonalAreas() throws {
        let app = freshApp()
        assertInitialStage(in: app)
        tap("environment-workspace", in: app)
        XCTAssertTrue(app.buttons["environment-workspace"].isSelected)
        try capture("workspace-01-environment-choice", in: app)

        tap("onboarding-next", in: app)
        assertTitle("选择桌型", in: app)
        tap("共享工位", in: app)
        tap("六人长桌", in: app)
        tap("scene-spot-6", in: app)
        XCTAssertEqual(sceneSpots(in: app).count, 6)
        XCTAssertTrue(app.buttons["scene-spot-6"].isSelected)
        XCTAssertFalse(app.buttons["scene-spot-1"].isSelected)
        XCTAssertEqual(app.buttons["scene-spot-6"].label, "6号工位")
        assertContent(["6号工位"], of: element("selected-scene-spot", in: app))
        XCTAssertFalse(app.buttons["create-space"].exists)
        try capture("workspace-02-six-seat-configuration", in: app)

        tap("onboarding-next", in: app)
        assertReadySummary(containing: ["六人长桌 · 6号工位"], in: app)
        try capture("workspace-03-ready", in: app)
        tap("create-space", in: app)
        assertEmptyNativeRoom(in: app)
        assertPersonalAreas(["我的桌面", "桌边收纳", "桌边墙面"], in: app)
        try capture("workspace-04-empty-personal-room", in: app)
    }

    @MainActor
    func testFirstEmptySpaceHasBothNextActionsAndNoSampleRecords() throws {
        let app = freshApp(startingOnHome: true)
        XCTAssertTrue(app.buttons["start-one-desk"].exists)
        XCTAssertTrue(app.buttons["explore-first"].exists)
        try capture("first-01-three-starting-choices", in: app)
        tap("create-first-space", in: app)
        tap("environment-home", in: app)
        tap("onboarding-next", in: app)
        assertTitle("选择户型", in: app)
        tap("onboarding-next", in: app)
        tap("confirm-layout", in: app)
        XCTAssertTrue(app.buttons["create-space"].waitForExistence(timeout: 8))
        tap("create-space", in: app)
        assertEmptyNativeRoom(in: app)
        XCTAssertTrue(app.buttons["empty-room-add-furniture"].exists)
        XCTAssertTrue(app.buttons["empty-room-add-item"].exists)
        makeHittable(app.buttons["empty-room-add-item"], in: app)
        try capture("first-02-empty-space-next-actions", in: app)
        tap("empty-room-add-item", in: app)
        XCTAssertTrue(app.textFields["item-name"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["pick-position"].exists)
        XCTAssertTrue(app.staticTexts["我的小家 · 客厅"].exists)
        XCTAssertFalse(app.buttons["save-item"].isEnabled)
        enter("First notebook", in: app.textFields["item-name"], app: app)
        tap("save-item", in: app)
        let roomItem = records(prefix: "room-item-", in: app).firstMatch
        XCTAssertTrue(roomItem.waitForExistence(timeout: 8), "未关联家具的物品也应留在创建它的区域")
        XCTAssertTrue(roomItem.label.contains("First notebook"))
        let itemID = "item-" + String(roomItem.identifier.dropFirst("room-item-".count))
        selectTab("物品", in: app)
        XCTAssertEqual(records(prefix: "item-", in: app).count, 1)
        XCTAssertTrue(app.buttons[itemID].label.contains("First notebook"))
        try capture("first-03-first-item-without-furniture", in: app)
        app.terminate(); app.launch()
        selectTab("物品", in: app)
        XCTAssertEqual(records(prefix: "item-", in: app).count, 1)
        XCTAssertTrue(app.buttons[itemID].exists, "重启仍是同一条物品记录")
        app.buttons[itemID].tap()
        assertContent(["我的小家", "客厅"], of: element("item-detail-location", in: app))
    }

    @MainActor
    func testFirstDeskStoresOnlyConfirmedDeskAndLinkedItemAfterRelaunch() throws {
        let app = freshApp(startingOnHome: true)
        tap("start-one-desk", in: app)
        XCTAssertFalse(app.buttons["create-first-desk"].isEnabled)
        tap("desk-environment-dorm", in: app)
        let field = app.textFields["first-desk-name"]
        makeHittable(field, in: app); field.tap()
        if let value = field.value as? String {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: value.count))
        }
        field.typeText("Window desk\n")
        let confirmation = app.buttons["confirm-real-desk"]
        makeHittable(confirmation, in: app); confirmation.tap()
        XCTAssertTrue(app.buttons["create-first-desk"].isEnabled)
        try capture("first-04-confirm-real-desk", in: app)
        tap("create-first-desk", in: app)
        XCTAssertTrue(app.buttons["desk-back-to-room"].waitForExistence(timeout: 16))
        XCTAssertTrue(app.buttons["desk-legacy-items"].exists)
        tap("desk-legacy-items", in: app)
        XCTAssertTrue(app.buttons["storage-add-first-item"].waitForExistence(timeout: 12))
        try capture("first-05-direct-desk-storage", in: app)
        tap("storage-add-first-item", in: app)
        enter("Desk notebook", in: app.textFields["item-name"], app: app)
        assertContent(["我的宿舍", "书桌一角", "Window desk"], of: element("item-location-picker", in: app))
        tap("save-item", in: app)
        let stored = records(prefix: "stored-item-", in: app).firstMatch
        XCTAssertTrue(stored.waitForExistence(timeout: 8))
        let storedID = stored.identifier
        XCTAssertEqual(records(prefix: "stored-item-", in: app).count, 1)
        try capture("first-06-item-in-real-desk", in: app)
        tap("storage-done", in: app)
        tap("desk-back-to-room", in: app)
        XCTAssertTrue(app.buttons["open-furniture-storage"].waitForExistence(timeout: 12))
        XCTAssertEqual(furnitureButtons(in: app).count, 1)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "house-room-")).count, 1)
        let furnitureID = furnitureButtons(in: app).firstMatch.identifier
        makeHittable(app.buttons["open-furniture-storage"], in: app)
        let sections = app.buttons["open-section-list"]
        let organize = app.buttons["organize-furniture"]
        XCTAssertTrue(sections.isHittable)
        XCTAssertTrue(organize.isHittable)
        XCTAssertFalse(sections.frame.intersects(organize.frame))
        XCTAssertLessThan(organize.frame.maxY, app.tabBars.firstMatch.frame.minY)
        try capture("first-07-one-personal-corner", in: app)
        app.terminate(); app.launch()
        let spaces = records(prefix: "space-", in: app)
        XCTAssertTrue(spaces.firstMatch.waitForExistence(timeout: 8))
        XCTAssertEqual(spaces.count, 1)
        spaces.firstMatch.tap()
        XCTAssertEqual(furnitureButtons(in: app).count, 1)
        tap(furnitureID, in: app)
        tap("open-furniture-storage", in: app)
        tap("desk-legacy-items", in: app)
        XCTAssertTrue(app.buttons[storedID].waitForExistence(timeout: 8))
        try capture("first-08-restored-desk-and-item", in: app)
    }

    @MainActor
    func testExploreExplainsFiveModulesWithoutCreatingData() throws {
        let app = freshApp(startingOnHome: true)
        tap("explore-first", in: app)
        XCTAssertTrue(element("first-module-guide", in: app).waitForExistence(timeout: 8))
        for tab in ["spaces", "capture", "items", "collections", "profile"] {
            tap("guide-\(tab)", in: app)
            XCTAssertTrue(app.buttons["guide-\(tab)"].isSelected)
            XCTAssertTrue(element("guide-explanation", in: app).exists)
        }
        tap("guide-items", in: app)
        try capture("P05-normal", in: app)
        tap("guide-open-module", in: app)
        XCTAssertTrue(app.staticTexts["东西放在哪，记在这里"].waitForExistence(timeout: 8))
        XCTAssertEqual(records(prefix: "item-", in: app).count, 0)
        selectTab("空间", in: app)
        XCTAssertEqual(records(prefix: "space-", in: app).count, 0)
        XCTAssertTrue(app.buttons["create-first-space"].exists)
        tap("create-first-space", in: app)
        tap("cancel-setup", in: app)
        XCTAssertTrue(app.buttons["create-first-space"].waitForExistence(timeout: 8))
        app.terminate(); app.launch()
        XCTAssertTrue(app.buttons["create-first-space"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["cancel-setup"].exists)
        XCTAssertEqual(records(prefix: "space-", in: app).count, 0)
    }

    @MainActor
    func testCanAddSwitchAndRestoreTwoEnvironments() throws {
        let app = freshApp(startingOnHome: true)
        tap("create-first-space", in: app)
        tap("environment-home", in: app)
        tap("onboarding-next", in: app)
        assertTitle("选择户型", in: app)
        tap("onboarding-next", in: app)
        tap("confirm-layout", in: app)
        assertReadySummary(containing: ["2室", "1层"], in: app)
        tap("create-space", in: app)
        let home = records(prefix: "space-", in: app).firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 15))
        let homeID = home.identifier
        assertEmptyNativeRoom(in: app)
        let first = roomIDs(in: app)
        XCTAssertEqual(first.count, 5)
        returnToSpaceList(in: app)
        tap("switch-space", in: app)
        tap("switcher-add", in: app)
        tap("environment-dorm", in: app)
        tap("onboarding-next", in: app)
        assertTitle("选择床位", in: app)
        tap("onboarding-next", in: app)
        assertReadySummary(containing: ["6人间"], in: app)
        tap("create-space", in: app)
        XCTAssertTrue(app.buttons["modify-scene"].waitForExistence(timeout: 15))
        let dormID = records(prefix: "space-", in: app).firstMatch.identifier
        XCTAssertNotEqual(homeID, dormID)
        assertEmptyNativeRoom(in: app)
        let second = roomIDs(in: app)
        XCTAssertEqual(second.count, 4)
        XCTAssertTrue(first.isDisjoint(with: second))
        returnToSpaceList(in: app)
        tap("switch-space", in: app)
        let choices = records(prefix: "choose-space-", in: app)
        XCTAssertTrue(choices.firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(choices.count, 2)
        try capture("M03-two-environments", in: app)
        tap("choose-" + homeID, in: app)
        XCTAssertTrue(app.buttons[homeID].waitForExistence(timeout: 8))
        app.terminate()
        app.launch()
        tap(homeID, in: app)
        XCTAssertTrue(element("native-room-scene", in: app).waitForExistence(timeout: 10))
        XCTAssertEqual(roomIDs(in: app), first)
        returnToSpaceList(in: app)
        tap("switch-space", in: app)
        XCTAssertTrue(choices.firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(choices.count, 2)
        tap("choose-" + dormID, in: app)
        tap(dormID, in: app)
        XCTAssertTrue(element("native-room-scene", in: app).waitForExistence(timeout: 10))
        XCTAssertEqual(roomIDs(in: app), second)
    }

    @MainActor
    func testStorageOpenFailureOffersRetryWithoutResettingExistingStore() throws {
        let app = XCUIApplication(bundleIdentifier: "com.qszjlzz.smartpaw.nest")
        app.launchArguments = ["--ui-testing", "--reset-ui-testing-store", "--seed-desk-room"]
        app.launch()
        let space = records(prefix: "space-", in: app).firstMatch
        XCTAssertTrue(space.waitForExistence(timeout: 10))
        let spaceID = space.identifier
        tap(spaceID, in: app)
        let originalRooms = roomIDs(in: app)
        let originalFurniture = Set(furnitureButtons(in: app).allElementsBoundByIndex.map(\.identifier))
        XCTAssertEqual(originalFurniture.count, 1)
        app.terminate()

        // Leave reset present deliberately: neither the failed attempt nor retry may clear the saved fixture.
        app.launchArguments = ["--ui-testing", "--reset-ui-testing-store", "--ui-testing-force-storage-failure"]
        app.launch()

        let retry = app.buttons["retry-storage"]
        XCTAssertTrue(retry.waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["原有内容仍保留在本机。请重试，不会重置你的布局。"].exists)
        XCTAssertTrue(app.buttons["export-raw-store"].isEnabled)
        try capture("P47-storage-open-failure", in: app)
        tap("recover-demo", in: app)
        XCTAssertTrue(app.buttons["进入演示"].waitForExistence(timeout: 10))
        try capture("M10-demo-confirmation", in: app)
        tap("进入演示", in: app)
        XCTAssertTrue(app.buttons["exit-demo"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["switch-space"].label.contains("栖栖"))
        XCTAssertFalse(app.buttons[spaceID].exists)
        tap("exit-demo", in: app)
        XCTAssertTrue(retry.waitForExistence(timeout: 12))
        retry.tap()

        XCTAssertTrue(app.buttons[spaceID].waitForExistence(timeout: 10), "重试应恢复原有环境，不能清库重建")
        XCTAssertEqual(records(prefix: "space-", in: app).count, 1)
        tap(spaceID, in: app)
        XCTAssertEqual(roomIDs(in: app), originalRooms)
        XCTAssertEqual(Set(furnitureButtons(in: app).allElementsBoundByIndex.map(\.identifier)), originalFurniture)
        try capture("f01-storage-retry-preserved-room", in: app)
    }

    @MainActor
    func testAreaEditsAutosaveAndPreserveFurnitureAndItemAfterRelaunch() throws {
        let app = freshApp(startingOnHome: true)
        createMinimalHome(in: app)
        tap("add-room", in: app)
        tap("add-bedroom", in: app)
        let area = records(prefix: "canvas-room-", in: app).firstMatch
        XCTAssertTrue(area.waitForExistence(timeout: 8))
        let areaID = area.identifier
        tap("confirm-home", in: app)
        let home = records(prefix: "space-", in: app).firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 12))
        home.tap()
        tap("add-furniture", in: app)
        tap("add-furniture-cabinet", in: app)
        tap("save-furniture", in: app)
        let furnitureID = furnitureButtons(in: app).firstMatch.identifier
        tap("open-furniture-storage", in: app)
        tap("storage-add-first-item", in: app)
        enter("Area notebook", in: app.textFields["item-name"], app: app)
        tap("save-item", in: app)
        let item = records(prefix: "stored-item-", in: app).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 8))
        let itemID = item.identifier
        tap("storage-done", in: app)

        tap("edit-house-layout", in: app)
        tap(areaID, in: app)
        tap("rename-room", in: app)
        let name = app.textFields["rename-room-field"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        tap("clear-place-name", in: app)
        XCTAssertFalse(app.buttons["save-place-name"].isEnabled)
        enter("Reading corner", in: name, app: app)
        try capture("M02-room", in: app)
        tap("save-place-name", in: app)
        XCTAssertTrue(name.waitForNonExistence(timeout: 8))
        let renamed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "Reading corner"), object: app.buttons[areaID])
        XCTAssertEqual(XCTWaiter.wait(for: [renamed], timeout: 8), .completed)
        let before = try areaGeometry(app.buttons[areaID])
        let origin = app.buttons[areaID].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        origin.press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: 25, dy: 45)))
        waitForAreaChange(app.buttons[areaID], from: before)
        let moved = try areaGeometry(app.buttons[areaID])
        let roomUUID = String(areaID.dropFirst("canvas-room-".count))
        let handle = app.buttons["resize-both-\(roomUUID)"]
        XCTAssertTrue(handle.waitForExistence(timeout: 5))
        XCTAssertTrue(handle.wait(for: \.isHittable, toEqual: true, timeout: 8))
        let viewport = element("room-canvas", in: app).frame
        for edge in ["width", "depth", "both"] {
            let control = app.buttons["resize-\(edge)-\(roomUUID)"]
            XCTAssertTrue(control.wait(for: \.isHittable, toEqual: true, timeout: 8))
            XCTAssertTrue(viewport.insetBy(dx: -1, dy: -1).contains(control.frame),
                          "移动后圆点应完整显示，画布为 \(viewport)，圆点为 \(control.frame)")
        }
        try capture("area-before-resize", in: app)
        let corner = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        corner.press(forDuration: 0.2, thenDragTo: corner.withOffset(CGVector(dx: 0, dy: 48)),
                     withVelocity: .slow, thenHoldForDuration: 0.15)
        waitForAreaChange(app.buttons[areaID], from: moved)
        let enlarged = try areaGeometry(app.buttons[areaID])
        XCTAssertGreaterThan(enlarged["w"]!, moved["w"]!)
        XCTAssertGreaterThan(enlarged["d"]!, moved["d"]!)
        tap("undo-edit", in: app)
        XCTAssertEqual(try areaGeometry(app.buttons[areaID]), moved)
        tap("resize-width-\(roomUUID)", in: app)
        waitForAreaChange(app.buttons[areaID], from: moved)
        let savedGeometry = try areaGeometry(app.buttons[areaID])
        XCTAssertEqual(savedGeometry["w"], moved["w"]! + 1)
        XCTAssertEqual(savedGeometry["d"], moved["d"])
        tap("delete-room", in: app)
        assertContent(["已经放了家具"], of: element("editor-notice", in: app))
        XCTAssertTrue(app.buttons[areaID].exists)
        try capture("f02-renamed-moved-area", in: app)
        tap("editor-back", in: app)
        tap("edit-house-layout", in: app)
        XCTAssertEqual(try areaGeometry(app.buttons[areaID]), savedGeometry)
        XCTAssertEqual(app.buttons[areaID].label, "Reading corner")
        tap("confirm-home", in: app)
        returnToSpaceList(in: app)
        let spaceID = records(prefix: "space-", in: app).firstMatch.identifier
        app.terminate(); app.launch()
        tap(spaceID, in: app)
        tap("edit-house-layout", in: app)
        XCTAssertEqual(try areaGeometry(app.buttons[areaID]), savedGeometry)
        XCTAssertEqual(app.buttons[areaID].label, "Reading corner")
        tap("confirm-home", in: app)
        tap(furnitureID, in: app)
        tap("open-furniture-storage", in: app)
        XCTAssertTrue(app.buttons[itemID].waitForExistence(timeout: 8))
        app.buttons[itemID].tap()
        assertContent(["Reading corner", "收纳柜"], of: element("item-detail-location", in: app))
        try capture("f02-item-kept-after-area-edit", in: app)
    }

    @MainActor
    func testAreaWithLooseItemCannotBeDeleted() throws {
        let app = freshApp(startingOnHome: true)
        createMinimalHome(in: app)
        tap("add-room", in: app)
        tap("add-bedroom", in: app)
        let areaID = records(prefix: "canvas-room-", in: app).firstMatch.identifier
        tap("confirm-home", in: app)
        let home = records(prefix: "space-", in: app).firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 12))
        home.tap()
        tap("empty-room-add-item", in: app)
        enter("Loose notebook", in: app.textFields["item-name"], app: app)
        tap("save-item", in: app)
        let item = records(prefix: "room-item-", in: app).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 8))
        let itemID = item.identifier
        tap("edit-house-layout", in: app)
        tap(areaID, in: app)
        tap("delete-room", in: app)
        assertContent(["还记着物品"], of: element("editor-notice", in: app))
        XCTAssertTrue(app.buttons[areaID].exists)
        try capture("f02-loose-item-protects-area", in: app)
        // An unrelated empty area must remain removable.
        tap("add-room", in: app)
        tap("add-custom", in: app)
        XCTAssertEqual(records(prefix: "canvas-room-", in: app).count, 2)
        tap("delete-room", in: app)
        XCTAssertEqual(records(prefix: "canvas-room-", in: app).count, 1)
        XCTAssertTrue(app.buttons[areaID].exists)
        tap("editor-back", in: app)
        XCTAssertTrue(app.buttons[itemID].waitForExistence(timeout: 8))
        returnToSpaceList(in: app)
        let spaceID = records(prefix: "space-", in: app).firstMatch.identifier
        app.terminate(); app.launch()
        tap(spaceID, in: app)
        XCTAssertTrue(app.buttons[itemID].waitForExistence(timeout: 8))
        tap("edit-house-layout", in: app)
        XCTAssertEqual(records(prefix: "canvas-room-", in: app).count, 1)
        XCTAssertTrue(app.buttons[areaID].exists)
    }

    @MainActor
    func testTwoFloorLayoutRetriesSaveAndRestoresBothFloors() throws {
        let app = freshApp(startingOnHome: true, layoutSaveFailure: true)
        createMinimalHome(in: app, twoFloors: true)
        XCTAssertTrue(app.buttons["floor-1"].isSelected)
        tap("floor-2", in: app)
        tap("add-room", in: app)
        tap("add-bedroom", in: app)
        XCTAssertTrue(app.buttons["save-failure"].waitForExistence(timeout: 8))
        try capture("f02-layout-save-retry", in: app)
        tap("save-failure", in: app)
        XCTAssertTrue(app.buttons["save-failure"].waitForNonExistence(timeout: 5))
        let upstairs = records(prefix: "canvas-room-", in: app).firstMatch
        let upstairsID = upstairs.identifier
        let upstairsName = upstairs.label
        let upstairsGeometry = try areaGeometry(upstairs)
        tap("floor-1", in: app)
        XCTAssertTrue(app.buttons["floor-1"].isSelected)
        XCTAssertTrue(app.staticTexts["留一点空白也很好"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons[upstairsID].waitForNonExistence(timeout: 8))
        XCTAssertEqual(records(prefix: "canvas-room-", in: app).count, 0)
        tap("add-room", in: app)
        tap("add-custom", in: app)
        let downstairs = records(prefix: "canvas-room-", in: app).firstMatch
        let downstairsID = downstairs.identifier
        let downstairsName = downstairs.label
        let downstairsGeometry = try areaGeometry(downstairs)
        XCTAssertNotEqual(downstairsID, upstairsID)
        tap("confirm-home", in: app)
        XCTAssertTrue(app.buttons["home-floor"].waitForExistence(timeout: 12))
        let spaceID = records(prefix: "space-", in: app).firstMatch.identifier
        app.terminate()
        app.launchArguments = ["--ui-testing", "--ui-testing-dark"]
        app.launch()
        tap("home-options", in: app)
        let lighting = app.buttons["home-lighting"]
        XCTAssertTrue(lighting.waitForExistence(timeout: 8))
        if lighting.label == "切到夜晚" {
            lighting.tap()
            tap("home-options", in: app)
        }
        XCTAssertEqual(lighting.label, "切到白天")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.09, dy: 0.67)).tap()
        let currentFloor = app.buttons["home-floor"]
        XCTAssertTrue(currentFloor.label.contains("一层"), currentFloor.label)
        tap("home-floor", in: app)
        tap("二层", in: app)
        // The native menu can finish dismissing before the label refreshes.
        let secondFloor = app.buttons.matching(NSPredicate(
            format: "identifier == %@ AND label CONTAINS %@", "home-floor", "二层"
        )).firstMatch
        XCTAssertTrue(secondFloor.waitForExistence(timeout: 10), currentFloor.label)
        XCTAssertTrue(app.buttons["model-room-" + upstairsName].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["model-room-" + downstairsName].exists)
        try capture("f02-upstairs-dark-home", in: app)
        tap(spaceID, in: app)
        let roomLighting = app.buttons["room-lighting"]
        XCTAssertTrue(roomLighting.waitForExistence(timeout: 10))
        XCTAssertEqual(roomLighting.label, "切到白天")
        XCTAssertTrue(app.navigationBars[upstairsName].waitForExistence(timeout: 10))
        try capture("f02-dark-room", in: app)
        roomLighting.tap()
        XCTAssertEqual(roomLighting.label, "切到夜晚")
        try capture("f02-day-room", in: app)
        tap("edit-house-layout", in: app)
        XCTAssertTrue(app.buttons["floor-2"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.buttons["floor-2"].isSelected)
        XCTAssertEqual(try areaGeometry(app.buttons[upstairsID]), upstairsGeometry)
        tap("floor-1", in: app)
        XCTAssertTrue(app.buttons["floor-1"].isSelected)
        XCTAssertEqual(try areaGeometry(app.buttons[downstairsID]), downstairsGeometry)
        tap("floor-2", in: app)
        XCTAssertTrue(app.buttons["floor-2"].isSelected)
        XCTAssertTrue(app.buttons[upstairsID].waitForExistence(timeout: 8))
        XCTAssertEqual(records(prefix: "canvas-room-", in: app).count, 1)
        XCTAssertEqual(try areaGeometry(app.buttons[upstairsID]), upstairsGeometry)
        try capture("f02-two-floors-restored", in: app)
    }

    @MainActor
    private func createMinimalHome(in app: XCUIApplication, twoFloors: Bool = false) {
        tap("create-first-space", in: app)
        tap("environment-home", in: app)
        tap("onboarding-next", in: app)
        assertTitle("选择户型", in: app)
        for key in ["bedrooms", "bedrooms", "living-rooms", "bathrooms"] { tap("less-\(key)", in: app) }
        if twoFloors { tap("双层", in: app) }
        tap("onboarding-next", in: app)
        tap("confirm-layout", in: app)
        assertReadySummary(containing: ["0室", "0厅", "0卫"], in: app)
        tap("create-space", in: app)
        let entry = records(prefix: "space-", in: app).firstMatch
        makeHittable(entry, in: app)
        XCTAssertTrue(app.buttons["empty-floor-add-room"].exists)
        entry.tap()
        XCTAssertTrue(app.buttons["add-room"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["留一点空白也很好"].waitForExistence(timeout: 8))
    }

    private func areaGeometry(_ area: XCUIElement) throws -> [String: Int] {
        let value = try XCTUnwrap(area.value as? String)
        var result: [String: Int] = [:]
        for (field, label) in [("x", "x"), ("y", "y"), ("w", "width"), ("d", "depth")] {
            let regex = try NSRegularExpression(pattern: "\\b\(label)=(-?[0-9]+)")
            let match = try XCTUnwrap(regex.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)), value)
            let range = try XCTUnwrap(Range(match.range(at: 1), in: value))
            result[field] = try XCTUnwrap(Int(value[range]))
        }
        return result
    }

    @MainActor
    private func waitForAreaChange(_ area: XCUIElement, from old: [String: Int]) {
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            (try? self.areaGeometry(area)) != old
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 6), .completed)
    }

    @MainActor
    private func freshApp(startingOnHome: Bool = false, largeText: Bool = false, layoutSaveFailure: Bool = false) -> XCUIApplication {
        let app = XCUIApplication(bundleIdentifier: "com.qszjlzz.smartpaw.nest")
        // Only the isolated UI-testing store is cleared, once per test.
        app.launchArguments = ["--ui-testing", "--reset-ui-testing-store"] + (largeText ? ["--ui-testing-large-type"] : [])
        if layoutSaveFailure { app.launchArguments.append("--ui-testing-fail-first-layout-save") }
        app.launch()
        app.launchArguments = ["--ui-testing"]
        XCTAssertTrue(app.buttons["create-first-space"].waitForExistence(timeout: 10))
        if !startingOnHome { tap("create-first-space", in: app) }
        return app
    }

    @MainActor
    private func assertInitialStage(in app: XCUIApplication) {
        assertTitle("选择你的空间", in: app)
        XCTAssertTrue(app.buttons["environment-home"].isSelected, "小家默认选中，继续前可切换")
        XCTAssertTrue(app.buttons["onboarding-next"].exists)
        XCTAssertTrue(app.buttons["onboarding-next"].isEnabled)
        XCTAssertFalse(app.buttons["create-space"].exists)
        for kind in ["home", "dorm", "workspace"] {
            XCTAssertTrue(app.buttons["environment-\(kind)"].exists)
        }
    }

    @MainActor
    private func assertTitle(_ expected: String, in app: XCUIApplication) {
        if expected != "选择你的空间" {
            XCTAssertTrue(app.navigationBars[expected].waitForExistence(timeout: 10), expected)
            return
        }
        let title = element("onboarding-title", in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        let matches = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", expected), object: title)
        XCTAssertEqual(XCTWaiter.wait(for: [matches], timeout: 5), .completed)
    }

    @MainActor
    private func assertReadySummary(containing expected: [String], in app: XCUIApplication) {
        assertTitle("确认空间", in: app)
        assertContent(expected, of: element("onboarding-summary", in: app))
        XCTAssertTrue(app.buttons["create-space"].exists)
        XCTAssertTrue(app.buttons["create-space"].isEnabled)
        XCTAssertFalse(app.buttons["onboarding-next"].exists)
    }

    @MainActor
    private func assertEmptyNativeRoom(in app: XCUIApplication) {
        let overview = records(prefix: "space-", in: app).firstMatch
        XCTAssertTrue(overview.waitForExistence(timeout: 15))
        makeHittable(overview, in: app)
        overview.tap()
        XCTAssertTrue(element("native-room-scene", in: app).waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["add-furniture"].exists)
        XCTAssertTrue(app.buttons["add-furniture"].isEnabled)
        XCTAssertEqual(furnitureButtons(in: app).count, 0, "引导中的示意家具不应写入真实档案")
        XCTAssertFalse(element("selected-furniture", in: app).exists)
        let addFurniture = app.buttons["empty-room-add-furniture"]
        let addItem = app.buttons["empty-room-add-item"]
        XCTAssertTrue(addFurniture.waitForExistence(timeout: 10))
        XCTAssertTrue(addFurniture.label.contains("添加第一件家具"), addFurniture.label)
        XCTAssertTrue(addItem.label.contains("先记一件物品"), addItem.label)
        XCTAssertTrue(addFurniture.isEnabled && addItem.isEnabled)
    }

    @MainActor
    private func roomIDs(in app: XCUIApplication) -> Set<String> {
        let rooms = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "house-room-"))
        return Set(rooms.allElementsBoundByIndex.map(\.identifier))
    }

    @MainActor
    private func returnToSpaceList(in app: XCUIApplication) {
        let back = app.navigationBars.buttons.firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 8), "环境详情应提供系统返回入口")
        back.tap()
        XCTAssertTrue(records(prefix: "space-", in: app).firstMatch.waitForExistence(timeout: 8))
    }

    @MainActor
    private func assertPersonalAreas(_ names: [String], in app: XCUIApplication) {
        let areas = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "house-room-"))
        XCTAssertEqual(areas.count, names.count, "共享场景只应生成用户个人区域")
        for name in names {
            XCTAssertTrue(areas.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch.exists, name)
        }
    }

    @MainActor
    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    @MainActor
    private func records(prefix: String, in app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix))
    }

    @MainActor
    private func furnitureButtons(in app: XCUIApplication) -> XCUIElementQuery {
        records(prefix: "furniture-", in: app)
    }

    @MainActor
    private func sceneSpots(in app: XCUIApplication) -> XCUIElementQuery {
        records(prefix: "scene-spot-", in: app)
    }

    @MainActor
    private func tap(_ identifier: String, in app: XCUIApplication) {
        let button = app.buttons[identifier]
        makeHittable(button, in: app)
        button.tap()
    }

    @MainActor
    private func makeHittable(_ target: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(target.waitForExistence(timeout: 15))
        for _ in 0..<3 {
            if target.isHittable {
                let bar = app.tabBars.firstMatch
                if !bar.exists || !bar.isHittable || !bar.frame.contains(CGPoint(x: target.frame.midX, y: target.frame.midY)) { return }
            }
            let scrollView = app.scrollViews.firstMatch
            XCTAssertTrue(scrollView.exists, "需要滚动才能触及 \(target.identifier)")
            // Scroll in the outer margin so a swipe cannot move the 3D furniture.
            let start = scrollView.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.78))
            let end = scrollView.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.25))
            start.press(forDuration: 0.01, thenDragTo: end)
        }
        XCTAssertTrue(target.isHittable, target.identifier)
    }

    @MainActor
    private func enter(_ text: String, in field: XCUIElement, app: XCUIApplication) {
        makeHittable(field, in: app)
        field.tap()
        if !app.keyboards.firstMatch.waitForExistence(timeout: 5) {
            // A field can enter the accessibility tree before its sheet settles.
            // Tap again once the first keyboard wait has allowed it to finish.
            field.tap()
        }
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8))
        field.typeText(text)
        // Accessibility snapshots can briefly report just the first character
        // while the original event is still being delivered. Wait for the full
        // value before sending anything else, or the tail would be duplicated.
        let entered = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", text), object: field)
        XCTAssertEqual(XCTWaiter.wait(for: [entered], timeout: 15), .completed,
                       "名称必须完整一致，实际值：\(field.value as? String ?? "无")")
    }

    @MainActor
    private func selectTab(_ title: String, in app: XCUIApplication) {
        let tab = app.tabBars.buttons[title]
        XCTAssertTrue(tab.waitForExistence(timeout: 5))
        tab.tap()
    }

    @MainActor
    private func search(_ text: String, in app: XCUIApplication) {
        let field = app.searchFields.firstMatch
        if !field.exists || !field.isHittable { app.swipeDown() }
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        if let value = field.value as? String, !value.isEmpty, value != field.placeholderValue {
            let clear = field.buttons.firstMatch
            XCTAssertTrue(clear.waitForExistence(timeout: 3))
            clear.tap()
        }
        field.typeText(text)
        let entered = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", text), object: field)
        XCTAssertEqual(XCTWaiter.wait(for: [entered], timeout: 5), .completed)
        let submit = app.keyboards.buttons.matching(
            NSPredicate(format: "label ==[c] %@ OR label == %@", "Search", "搜索")
        ).firstMatch
        if submit.exists { submit.tap() }
        else { field.typeText("\n") }
    }

    @MainActor
    private func assertContent(_ expected: [String], of target: XCUIElement) {
        XCTAssertTrue(target.waitForExistence(timeout: 5))
        let content = target.label + " " + (target.value as? String ?? "")
        for text in expected { XCTAssertTrue(content.contains(text), "\(target.identifier) 应包含 \(text)，实际为 \(content)") }
    }

    @MainActor
    private func capture(_ name: String, in app: XCUIApplication) throws {
        let screenshot = app.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
