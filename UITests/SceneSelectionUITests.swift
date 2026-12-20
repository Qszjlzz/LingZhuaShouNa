import XCTest

final class SceneSelectionUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor
    func testEightPersonBunkDormRestoresThirdFrameUpperBunk() throws {
        let app = freshApp()
        tap("environment-dorm", in: app)
        tap("onboarding-next", in: app)
        tap("下一个房型", in: app)
        tap("下一个床型", in: app)

        let upperBunk = app.buttons["scene-spot-5"]
        tap("scene-spot-5", in: app)
        XCTAssertEqual(upperBunk.label, "3号床架 · 上铺")
        XCTAssertTrue(upperBunk.isSelected)
        XCTAssertEqual(sceneSpots(in: app).count, 4)
        tap("下一个铺位", in: app)
        XCTAssertTrue(app.buttons["scene-spot-6"].isSelected)
        XCTAssertEqual(app.buttons["scene-spot-6"].label, "3号床架 · 下铺")
        XCTAssertFalse(upperBunk.exists)
        tap("上一个铺位", in: app)
        XCTAssertTrue(upperBunk.isSelected)
        attachScreenshot("01-八人普通上下铺选择三号床架上铺", app: app)
        tap("onboarding-next", in: app)
        XCTAssertTrue(app.textFields["space-name"].waitForExistence(timeout: 10))
        attachScreenshot("P04-dorm", app: app)
        tap("create-space", in: app)
        openEditor(in: app)

        let summary = "8人间 · 普通上下铺 · 3号床架 · 上铺"
        assertSceneSummary(summary, in: app)
        assertPersonalAreas(["我的床位", "书桌一角", "床边墙面", "衣柜一角"], in: app)
        let savedRooms = try roomSnapshot(in: app)
        attachScreenshot("02-三号床架上铺的个人区域", app: app)
        let cardID = saveAndRelaunch(in: app)

        XCTAssertTrue(app.buttons[cardID].exists)
        openEditor(in: app)
        assertSceneSummary(summary, in: app)
        assertPersonalAreas(["我的床位", "书桌一角", "床边墙面", "衣柜一角"], in: app)
        XCTAssertEqual(try roomSnapshot(in: app), savedRooms,
                       "重启应恢复已保存的区域身份与布局")
        attachScreenshot("03-重启恢复上铺个人区域", app: app)
        assertSavedMapPosition("3号床架 · 上铺", in: app)
        attachScreenshot("04-重启恢复八人宿舍床位地图", app: app)
    }

    @MainActor
    func testSharedSixWorkspaceRestoresSixthSeatAndThreePersonalAreas() throws {
        let app = freshApp()
        tap("environment-workspace", in: app)
        tap("onboarding-next", in: app)
        tap("共享工位", in: app)
        tap("六人长桌", in: app)
        let seat = app.buttons["scene-spot-6"]
        let next = app.buttons["onboarding-next"]
        XCTAssertTrue(seat.waitForExistence(timeout: 10))
        XCTAssertTrue(seat.isHittable)
        XCTAssertLessThanOrEqual(seat.frame.maxY, next.frame.minY, "末排座位不能被继续按钮遮住")
        tap("scene-spot-6", in: app)
        XCTAssertTrue(app.staticTexts["selected-scene-spot"].label.contains("6号工位"))
        XCTAssertEqual(app.buttons["scene-spot-6"].label, "6号工位")
        XCTAssertTrue(app.buttons["scene-spot-6"].isSelected)
        XCTAssertFalse(app.buttons["scene-spot-1"].isSelected)
        XCTAssertEqual(sceneSpots(in: app).count, 6)
        attachScreenshot("05-六人长桌选择六号工位", app: app)
        tap("onboarding-next", in: app)
        XCTAssertTrue(app.textFields["space-name"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["onboarding-summary"].label.contains("6号工位"))
        attachScreenshot("P04-work", app: app)
        tap("onboarding-back", in: app)
        XCTAssertTrue(seat.waitForExistence(timeout: 8))
        XCTAssertTrue(seat.isSelected)
        tap("onboarding-next", in: app)
        tap("create-space", in: app)
        openEditor(in: app)

        let summary = "六人长桌 · 6号工位"
        let personalAreas = ["我的桌面", "桌边收纳", "桌边墙面"]
        assertSceneSummary(summary, in: app)
        assertPersonalAreas(personalAreas, in: app)
        let savedRooms = try roomSnapshot(in: app)
        attachScreenshot("06-六号工位只布置三个个人区域", app: app)
        let cardID = saveAndRelaunch(in: app)

        XCTAssertTrue(app.buttons[cardID].exists)
        openEditor(in: app)
        assertSceneSummary(summary, in: app)
        assertPersonalAreas(personalAreas, in: app)
        XCTAssertEqual(try roomSnapshot(in: app), savedRooms)
        attachScreenshot("07-重启恢复六号工位个人区域", app: app)
        assertSavedMapPosition("6号工位", in: app)
        attachScreenshot("P10-seat", app: app)
        attachScreenshot("08-重启恢复六人长桌座位地图", app: app)
    }

    @MainActor
    private func freshApp() -> XCUIApplication {
        let app = XCUIApplication(bundleIdentifier: "com.qszjlzz.smartpaw.nest")
        // Reset only the dedicated UI-test database; relaunch keeps that store.
        app.launchArguments = ["--ui-testing", "--reset-ui-testing-store"]
        app.launch()
        app.launchArguments = ["--ui-testing"]
        tap("create-first-space", in: app)
        return app
    }

    @MainActor
    private func openEditor(in app: XCUIApplication) {
        tap("rooms-and-layout", in: app)
        tap("home-edit-layout", in: app)
        XCTAssertTrue(app.buttons["confirm-home"].waitForExistence(timeout: 12))
    }

    @MainActor
    private func tap(_ identifier: String, in app: XCUIApplication) {
        let button = app.buttons[identifier]
        XCTAssertTrue(button.waitForExistence(timeout: 8), identifier)
        for _ in 0..<3 where !button.isHittable {
            app.scrollViews.firstMatch.swipeUp()
        }
        XCTAssertTrue(button.isHittable, identifier)
        button.tap()
    }

    @MainActor
    private func sceneSpots(in app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "scene-spot-"))
    }

    @MainActor
    private func rooms(in app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "canvas-room-"))
    }

    @MainActor
    private func assertSceneSummary(_ expected: String, in app: XCUIApplication) {
        let summary = app.buttons["view-scene-map"]
        XCTAssertTrue(summary.waitForExistence(timeout: 8))
        XCTAssertTrue(summary.label.contains(expected), "保存的场景应为：\(expected)")
    }

    @MainActor
    private func assertPersonalAreas(_ names: [String], in app: XCUIApplication) {
        let expectedCount = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "count == %d", names.count), object: rooms(in: app)
        )
        XCTAssertEqual(XCTWaiter.wait(for: [expectedCount], timeout: 5), .completed,
                       "只生成所选位置的个人区域")
        XCTAssertEqual(Set(rooms(in: app).allElementsBoundByIndex.map(\.label)), Set(names))
    }

    @MainActor
    private func roomSnapshot(in app: XCUIApplication) throws -> [String: String] {
        var snapshot: [String: String] = [:]
        for room in rooms(in: app).allElementsBoundByIndex {
            snapshot[room.identifier] = "\(room.label)|\(try XCTUnwrap(room.value as? String))"
        }
        return snapshot
    }

    @MainActor
    private func saveAndRelaunch(in app: XCUIApplication) -> String {
        tap("confirm-home", in: app)
        let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "space-")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 8))
        let cardID = card.identifier
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons[cardID].waitForExistence(timeout: 8))
        return cardID
    }

    @MainActor
    private func assertSavedMapPosition(_ title: String, in app: XCUIApplication) {
        tap("view-scene-map", in: app)
        let map = app.descendants(matching: .any).matching(identifier: "scene-map").firstMatch
        XCTAssertTrue(map.waitForExistence(timeout: 5))
        let selectedPosition = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@ AND value == %@", title, "我的位置")).firstMatch
        XCTAssertTrue(selectedPosition.waitForExistence(timeout: 5), "保存的地图应标记\(title)为我的位置")
    }

    @MainActor
    private func attachScreenshot(_ name: String, app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
