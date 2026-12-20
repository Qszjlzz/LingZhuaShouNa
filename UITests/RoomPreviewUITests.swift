import XCTest

final class RoomPreviewUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor
    func testPreviewSheetReturnsToSpaces() throws {
        let app = XCUIApplication(bundleIdentifier: "com.qszjlzz.smartpaw.nest")
        app.launchArguments = ["--ui-testing", "--reset-ui-testing-store", "--seed-desk-room"]
        app.launch()
        let menu = app.buttons["home-options"]
        XCTAssertTrue(menu.waitForExistence(timeout: 25))
        menu.tap()
        let entry = app.buttons["open-room-preview"]
        XCTAssertTrue(entry.waitForExistence(timeout: 20))
        entry.tap()
        XCTAssertTrue(app.staticTexts["我的暖光角落"].waitForExistence(timeout: 20))
        let close = app.buttons["room-preview-close"]
        let choices = app.segmentedControls["room-preview-scene"]
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        XCTAssertTrue(choices.waitForExistence(timeout: 10))
        XCTAssertTrue(choices.buttons["暖光书房"].isSelected)
        XCTAssertTrue(choices.buttons["我的卧室"].isHittable)
        XCTAssertFalse(choices.frame.intersects(close.frame))
        capture("app-atelier-sheet", app: app)
        close.tap()
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["switch-space"].exists)
        XCTAssertTrue(app.tabBars.firstMatch.exists)
        XCTAssertTrue(app.webViews.firstMatch.waitForNonExistence(timeout: 10))
    }

    @MainActor
    func testOfflineRoomScenesAndWardrobeInteraction() throws {
        let app = XCUIApplication(bundleIdentifier: "com.qszjlzz.smartpaw.nest")
        app.launchArguments = ["--ui-testing", "--room-preview"]
        app.launch()

        XCTAssertTrue(app.webViews.firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["我的暖光角落"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.otherElements["room-preview-loading"].waitForNonExistence(timeout: 20))
        XCTAssertFalse(app.otherElements["room-preview-error"].exists)
        capture("app-atelier", app: app)

        let choices = app.segmentedControls["room-preview-scene"]
        XCTAssertTrue(choices.waitForExistence(timeout: 10))
        XCTAssertTrue(choices.buttons["暖光书房"].isSelected)
        let bedroom = choices.buttons["我的卧室"]
        XCTAssertTrue(bedroom.isHittable)
        bedroom.tap()
        XCTAssertTrue(bedroom.wait(for: \.isSelected, toEqual: true, timeout: 10))
        XCTAssertTrue(app.staticTexts["物品有自己的位置，生活也轻松一点。"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.otherElements["room-preview-loading"].waitForNonExistence(timeout: 20))
        XCTAssertFalse(app.otherElements["room-preview-error"].exists)
        capture("app-bedroom", app: app)

        let web = app.webViews.firstMatch
        let openWardrobe = web.buttons.matching(NSPredicate(format: "label CONTAINS %@", "打开衣柜")).firstMatch
        XCTAssertTrue(openWardrobe.waitForExistence(timeout: 10))
        openWardrobe.tap()
        let openDoors = web.buttons.matching(NSPredicate(format: "label CONTAINS %@", "打开柜门")).firstMatch
        XCTAssertTrue(openDoors.waitForExistence(timeout: 10))
        openDoors.tap()
        let secondShelf = web.switches["叠放二层"]
        XCTAssertTrue(secondShelf.waitForExistence(timeout: 10))
        secondShelf.tap()
        XCTAssertTrue(web.staticTexts["衣柜 / 右侧 / 从上往下第 2 层"].waitForExistence(timeout: 10))
        capture("app-wardrobe-selected", app: app)
        web.buttons["取消选择"].tap()
        web.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.632)).tap()
        XCTAssertTrue(web.staticTexts["衣柜 / 左侧 / 底部"].waitForExistence(timeout: 10))
        let stripStart = app.coordinate(withNormalizedOffset: CGVector(dx: 0.88, dy: 0.93))
        let stripEnd = app.coordinate(withNormalizedOffset: CGVector(dx: 0.22, dy: 0.93))
        stripStart.press(forDuration: 0.05, thenDragTo: stripEnd)
        XCTAssertTrue(web.switches["底部抽屉"].isHittable)
        capture("app-wardrobe-drawer", app: app)
        web.buttons["取消选择"].tap()
        web.buttons["回到卧室"].tap()
        XCTAssertTrue(web.staticTexts["物品有自己的位置，生活也轻松一点。"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.otherElements["room-preview-error"].exists)

        app.terminate()
        app.launchArguments = ["--ui-testing", "--room-preview", "--room-preview-scene", "bedroom"]
        app.launch()
        XCTAssertTrue(bedroom.waitForExistence(timeout: 15))
        XCTAssertTrue(bedroom.isSelected)
        XCTAssertTrue(app.staticTexts["物品有自己的位置，生活也轻松一点。"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.otherElements["room-preview-loading"].waitForNonExistence(timeout: 20))
        XCTAssertFalse(app.otherElements["room-preview-error"].exists)
    }

    @MainActor
    private func capture(_ name: String, app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
