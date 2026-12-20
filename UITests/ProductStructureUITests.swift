import XCTest

final class ProductStructureUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor
    func testNativeTabsSaveAndRestoreInspirationAndSearchableItems() throws {
        let app = freshApp()
        dismissInitialSetup(in: app)
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 8))
        XCTAssertEqual(tabBar.buttons.count, 5)
        for title in ["拍照", "空间", "物品", "收藏", "我的"] {
            XCTAssertTrue(tabBar.buttons[title].exists)
        }
        attachScreenshot("06-原生五个底部标签", app: app)

        selectTab("拍照", in: app)
        XCTAssertTrue(app.buttons["import-photo"].waitForExistence(timeout: 5))
        #if !targetEnvironment(simulator)
        XCTAssertTrue(app.buttons["take-photo"].exists)
        #endif
        XCTAssertTrue(app.buttons["import-photo"].isHittable)
        XCTAssertFalse(app.alerts.firstMatch.exists)
        attachScreenshot("06b-拍照与系统相册入口", app: app)

        selectTab("收藏", in: app)
        app.buttons["add-inspiration"].tap()
        enter("https://example.com/storage", in: app.textFields["inspiration-url"])
        enter("Desk inspiration", in: app.textFields["inspiration-title"])
        XCTAssertTrue(app.buttons["save-inspiration"].isEnabled)
        app.buttons["save-inspiration"].tap()
        let inspiration = record(prefix: "inspiration-", in: app)
        XCTAssertTrue(inspiration.waitForExistence(timeout: 5))
        let inspirationID = inspiration.identifier
        XCTAssertTrue(inspiration.label.contains("Desk inspiration"))
        attachScreenshot("07-收藏收纳灵感", app: app)

        selectTab("物品", in: app)
        app.buttons["add-item"].tap()
        enter("Blue notebook", in: app.textFields["item-name"])
        enter("Books", in: app.textFields["item-category"])
        enter("Drawer A", in: app.textFields["item-location"])
        app.buttons["save-item"].tap()
        let item = record(prefix: "item-", in: app)
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        let itemID = item.identifier

        search("Nothing matches this", in: app)
        XCTAssertFalse(app.buttons[itemID].exists)
        search("Drawer A", in: app)
        XCTAssertTrue(app.buttons[itemID].waitForExistence(timeout: 5), "应能按存放位置找到物品")
        search("Books", in: app)
        XCTAssertTrue(app.buttons[itemID].waitForExistence(timeout: 5), "应能按分类找到物品")
        attachScreenshot("08-按位置分类查找物品", app: app)

        selectTab("空间", in: app)
        XCTAssertTrue(app.buttons["create-first-space"].exists)
        selectTab("收藏", in: app)
        XCTAssertTrue(app.buttons[inspirationID].waitForExistence(timeout: 5))

        app.terminate()
        app.launch()
        dismissInitialSetup(in: app)
        selectTab("收藏", in: app)
        XCTAssertTrue(app.buttons[inspirationID].waitForExistence(timeout: 8))
        app.buttons[inspirationID].tap()
        XCTAssertTrue(app.staticTexts["Desk inspiration"].exists)
        XCTAssertTrue(app.staticTexts["https://example.com/storage"].exists)
        XCTAssertTrue(app.links["open-inspiration-source"].exists || app.buttons["open-inspiration-source"].exists)

        selectTab("物品", in: app)
        search("Drawer A", in: app)
        XCTAssertTrue(app.buttons[itemID].waitForExistence(timeout: 5))
        app.buttons[itemID].tap()
        XCTAssertTrue(app.staticTexts["Blue notebook"].exists)
        assertDetailValue("Books", identifier: "item-detail-category", in: app)
        assertDetailValue("Drawer A", identifier: "item-detail-location", in: app)
        attachScreenshot("08b-重启后物品分类与位置", app: app)
    }

    @MainActor
    func testDormMapKeepsChosenBedAfterSavingAndRelaunching() throws {
        let app = freshApp()
        tapButton("create-first-space", app)
        tapButton("environment-dorm", app)
        tapButton("onboarding-next", app)
        XCTAssertTrue(app.staticTexts["selected-scene-spot"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["selected-scene-spot"].label.contains("6人间"))
        let fifthBed = app.buttons["scene-spot-5"]
        XCTAssertTrue(fifthBed.waitForExistence(timeout: 5))
        fifthBed.tap()
        attachScreenshot("09-六人上床下桌选择床位", app: app)
        XCTAssertTrue(fifthBed.isSelected)
        tapButton("onboarding-next", app)
        tapButton("create-space", app)
        inspectLayout(app)
        let summary = "6人间 · 上床下桌 · 5号床"
        assertSceneSummary(summary, in: app)
        XCTAssertTrue(room(named: "床下书桌", in: app).exists)
        XCTAssertTrue(room(named: "床边墙面", in: app).exists)
        attachScreenshot("10-床位对应个人布置区域", app: app)
        app.buttons["confirm-home"].tap()
        let card = record(prefix: "space-", in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        let cardID = card.identifier

        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons[cardID].waitForExistence(timeout: 8))
        inspectLayout(app)
        assertSceneSummary(summary, in: app)
        XCTAssertTrue(room(named: "床下书桌", in: app).exists)
        XCTAssertTrue(room(named: "床边墙面", in: app).exists)
    }

    @MainActor
    func testFamilyCanAddAndRestoreBalconyDiningAndEntryCorners() throws {
        let app = freshApp()
        tapButton("create-first-space", app)
        tapButton("environment-home", app)
        tapButton("onboarding-next", app)
        for identifier in ["home-extra-balcony", "home-extra-dining", "home-extra-entry"] {
            let option = app.descendants(matching: .any).matching(identifier: identifier).firstMatch
            if !option.exists || !option.isHittable { app.buttons["extra-areas-menu"].tap() }
            XCTAssertTrue(option.waitForExistence(timeout: 5))
            option.tap()
        }
        // A menu may stay open after a Toggle on some OS versions.
        let lastOption = app.descendants(matching: .any).matching(identifier: "home-extra-entry").firstMatch
        if lastOption.exists && lastOption.isHittable { app.buttons["extra-areas-menu"].tap() }
        tapButton("onboarding-next", app)
        tapButton("confirm-layout", app)
        tapButton("create-space", app)
        inspectLayout(app)
        waitForRoomCount(8, in: app)
        let expectedNames = ["阳台", "就餐茶桌", "玄关鞋柜区"]
        for name in expectedNames { XCTAssertTrue(room(named: name, in: app).exists) }
        attachScreenshot("11-家庭补齐阳台茶桌与玄关", app: app)
        let savedRoomIDs = Set(rooms(in: app).allElementsBoundByIndex.map(\.identifier))
        app.buttons["confirm-home"].tap()
        let card = record(prefix: "space-", in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        let cardID = card.identifier

        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons[cardID].waitForExistence(timeout: 8))
        inspectLayout(app)
        waitForRoomCount(8, in: app)
        for name in expectedNames { XCTAssertTrue(room(named: name, in: app).exists) }
        XCTAssertEqual(Set(rooms(in: app).allElementsBoundByIndex.map(\.identifier)), savedRoomIDs)
    }

    @MainActor
    private func tapButton(_ id: String, _ app: XCUIApplication) {
        let element = app.buttons[id].firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 12), id)
        if !element.isHittable { app.swipeUp() }
        element.tap()
    }

    @MainActor
    private func inspectLayout(_ app: XCUIApplication) {
        tapButton("rooms-and-layout", app)
        tapButton("home-edit-layout", app)
        XCTAssertTrue(app.buttons["confirm-home"].waitForExistence(timeout: 12))
    }

    @MainActor
    private func assertDetailValue(_ value: String, identifier: String, in app: XCUIApplication) {
        let field = app.descendants(matching: .any).matching(identifier: identifier).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        let content = field.label + " " + (field.value as? String ?? "")
        XCTAssertTrue(content.contains(value), "\(identifier) 应显示 \(value)，实际为 \(content)")
    }

    @MainActor
    private func attachScreenshot(_ name: String, app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    private func freshApp() -> XCUIApplication {
        let app = XCUIApplication(bundleIdentifier: "com.qszjlzz.smartpaw.nest")
        app.launchArguments = ["--ui-testing", "--reset-ui-testing-store"]
        app.launch()
        app.launchArguments = ["--ui-testing"]
        return app
    }

    @MainActor
    private func dismissInitialSetup(in app: XCUIApplication) {
        let cancel = app.buttons["cancel-setup"]
        if cancel.exists { cancel.tap() }
        else { XCTAssertTrue(app.buttons["create-first-space"].waitForExistence(timeout: 8)) }
    }

    @MainActor
    private func selectTab(_ title: String, in app: XCUIApplication) {
        let tab = app.tabBars.buttons[title]
        XCTAssertTrue(tab.waitForExistence(timeout: 5))
        tab.tap()
    }

    @MainActor
    private func enter(_ text: String, in field: XCUIElement) {
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(text)
    }

    @MainActor
    private func search(_ text: String, in app: XCUIApplication) {
        let field = app.searchFields.firstMatch
        if !field.isHittable { app.swipeDown() }
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        if let value = field.value as? String, value != field.placeholderValue {
            // Tapping an existing query places the caret at the tapped character.
            // Use the native clear button so replacing a query clears both sides.
            let clear = field.buttons.firstMatch
            XCTAssertTrue(clear.waitForExistence(timeout: 3))
            clear.tap()
        }
        field.typeText(text + "\n")
        XCTAssertEqual(field.value as? String, text)
    }

    @MainActor
    private func record(prefix: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix)).firstMatch
    }

    @MainActor
    private func rooms(in app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "canvas-room-"))
    }

    @MainActor
    private func room(named name: String, in app: XCUIApplication) -> XCUIElement {
        rooms(in: app).matching(NSPredicate(format: "label == %@", name)).firstMatch
    }

    @MainActor
    private func waitForRoomCount(_ count: Int, in app: XCUIApplication) {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count == %d", count), object: rooms(in: app))
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed)
    }

    @MainActor
    private func assertSceneSummary(_ value: String, in app: XCUIApplication) {
        let summary = app.buttons["view-scene-map"]
        XCTAssertTrue(summary.waitForExistence(timeout: 8))
        XCTAssertTrue(summary.label.contains(value), "保存的地图位置应保持为：\(value)")
    }
}
