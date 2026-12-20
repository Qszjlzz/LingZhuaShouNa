import XCTest

final class SmartPawNestUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor
    func testLargeTextKeepsSimpleActionsReachable() throws {
        let app = freshApp(largeText: true)
        XCTAssertTrue(app.buttons["onboarding-next"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["onboarding-next"].isHittable)
        finishSetup(in: app)
        waitForEditor(in: app)
        waitForRoomCount(5, in: app)
        rooms(in: app).firstMatch.tap()
        XCTAssertTrue(app.buttons["add-room"].isHittable)
        XCTAssertTrue(app.buttons["confirm-home"].isHittable)
        app.buttons["add-room"].tap()
        XCTAssertTrue(app.buttons["add-bedroom"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["add-bedroom"].isHittable)
        app.buttons["add-bedroom"].tap()
        waitForRoomCount(6, in: app)
        attachScreenshot("05-大字号下保持简单操作", app: app)
        app.buttons["confirm-home"].tap()
        XCTAssertTrue(homeCard(in: app, name: "我的小家").waitForExistence(timeout: 5))
    }

    @MainActor
    func testDefaultHomeNeedsOneConfirmationAndRestoresItsRooms() throws {
        let app = freshApp()
        XCTAssertTrue(app.buttons["onboarding-next"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["bedrooms-count"].label.contains("2"))
        XCTAssertTrue(app.staticTexts["living-rooms-count"].label.contains("1"))
        XCTAssertTrue(app.staticTexts["bathrooms-count"].label.contains("1"))
        XCTAssertEqual(app.textFields.count, 0, "初始化无需填写名称或其他表单")
        attachScreenshot("01-一页选择小屋", app: app)
        finishSetup(in: app)
        waitForEditor(in: app)
        waitForRoomCount(5, in: app) // 2 bedrooms, living room, kitchen and bathroom.
        let originalRooms = try roomSnapshot(in: app)
        attachScreenshot("02-默认排列好的房间组件", app: app)

        app.buttons["confirm-home"].tap()
        let card = homeCard(in: app, name: "我的小家")
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        let cardID = card.identifier
        app.terminate()
        app.launch()
        let restoredCard = app.buttons[cardID]
        XCTAssertTrue(restoredCard.waitForExistence(timeout: 10))
        waitForEditor(in: app)
        waitForRoomCount(5, in: app)
        XCTAssertEqual(try roomSnapshot(in: app), originalRooms)
    }

    @MainActor
    func testRoomMovesDirectlyAndCornerChangesItsSize() throws {
        let app = freshApp()
        XCTAssertTrue(app.buttons["onboarding-next"].waitForExistence(timeout: 10))
        chooseCount("bedrooms", 0, in: app)
        chooseCount("living-rooms", 0, in: app)
        chooseCount("bathrooms", 0, in: app)
        finishSetup(in: app)
        waitForEditor(in: app)
        waitForRoomCount(0, in: app)
        app.buttons["add-room"].tap()
        XCTAssertTrue(app.buttons["add-bedroom"].waitForExistence(timeout: 5))
        app.buttons["add-bedroom"].tap()
        waitForRoomCount(1, in: app)
        let room = rooms(in: app).firstMatch
        let roomID = room.identifier
        let original = try bounds(of: room)

        // A brief press begins a direct drag; a long-press mode is not required.
        drag(room, dx: 25, dy: 45)
        waitForBounds(of: app.buttons[roomID]) { $0.x != original.x || $0.y != original.y }
        let moved = try bounds(of: app.buttons[roomID])
        XCTAssertTrue(moved.x != original.x || moved.y != original.y)
        XCTAssertEqual(moved.width, original.width)
        XCTAssertEqual(moved.depth, original.depth)

        let roomUUID = String(roomID.dropFirst("canvas-room-".count))
        let corner = app.buttons["resize-both-\(roomUUID)"]
        XCTAssertTrue(corner.waitForExistence(timeout: 5))
        drag(corner, dx: 0, dy: 36)
        waitForBounds(of: app.buttons[roomID]) { $0.width > moved.width && $0.depth > moved.depth }
        let resized = try bounds(of: app.buttons[roomID])
        XCTAssertTrue(resized.width > moved.width && resized.depth > moved.depth,
                      "拉动角上的圆点，应同时改变房间的宽度和进深")
        XCTAssertEqual(resized.x, moved.x)
        XCTAssertEqual(resized.y, moved.y)
        for edge in ["width", "depth", "both"] {
            let handle = app.buttons["resize-\(edge)-\(roomUUID)"]
            let visible = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: handle)
            XCTAssertEqual(XCTWaiter.wait(for: [visible], timeout: 5), .completed, "拉大后把手应仍可操作")
        }
        attachScreenshot("03-拖动与拉伸圆润房间", app: app)

        app.buttons["undo-edit"].tap()
        waitForBounds(of: app.buttons[roomID]) { $0 == moved }
        XCTAssertEqual(try bounds(of: app.buttons[roomID]), moved)
        app.buttons["undo-edit"].tap()
        waitForBounds(of: app.buttons[roomID]) { $0 == original }
        XCTAssertEqual(try bounds(of: app.buttons[roomID]), original)

        // Invalid placement must restore the committed room instead of saving it.
        drag(app.buttons[roomID], dx: 0, dy: -300)
        XCTAssertTrue(app.staticTexts["editor-notice"].waitForExistence(timeout: 3))
        XCTAssertEqual(try bounds(of: app.buttons[roomID]), original)
    }

    @MainActor
    func testEmptyLoftCanBeSavedAndFilledOneFloorAtATime() throws {
        let app = freshApp()
        XCTAssertTrue(app.buttons["onboarding-next"].waitForExistence(timeout: 10))
        chooseCount("bedrooms", 0, in: app)
        chooseCount("living-rooms", 0, in: app)
        chooseCount("bathrooms", 0, in: app)
        tap("双层", in: app)
        finishSetup(in: app)
        waitForEditor(in: app)
        XCTAssertTrue(app.buttons["floor-1"].exists)
        XCTAssertTrue(app.buttons["floor-2"].exists)
        waitForRoomCount(0, in: app)
        app.buttons["floor-2"].tap()
        waitForRoomCount(0, in: app)
        app.buttons["confirm-home"].tap()

        let card = homeCard(in: app, name: "我的小家")
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        let cardID = card.identifier
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons[cardID].waitForExistence(timeout: 10))
        tap("home-floor", in: app)
        tap("二层", in: app)
        let secondFloor = app.buttons.matching(NSPredicate(
            format: "identifier == %@ AND label CONTAINS %@", "home-floor", "二层"
        )).firstMatch
        XCTAssertTrue(secondFloor.waitForExistence(timeout: 10), app.buttons["home-floor"].label)
        XCTAssertFalse(app.buttons["switch-model"].exists)
        XCTAssertTrue(app.buttons["empty-floor-add-room"].waitForExistence(timeout: 10))
        attachScreenshot("P06-blankfloor", app: app)
        tap("empty-floor-add-room", in: app)
        let bedroom = app.buttons["add-bedroom"]
        XCTAssertTrue(bedroom.waitForExistence(timeout: 15))
        attachScreenshot("P10-tray", app: app)
        bedroom.tap()
        waitForRoomCount(1, in: app)
        XCTAssertTrue(app.buttons["floor-2"].isSelected)
        let upstairs = try roomSnapshot(in: app)
        app.buttons["floor-1"].tap()
        waitForRoomCount(0, in: app)
        app.buttons["confirm-home"].tap()
        XCTAssertTrue(app.buttons[cardID].waitForExistence(timeout: 10))
        XCTAssertTrue(secondFloor.waitForExistence(timeout: 10), app.buttons["home-floor"].label)
        XCTAssertTrue(app.buttons["switch-model"].exists)
        waitForEditor(in: app)
        XCTAssertTrue(app.buttons["floor-2"].isSelected)
        waitForRoomCount(1, in: app)
        tap("confirm-home", in: app)
        tap("home-floor", in: app)
        tap("一层", in: app)
        XCTAssertTrue(app.buttons.matching(NSPredicate(
            format: "identifier == %@ AND label CONTAINS %@", "home-floor", "一层"
        )).firstMatch.waitForExistence(timeout: 10), app.buttons["home-floor"].label)
        XCTAssertTrue(app.buttons["empty-floor-add-room"].waitForExistence(timeout: 8))
        tap(cardID, in: app)
        XCTAssertTrue(app.buttons["floor-1"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["floor-1"].isSelected)
        waitForRoomCount(0, in: app)
        tap("confirm-home", in: app)
        app.terminate()
        app.launchArguments = ["--ui-testing", "--ui-testing-dark"]
        app.launch()
        XCTAssertTrue(app.buttons[cardID].waitForExistence(timeout: 10))
        waitForEditor(in: app)
        waitForRoomCount(0, in: app)
        app.buttons["floor-2"].tap()
        waitForRoomCount(1, in: app)
        XCTAssertEqual(try roomSnapshot(in: app), upstairs)
        attachScreenshot("04-两层小屋渐进保存与深色恢复", app: app)
    }

    @MainActor
    private func freshApp(largeText: Bool = false) -> XCUIApplication {
        let app = XCUIApplication(bundleIdentifier: "com.qszjlzz.smartpaw.nest")
        // This flag only resets the app's dedicated UI-testing database.
        app.launchArguments = ["--ui-testing", "--reset-ui-testing-store"]
        if largeText { app.launchArguments.append("--ui-testing-large-type") }
        app.launch()
        app.launchArguments = ["--ui-testing"]
        if largeText { app.launchArguments.append("--ui-testing-large-type") }
        tap("create-first-space", in: app)
        tap("environment-home", in: app)
        tap("onboarding-next", in: app)
        XCTAssertTrue(app.buttons["more-bedrooms"].waitForExistence(timeout: 8))
        return app
    }

    @MainActor
    private func tap(_ id: String, in app: XCUIApplication) {
        let element = app.buttons[id].firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 15), id)
        if !element.isHittable { app.swipeUp() }
        element.tap()
    }

    @MainActor
    private func finishSetup(in app: XCUIApplication) {
        tap("onboarding-next", in: app)
        tap("confirm-layout", in: app)
        tap("create-space", in: app)
    }

    @MainActor
    private func waitForEditor(in app: XCUIApplication) {
        tap("rooms-and-layout", in: app)
        tap("home-edit-layout", in: app)
        XCTAssertTrue(app.buttons["confirm-home"].waitForExistence(timeout: 12))
    }

    @MainActor
    private func rooms(in app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "canvas-room-"))
    }

    @MainActor
    private func waitForRoomCount(_ count: Int, in app: XCUIApplication) {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count == %d", count), object: rooms(in: app))
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed)
    }

    @MainActor
    private func homeCard(in app: XCUIApplication, name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label == %@", "space-", "\(name)，继续布置")).firstMatch
    }

    @MainActor
    private func chooseCount(_ identifier: String, _ count: Int, in app: XCUIApplication) {
        let label = app.staticTexts["\(identifier)-count"]
        XCTAssertTrue(label.waitForExistence(timeout: 8))
        guard let current = Int(label.label) else { XCTFail(label.label); return }
        for _ in 0..<abs(current - count) {
            tap((current > count ? "less-" : "more-") + identifier, in: app)
        }
        XCTAssertEqual(label.label, String(count))
    }

    @MainActor
    private func drag(_ element: XCUIElement, dx: CGFloat, dy: CGFloat) {
        let origin = element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        origin.press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: dx, dy: dy)))
    }

    @MainActor
    private func roomSnapshot(in app: XCUIApplication) throws -> [String: RoomBounds] {
        var snapshot: [String: RoomBounds] = [:]
        for room in rooms(in: app).allElementsBoundByIndex { snapshot[room.identifier] = try bounds(of: room) }
        return snapshot
    }

    private struct RoomBounds: Equatable {
        let x: Int
        let y: Int
        let width: Int
        let depth: Int
    }

    private func bounds(of room: XCUIElement) throws -> RoomBounds {
        let value = try XCTUnwrap(room.value as? String)
        func integer(_ key: String) throws -> Int {
            let expression = try NSRegularExpression(pattern: "\\b\(key)=(-?[0-9]+)")
            let match = try XCTUnwrap(expression.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)), "Missing \(key) in room accessibility value: \(value)")
            let range = try XCTUnwrap(Range(match.range(at: 1), in: value))
            return try XCTUnwrap(Int(value[range]))
        }
        return try RoomBounds(x: integer("x"), y: integer("y"), width: integer("width"), depth: integer("depth"))
    }

    private func waitForBounds(of room: XCUIElement, matching condition: @escaping (RoomBounds) -> Bool) {
        let predicate = NSPredicate { _, _ in
            guard let actual = try? self.bounds(of: room) else { return false }
            return condition(actual)
        }
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed)
    }

    @MainActor
    private func attachScreenshot(_ name: String, app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
