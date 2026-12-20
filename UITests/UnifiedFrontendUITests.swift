import XCTest
import UIKit

/// Each case uses its own isolated store. Relaunches in a case retain that store.
@MainActor final class UnifiedFrontendUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "com.qszjlzz.smartpaw.nest")
    private func begin(_ options: [String] = []) {
        continueAfterFailure = false
        app.launchArguments = ["--ui-testing", "--reset-ui-testing-store"] + options
        app.launch()
        app.launchArguments = ["--ui-testing"] + options.filter { !$0.hasPrefix("--seed-") }
    }

    private func tap(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let hit = app.buttons[name].firstMatch
        XCTAssertTrue(hit.waitForExistence(timeout: 10), "Missing \(name)", file: file, line: line)
        if !hit.isHittable && hit.frame.midY > app.frame.maxY - 100 && !app.alerts.firstMatch.exists && !app.sheets.firstMatch.exists { app.swipeUp() }
        hit.tap()
    }

    private func shot(_ name: String) {
        let item = XCTAttachment(screenshot: app.screenshot())
        item.name = name
        item.lifetime = .keepAlways
        add(item)
    }

    private func create(_ type: String) {
        tap("create-first-space")
        tap("environment-" + type)
        tap("onboarding-next")
    }

    func testDirectoryFirstStepsAndTabOrder() {
        begin()
        create("home")
        tap("onboarding-next")
        tap("confirm-layout")
        tap("create-space")
        captureWhenReady("rooms-and-layout", "P06-first")
        tap("rooms-and-layout")
        captureWhenReady("empty-room-add-furniture", "P07-first")
        XCTAssertTrue(app.buttons["empty-room-add-item"].isHittable)
        XCTAssertTrue(app.buttons["area-organizing"].isHittable)
        XCTAssertTrue(app.buttons["enter-room-客厅"].label.contains("0件家具"))
        let strip = app.tabBars.firstMatch
        XCTAssertTrue(strip.isHittable)
        var previousX = CGFloat.zero
        for name in ["拍照", "空间", "物品", "收藏", "我的"] {
            let tab = strip.buttons[name].firstMatch
            XCTAssertTrue(tab.isHittable, name)
            XCTAssertGreaterThan(tab.frame.midX, previousX, name)
            previousX = tab.frame.midX
        }
        tab("物品")
        tab("空间")
        XCTAssertTrue(app.buttons["area-organizing"].waitForExistence(timeout: 8))
        tap("area-organizing")
        XCTAssertTrue(app.buttons["organizing-area"].waitForExistence(timeout: 12))
        tap("关闭")
        tap("empty-room-add-item")
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 10))
        shot("P21-first")
        tap("取消")
        tap("empty-room-add-furniture")
        captureWhenReady("add-furniture-desk", "P11-first")
        tap("取消")
        XCTAssertTrue(app.navigationBars["客厅"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["empty-room-add-item"].isHittable)
    }

    func testPreviewOpensDirectoryWithoutReplacingStoredHome() {
        begin(["--seed-desk-room", "--seed-linked-item"])
        XCTAssertTrue(app.buttons["rooms-and-layout"].waitForExistence(timeout: 18))
        app.terminate()
        app.launchArguments = ["--ui-testing", "--preview-room-directory"]
        app.launch()
        let add = app.buttons["empty-room-add-furniture"]
        XCTAssertTrue(add.waitForExistence(timeout: 18))
        let rooms = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'enter-room-'"))
        XCTAssertEqual(rooms.count, 5)
        XCTAssertTrue(app.buttons["enter-room-卫生间"].isHittable)
        XCTAssertTrue(app.tabBars.buttons["空间"].isSelected)
        shot("preview-room-directory")
        tab("收藏")
        tab("空间")
        XCTAssertTrue(add.waitForExistence(timeout: 8))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["rooms-and-layout"].waitForExistence(timeout: 10))
        app.terminate()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        tap("rooms-and-layout")
        XCTAssertEqual(rooms.count, 1)
        XCTAssertTrue(app.buttons["enter-room-主卧"].label.contains("1件物品"))
        XCTAssertFalse(add.exists)
    }

    func testDirectoryWithStoredItemAndLargeDarkText() {
        begin(["--seed-desk-room", "--seed-linked-item", "--ui-testing-large-type", "--ui-testing-dark"])
        tap("rooms-and-layout")
        captureWhenReady("enter-room-主卧", "P07-large")
        let bedroom = app.buttons["enter-room-主卧"]
        XCTAssertTrue(bedroom.label.contains("1件家具"))
        XCTAssertTrue(bedroom.label.contains("1件物品"))
        XCTAssertFalse(app.buttons["empty-room-add-furniture"].exists)
        XCTAssertTrue(app.tabBars.buttons["空间"].isSelected)
        tap("enter-room-主卧")
        XCTAssertTrue(app.navigationBars["主卧"].waitForExistence(timeout: 15))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["rooms-and-layout"].waitForExistence(timeout: 12))
    }

    func testFamilyOrderUndoResumeAndAllTabs() {
        begin()
        XCTAssertTrue(app.buttons["create-first-space"].waitForExistence(timeout: 15))
        shot("P01-start")
        tap("create-first-space")
        XCTAssertTrue(app.buttons["environment-home"].waitForExistence(timeout: 8))
        shot("P02-home")
        tap("environment-home")
        tap("onboarding-next")
        XCTAssertTrue(app.buttons["more-bedrooms"].waitForExistence(timeout: 5))
        shot("P03-rooms")
        tap("onboarding-next")
        XCTAssertTrue(app.buttons["confirm-layout"].waitForExistence(timeout: 6))
        let living = app.buttons["model-room-客厅"]
        let center = living.frame.midX
        tap("exchange-客厅")
        tap("exchange-主卧")
        XCTAssertTrue(app.buttons["undo-order"].isEnabled)
        XCTAssertGreaterThan(abs(living.frame.midX - center), 15)
        tap("undo-order")
        XCTAssertEqual(living.frame.midX, center, accuracy: 3)
        tap("exchange-客厅")
        tap("exchange-主卧")
        shot("P03-layout")
        app.terminate()
        app.launch()
        tap("create-first-space")
        XCTAssertTrue(app.buttons["confirm-layout"].waitForExistence(timeout: 8))
        XCTAssertGreaterThan(abs(living.frame.midX - center), 15)
        tap("confirm-layout")
        XCTAssertTrue(app.textFields["space-name"].waitForExistence(timeout: 6))
        shot("P04-confirm")
        tap("create-space")
        XCTAssertTrue(app.buttons["switch-space"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["switch-space"].label.contains("我的小家"))
        let saved = living.frame.midX
        shot("P06-space")
        app.terminate()
        app.launch()
        XCTAssertTrue(living.waitForExistence(timeout: 12))
        XCTAssertEqual(living.frame.midX, saved, accuracy: 3)
        tap("switch-model")
        XCTAssertTrue(app.buttons["switch-model"].label.contains("空间示意"))
        XCTAssertTrue(app.buttons["rooms-and-layout"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["switch-model"].waitForExistence(timeout: 5))
        let summary = app.descendants(matching: .any).matching(identifier: "floor-actual-layout").firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 10))
        XCTAssertEqual(summary.value as? String, "5 个房间，0 件家具")
        shot("P06-reality")
        tap("switch-model")
        tap("rooms-and-layout")
        captureWhenReady("home-edit-layout", "P07-rooms")
        tap("home-edit-layout")
        captureWhenReady("confirm-home", "P10-home")
        tap("confirm-home")
        XCTAssertTrue(app.buttons["switch-space"].waitForExistence(timeout: 12))
        app.terminate()
        app.launch()
        for (name, key) in [("拍照", "P17"), ("物品", "P25"), ("收藏", "P29"), ("我的", "P46"), ("空间", "P06")] {
            let button = app.tabBars.buttons[name]
            XCTAssertTrue(button.waitForExistence(timeout: 8))
            button.tap()
            XCTAssertTrue(button.isSelected)
            shot(key + "-tab")
        }
        XCTAssertEqual(app.tabBars.count, 1)
    }

    func testHomeDragAndExchangeBetweenFloorsRestoresBothLevels() {
        begin()
        create("home")
        tap("双层")
        tap("onboarding-next")
        let lounge = app.buttons["model-room-客厅"]
        let kitchen = app.buttons["model-room-厨房"]
        XCTAssertTrue(lounge.waitForExistence(timeout: 10))
        XCTAssertTrue(kitchen.waitForExistence(timeout: 10))
        let x = lounge.frame.midX
        let origin = lounge.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let destination = kitchen.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        origin.press(forDuration: 0.2, thenDragTo: destination)
        XCTAssertTrue(app.buttons["undo-order"].isEnabled)
        XCTAssertGreaterThan(abs(lounge.frame.midX - x), 10)
        tap("undo-order")
        XCTAssertEqual(lounge.frame.midX, x, accuracy: 3)
        tap("exchange-客厅")
        let size = app.sliders["room-size-客厅"]
        XCTAssertTrue(size.waitForExistence(timeout: 10))
        let previous = size.value as? String
        size.adjust(toNormalizedSliderPosition: 0.9)
        XCTAssertNotEqual(size.value as? String, previous)
        tap("2F")
        tap("exchange-主卧")
        XCTAssertTrue(lounge.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["model-room-主卧"].exists)
        shot("P03-loft")
        tap("confirm-layout")
        tap("create-space")
        let master = app.buttons["model-room-主卧"]
        XCTAssertTrue(master.waitForExistence(timeout: 15))
        XCTAssertFalse(lounge.exists)
        app.terminate()
        app.launch()
        XCTAssertTrue(master.waitForExistence(timeout: 20))
        tap("home-floor")
        tap("二层")
        XCTAssertTrue(lounge.waitForExistence(timeout: 10))
        XCTAssertFalse(master.exists)
        shot("P06-loft")
        tap("model-room-客厅")
        XCTAssertTrue(app.navigationBars["客厅"].waitForExistence(timeout: 20))
        let selected = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'house-room-' AND label CONTAINS '客厅'")).firstMatch
        XCTAssertTrue(selected.waitForExistence(timeout: 10))
        XCTAssertTrue(selected.isSelected)
        XCTAssertTrue(selected.isHittable)
        XCTAssertTrue(app.buttons["empty-room-add-furniture"].waitForExistence(timeout: 20))
        shot("P09-empty")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(lounge.waitForExistence(timeout: 12))
        XCTAssertFalse(master.exists)
        tap("rooms-and-layout")
        tap("enter-room-厨房")
        XCTAssertTrue(app.navigationBars["厨房"].waitForExistence(timeout: 15))
        let kitchenTab = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'house-room-' AND label CONTAINS '厨房'")).firstMatch
        XCTAssertTrue(kitchenTab.waitForExistence(timeout: 10))
        XCTAssertTrue(kitchenTab.isSelected)
        XCTAssertTrue(kitchenTab.isHittable)
        shot("P09-kitchen")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(lounge.waitForExistence(timeout: 12))
        prefix("space-").tap()
        XCTAssertTrue(app.navigationBars["客厅"].waitForExistence(timeout: 15))
        XCTAssertTrue(selected.isSelected)
    }

    func testDormBunkAndRestore() {
        begin()
        create("dorm")
        tap("下一个床型")
        tap("scene-spot-3")
        tap("下一个铺位")
        XCTAssertTrue(app.staticTexts["selected-scene-spot"].label.contains("下铺"))
        shot("P03-dorm")
        tap("onboarding-next")
        XCTAssertTrue(app.staticTexts["onboarding-summary"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["onboarding-summary"].label.contains("下铺"))
        shot("P04-bunk")
        tap("create-space")
        XCTAssertTrue(app.buttons["modify-scene"].waitForExistence(timeout: 10))
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["modify-scene"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.buttons["modify-scene"].label.contains("下铺"))
        shot("P06-dorm")
    }

    func testWorkspaceShapeAndScreenDarkMode() {
        begin(["--ui-testing-dark"])
        create("workspace")
        tap("下一个桌型")
        tap("下一个围挡")
        shot("P03-work")
        tap("onboarding-next")
        XCTAssertTrue(app.staticTexts["onboarding-summary"].label.contains("前屏风"))
        shot("P04-corner")
        tap("create-space")
        XCTAssertTrue(app.buttons["modify-scene"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["modify-scene"].label.contains("左 L 形"))
        shot("P06-work")
    }

    private func frontendFixture(_ options: [String] = []) throws {
        for (key, name) in [("FRONTEND_BEFORE", "OrganizingDeskFixture"), ("FRONTEND_AFTER", "OrganizingShelfFixture")] {
            let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: name, withExtension: "jpg"))
            app.launchEnvironment[key] = try Data(contentsOf: url).base64EncodedString()
        }
        begin(["--seed-frontend", "--organizing-photo-fixtures"] + options)
    }

    private func prefix(_ name: String, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let button = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", name)).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 15), name, file: file, line: line)
        if !button.isHittable { app.swipeUp() }
        return button
    }

    private func tab(_ name: String) {
        let button = app.tabBars.buttons[name]
        XCTAssertTrue(button.waitForExistence(timeout: 20))
        button.tap()
    }

    private func bringUp(_ name: String) {
        let button = app.buttons[name].firstMatch
        _ = button.waitForExistence(timeout: 5)
        for _ in 0..<5 {
            if button.exists && button.isHittable && button.frame.midY < app.frame.maxY - 104 { button.tap(); return }
            // Stay clear of the comparison slider and RealityKit's movable objects.
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.975, dy: 0.76))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.975, dy: 0.39))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        tap(name)
    }

    func testOrganizingReferenceAndResultComparison() throws {
        try frontendFixture()
        tap("home-continue-organizing")
        let reference = app.buttons["organizing-choose-reference"]
        XCTAssertTrue(reference.waitForExistence(timeout: 20))
        let layout = app.descendants(matching: .any)["organizing-diagram"].firstMatch
        XCTAssertTrue(layout.waitForExistence(timeout: 10))
        XCTAssertLessThanOrEqual(reference.frame.maxY, layout.frame.minY)
        XCTAssertTrue(layout.label.contains("学习资料，左后侧"))
        XCTAssertTrue(layout.label.contains("日用小物，左前侧"))
        let firstAction = app.descendants(matching: .any)["organizing-first-action"].firstMatch
        let start = app.buttons["organizing-begin"]
        XCTAssertTrue(firstAction.waitForExistence(timeout: 12))
        XCTAssertTrue(start.isHittable)
        XCTAssertTrue(app.buttons["organizing-preview-switch-first"].isHittable)
        XCTAssertLessThan(firstAction.frame.minY + 50, start.frame.minY, "第一步应露在底部按钮上方")
        shot("P36-plan")
        tap("organizing-choose-reference")
        XCTAssertTrue(app.buttons["organizing-reference-record"].firstMatch.waitForExistence(timeout: 12))
        shot("P35-reference")
        tap("organizing-reference-record")
        XCTAssertTrue(app.buttons["organizing-reference-apply"].waitForExistence(timeout: 10))
        tap("organizing-preference-中间留白")
        XCTAssertTrue(app.buttons["organizing-preference-中间留白"].isSelected)
        shot("P35-select")
        tap("organizing-reference-apply")
        XCTAssertTrue(app.buttons["organizing-current-reference"].waitForExistence(timeout: 12))
        tap("organizing-close")
        bringUp("home-recent-organizing")
        let before = app.buttons["organizing-compare-first"]
        XCTAssertTrue(before.waitForExistence(timeout: 14))
        shot("P41-comparison")
        let comparison = app.descendants(matching: .any)["organizing-compare"].firstMatch
        XCTAssertTrue(comparison.exists)
        let a = comparison.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let b = comparison.coordinate(withNormalizedOffset: CGVector(dx: 0.80, dy: 0.5))
        a.press(forDuration: 0.3, thenDragTo: b)
        XCTAssertFalse((comparison.value as? String ?? "").contains("50%"))
        before.tap()
        XCTAssertTrue((comparison.value as? String ?? "").contains("100%"))
        tap("organizing-compare-second")
        XCTAssertEqual(comparison.value as? String, "左图 0%")
        bringUp("result-growth")
        XCTAssertTrue(app.buttons["growth-history"].waitForExistence(timeout: 12))
        shot("P42-reward")
    }

    func testLargeTypePlanUsesStackedControlsAndCanShowOriginal() throws {
        // The presented sheet reads the system category independently of the SwiftUI root override.
        try frontendFixture(["--ui-testing-dark", "--ui-testing-large-type",
                             "-UIPreferredContentSizeCategoryName", UIContentSizeCategory.accessibilityLarge.rawValue])
        bringUp("home-continue-organizing")
        let reference = app.buttons["organizing-choose-reference"]
        XCTAssertTrue(reference.waitForExistence(timeout: 20))
        let diagram = app.buttons["organizing-preview-switch-first"]
        let original = app.buttons["organizing-preview-switch-second"]
        let start = app.buttons["organizing-begin"]
        XCTAssertTrue(original.waitForExistence(timeout: 10))
        XCTAssertLessThanOrEqual(diagram.frame.maxY, original.frame.minY)
        for button in [reference, diagram, original, start] {
            XCTAssertGreaterThanOrEqual(button.frame.minX, 0)
            XCTAssertLessThanOrEqual(button.frame.maxX, app.frame.maxX)
            XCTAssertGreaterThanOrEqual(button.frame.height, 44)
        }
        XCTAssertTrue(start.isHittable)
        shot("P36-large")
        bringUp("organizing-preview-switch-second")
        XCTAssertTrue(original.isSelected)
        let photo = app.descendants(matching: .any)["organizing-original-photo"].firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 10))
        XCTAssertFalse(diagram.isSelected)
        if !diagram.isHittable && diagram.frame.minY < 150 { app.swipeDown(velocity: .slow) }
        bringUp("organizing-preview-switch-first")
        XCTAssertTrue(diagram.isSelected)
        XCTAssertTrue(photo.waitForNonExistence(timeout: 8))
        tap("organizing-begin")
        XCTAssertTrue(app.staticTexts["organizing-progress"].waitForExistence(timeout: 15))
    }

    func testAccessiblePhotoComparisonKeepsAllActionsReachable() throws {
        try frontendFixture(["--ui-testing-dark", "--ui-testing-large-type",
                             "-UIPreferredContentSizeCategoryName", UIContentSizeCategory.accessibilityLarge.rawValue])
        bringUp("home-recent-organizing")
        let comparison = app.descendants(matching: .any)["organizing-compare"].firstMatch
        XCTAssertTrue(comparison.waitForExistence(timeout: 20))
        let first = app.buttons["organizing-compare-first"]
        let second = app.buttons["organizing-compare-second"]
        let reset = app.buttons["organizing-compare-reset"]
        for action in [first, second, reset] {
            XCTAssertTrue(action.waitForExistence(timeout: 10))
            XCTAssertGreaterThanOrEqual(action.frame.height, 44)
            XCTAssertGreaterThanOrEqual(action.frame.minX, 0)
            XCTAssertLessThanOrEqual(action.frame.maxX, app.frame.maxX)
        }
        XCTAssertFalse(first.frame.intersects(second.frame))
        XCTAssertFalse(first.frame.intersects(reset.frame))
        XCTAssertFalse(second.frame.intersects(reset.frame))
        shot("P41-large-compare")
        bringUp("organizing-compare-second")
        XCTAssertEqual(comparison.value as? String, "左图 0%")
        bringUp("organizing-compare-reset")
        XCTAssertEqual(comparison.value as? String, "左图 50%")
    }

    func testRecoveryPreservesNameAndPhotoOrKeepsOriginalOnly() {
        begin()
        tab("拍照")
        tap("try-item-photo")
        tap("photo-recognize")
        let name = app.textFields["recognized-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 12))
        XCTAssertEqual(name.value as? String, "无线耳机")
        name.tap()
        name.typeText(" Pro")
        let revised = name.value as? String
        XCTAssertTrue(revised?.contains("Pro") == true)
        bringUp("photo-recovery")
        captureWhenReady("手动继续", "M10-recognition")
        tap("再试一次")
        XCTAssertTrue(app.buttons["再试一次"].waitForNonExistence(timeout: 8))
        XCTAssertEqual(name.value as? String, revised)
        bringUp("photo-recovery")
        tap("手动继续")
        let editor = app.textFields["item-name"]
        XCTAssertTrue(editor.waitForExistence(timeout: 15))
        XCTAssertEqual(editor.value as? String, revised)
        tap("save-item")
        XCTAssertTrue(app.buttons["try-item-photo"].waitForExistence(timeout: 16))
        tap("try-item-photo")
        tap("photo-recognize")
        tap("sticker-open")
        XCTAssertTrue(app.buttons["sticker-apply"].waitForExistence(timeout: 12))
        // The recognition view stays in the hierarchy while its sticker sheet is up.
        let stickerRecovery = app.buttons["sticker-recovery"]
        XCTAssertTrue(stickerRecovery.waitForExistence(timeout: 12))
        XCTAssertEqual(stickerRecovery.label, "图片有误")
        if !stickerRecovery.isHittable { app.swipeUp() }
        XCTAssertTrue(stickerRecovery.wait(for: \.isHittable, toEqual: true, timeout: 10))
        stickerRecovery.tap()
        captureWhenReady("保留原图，稍后处理", "M10-sticker")
        tap("保留原图，稍后处理")
        XCTAssertTrue(app.buttons["photo-library"].waitForExistence(timeout: 18))
        tap("photo-library")
        let photos = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'photo-record-'"))
        XCTAssertTrue(photos.firstMatch.waitForExistence(timeout: 14))
        XCTAssertEqual(photos.count, 2)
        photos.firstMatch.tap()
        XCTAssertTrue(app.buttons["photo-convert"].waitForExistence(timeout: 8))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'photo-linked-'")).count, 0)
        tab("物品")
        let items = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'item-'"))
        XCTAssertTrue(items.firstMatch.waitForExistence(timeout: 12))
        XCTAssertEqual(items.count, 1)
        XCTAssertTrue(items.firstMatch.label.contains("Pro"))
    }

    func testItemFromPhotoPlanAndReturn() {
        begin()
        tab("拍照")
        XCTAssertTrue(app.buttons["try-item-photo"].waitForExistence(timeout: 8))
        shot("P17-camera")
        tap("try-item-photo")
        XCTAssertTrue(app.buttons["photo-recognize"].waitForExistence(timeout: 8))
        shot("P18-verify")
        tap("photo-recognize")
        XCTAssertTrue(app.textFields["recognized-name"].waitForExistence(timeout: 8))
        shot("P19-recognize")
        tap("sticker-open")
        XCTAssertTrue(app.buttons["sticker-apply"].waitForExistence(timeout: 8))
        shot("P20-sticker")
        tap("sticker-apply")
        XCTAssertTrue(app.textFields["item-name"].waitForExistence(timeout: 12))
        shot("P21-item")
        tap("save-item")
        tab("物品")
        let card = prefix("item-")
        XCTAssertTrue(card.label.contains("无线耳机"))
        let id = card.identifier
        shot("P25-library")
        card.tap()
        XCTAssertTrue(app.buttons["move-item"].waitForExistence(timeout: 8))
        shot("P26-item")
        tap("move-item")
        tap("position-manual")
        let input = app.textFields["position-text"]
        input.tap()
        input.typeText("Desk")
        let filled = app.textFields.matching(NSPredicate(format: "identifier == %@ AND value == %@", "position-text", "Desk")).firstMatch
        XCTAssertTrue(filled.waitForExistence(timeout: 10))
        shot("P27-location")
        tap("position-confirm")
        XCTAssertTrue(app.buttons["move-plan"].waitForExistence(timeout: 8))
        shot("P28-move")
        tap("move-plan")
        XCTAssertTrue(app.buttons["move-plan"].waitForNonExistence(timeout: 12))
        XCTAssertTrue(app.buttons["follow-plan"].waitForExistence(timeout: 18))
        XCTAssertTrue(app.buttons["move-item"].isHittable)
        XCTAssertTrue(app.buttons["cancel-plan"].isHittable)
        tap("move-item")
        XCTAssertTrue(app.buttons["position-manual"].waitForExistence(timeout: 10))
        tap("取消")
        XCTAssertTrue(app.staticTexts["item-plan"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["item-plan"].label, "Desk")
        tap("cancel-plan")
        XCTAssertTrue(app.buttons["follow-plan"].waitForNonExistence(timeout: 12))
        XCTAssertEqual(app.staticTexts["item-detail-location"].label, "待归位")
        tap("move-item")
        tap("position-manual")
        input.tap()
        input.typeText("Desk")
        XCTAssertTrue(filled.waitForExistence(timeout: 10))
        tap("position-confirm")
        tap("move-plan")
        XCTAssertTrue(app.buttons["follow-plan"].waitForExistence(timeout: 10))
        app.terminate()
        app.launch()
        tab("物品")
        tap(id)
        XCTAssertTrue(app.buttons["follow-plan"].waitForExistence(timeout: 18))
        XCTAssertEqual(app.staticTexts["item-plan"].label, "Desk")
        XCTAssertTrue(app.buttons["cancel-plan"].isHittable)
        shot("P26-plan")
        tap("follow-plan")
        tap("move-actual")
        XCTAssertTrue(app.buttons["follow-plan"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["item-detail-location"].label.contains("Desk"))
        tab("拍照")
        tap("photo-library")
        let picture = prefix("photo-record-")
        shot("P23-archive")
        picture.tap()
        XCTAssertTrue(prefix("photo-linked-").label.contains("无线耳机"))
        shot("P24-details")
    }

    func testProfileBadgeAndSynchronizationWalkthrough() throws {
        try frontendFixture()
        tab("我的")
        XCTAssertTrue(app.buttons["profile-identity"].waitForExistence(timeout: 12))
        shot("P46-profile")
        tap("profile-identity")
        tap("profile-icon-ProfileBox")
        shot("P46-edit")
        tap("save-profile")
        tap("award-wall")
        tap("award-Box")
        captureWhenReady("turn-award", "P46-badge")
        tap("turn-award")
        tap("完成")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        tap("profile-settings")
        XCTAssertTrue(app.buttons["account-experience"].waitForExistence(timeout: 12))
        shot("P46-settings")
        tap("account-experience")
        if app.buttons["mock-signin"].waitForExistence(timeout: 4) {
            shot("P48-login")
            tap("mock-signin")
        }
        XCTAssertTrue(app.buttons["mock-sync"].waitForExistence(timeout: 10))
        shot("P49-account")
        tap("mock-sync")
        tap("mock-sync-now")
        shot("P50-sync")
        tap("mock-conflict")
        captureWhenReady("resolve-example", "P52-conflict")
        tap("resolve-example")
        XCTAssertTrue(app.buttons["mock-sync-now"].waitForExistence(timeout: 6))
    }

    func testThemeAndAwardFiltersSurviveNavigation() throws {
        begin(["--seed-desk-room"])
        tab("我的")
        tap("award-wall")
        let earned = app.buttons["award-Box"]
        XCTAssertTrue(earned.waitForExistence(timeout: 12))
        shot("P46-awards")
        tap("待解锁")
        XCTAssertTrue(earned.waitForNonExistence(timeout: 10))
        tap("已获得")
        XCTAssertTrue(earned.waitForExistence(timeout: 10))
        tap("全部")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        tap("profile-settings")
        tap("深色")
        let dark = app.buttons["深色"].firstMatch
        XCTAssertTrue(dark.isSelected)
        shot("P46-dark")
        app.terminate()
        app.launch()
        tab("我的")
        tap("profile-settings")
        XCTAssertTrue(dark.waitForExistence(timeout: 12))
        XCTAssertTrue(dark.isSelected)
        tap("浅色")
        XCTAssertTrue(app.buttons["浅色"].firstMatch.isSelected)
        tap("跟随系统")
        XCTAssertTrue(app.buttons["跟随系统"].firstMatch.isSelected)
    }

    func testDuplicateReviewAndUnfinishedDraft() {
        begin()
        tab("物品")
        for name in ["Case", "case"] {
            tap("add-item")
            let field = app.textFields["item-name"]
            XCTAssertTrue(field.waitForExistence(timeout: 12))
            field.tap()
            field.typeText(name)
            tap("save-item")
            if name == "case" {
                XCTAssertTrue(app.buttons["duplicate-add"].waitForExistence(timeout: 8))
                shot("P22-duplicate")
                tap("duplicate-add")
            }
        }
        XCTAssertTrue(app.buttons["add-item"].waitForExistence(timeout: 10))
        tap("add-item")
        let field = app.textFields["item-name"]
        field.tap()
        field.typeText("Unfinished")
        tap("cancel-item")
        captureWhenReady("存为草稿", "M09-draft")
        tap("存为草稿")
        tab("我的")
        tap("unfinished-center")
        let draft = prefix("resume-item-")
        shot("P45-drafts")
        draft.tap()
        XCTAssertTrue(app.textFields["item-name"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.textFields["item-name"].value as? String, "Unfinished")
        tap("save-item")
        tab("物品")
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "item-")).count, 3)
    }

    private func type(_ value: String, into key: String, file: StaticString = #filePath, line: UInt = #line) {
        let field = app.textFields[key].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 15), key, file: file, line: line)
        if !field.isHittable { app.swipeUp() }
        field.tap()
        field.typeText(value)
    }

    private func captureWhenReady(_ key: String, _ title: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(app.buttons[key].firstMatch.waitForExistence(timeout: 18), key, file: file, line: line)
        shot(title)
    }

    /// RealityKit presents its first frame asynchronously. A rendered placement
    /// must contain more than the plain backdrop, even if the controls are ready.
    private func recordPlacementPreview() throws {
        let preview = app.descendants(matching: .any).matching(identifier: "placement-preview").firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 12))
        let deadline = Date().addingTimeInterval(16)
        repeat {
            let sample = try XCTUnwrap(preview.screenshot().image.cgImage)
            let context = try XCTUnwrap(CGContext(data: nil, width: 40, height: 32, bitsPerComponent: 8,
                                                  bytesPerRow: 40, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0))
            context.draw(sample, in: CGRect(x: 0, y: 0, width: 40, height: 32))
            let buffer = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
            let pixels = UnsafeBufferPointer(start: buffer, count: 40 * 32)
            if pixels.filter({ $0 < 206 }).count > pixels.count / 14 && pixels.contains(where: { $0 > 220 }) {
                shot("P12-room")
                return
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        } while Date() < deadline
        XCTFail("房间摆放预览仍为空白")
    }

    func testAddFurnitureCustomSectionAndLocateAfterRelaunch() throws {
        begin(["--seed-desk-room"])
        tap("model-room-主卧")
        captureWhenReady("add-furniture", "P09-bedroom")
        tap("add-furniture")
        captureWhenReady("add-furniture-cabinet", "P11-library")
        tap("add-furniture-cabinet")
        tap("placement-turn")
        let button = app.buttons["placement-turn"]
        XCTAssertNotEqual(button.value as? String, "正向")
        shot("P12-placement")
        tap("placement-mode")
        XCTAssertTrue(app.buttons["adjust-arrow.down.right"].waitForExistence(timeout: 10))
        let directions = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'adjust-arrow.' AND enabled == YES"))
        XCTAssertTrue(directions.firstMatch.waitForExistence(timeout: 8))
        directions.firstMatch.tap()
        try recordPlacementPreview()
        tap("save-furniture")
        captureWhenReady("open-furniture-storage", "P09-selected")
        let undo = app.buttons["undo-furniture"]
        let organize = app.buttons["organize-room"]
        XCTAssertTrue(undo.waitForExistence(timeout: 10))
        XCTAssertTrue(undo.isHittable)
        XCTAssertTrue(organize.exists)
        XCTAssertFalse(undo.frame.intersects(organize.frame))
        bringUp("open-furniture-storage")
        captureWhenReady("edit-sections", "P13-cabinet")
        tap("edit-sections")
        type("Tickets", into: "new-section-name")
        tap("append-section")
        let addedField = app.textFields.matching(NSPredicate(format: "identifier BEGINSWITH 'edit-section-'")).firstMatch
        XCTAssertTrue(addedField.waitForExistence(timeout: 10))
        XCTAssertEqual(addedField.value as? String, "Tickets")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 8))
        let addButton = app.buttons["append-section"]
        XCTAssertFalse(addButton.isEnabled)
        XCTAssertGreaterThanOrEqual(addButton.frame.minY, app.textFields["new-section-name"].frame.maxY)
        shot("P14-section")
        tap("save-structure")
        let section = prefix("storage-slot-section-")
        XCTAssertEqual(section.label, "Tickets")
        let key = section.identifier
        section.tap()
        tap("storage-add-first-item")
        type("Bus", into: "item-name")
        tap("save-item")
        let stored = prefix("stored-item-")
        XCTAssertTrue(stored.label.contains("Bus"))
        shot("P15-stored")
        app.terminate()
        app.launch()
        tap("switch-model")
        let floor = app.descendants(matching: .any).matching(identifier: "floor-actual-layout").firstMatch
        XCTAssertTrue(floor.waitForExistence(timeout: 12))
        XCTAssertEqual(floor.value as? String, "1 个房间，2 件家具")
        XCTAssertTrue(app.buttons["rooms-and-layout"].waitForExistence(timeout: 8))
        shot("P06-furnished")
        tab("物品")
        let card = prefix("item-")
        XCTAssertTrue(card.label.contains("Tickets"))
        card.tap()
        tap("locate-item")
        XCTAssertTrue(app.buttons[key].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons[key].isSelected)
        tap("edit-sections")
        let remove = prefix("remove-section-")
        XCTAssertFalse(remove.isEnabled)
        shot("P14-protected")
    }

    func testFurnitureUndoAndRoomOrganizingRemainSeparate() {
        begin(["--seed-desk-room"])
        tap("model-room-主卧")
        tap("add-furniture")
        tap("add-furniture-cabinet")
        tap("save-furniture")
        let undo = app.buttons["undo-furniture"]
        let organize = app.buttons["organize-room"]
        XCTAssertTrue(undo.waitForExistence(timeout: 12))
        XCTAssertTrue(organize.exists)
        XCTAssertFalse(undo.frame.intersects(organize.frame))
        bringUp("organize-room")
        XCTAssertTrue(app.buttons["organizing-import-file"].waitForExistence(timeout: 12))
        tap("关闭")
        tap("undo-furniture")
        XCTAssertTrue(undo.waitForNonExistence(timeout: 8))
        XCTAssertFalse(app.buttons["open-furniture-storage"].exists)
        let pieces = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'furniture-'"))
        XCTAssertEqual(pieces.count, 1)
        XCTAssertTrue(pieces.firstMatch.label.contains("书桌"))
        app.terminate()
        app.launch()
        tap("switch-model")
        let floor = app.descendants(matching: .any).matching(identifier: "floor-actual-layout").firstMatch
        XCTAssertTrue(floor.waitForExistence(timeout: 12))
        XCTAssertEqual(floor.value as? String, "1 个房间，1 件家具")
    }

    func testRenameCanCancelFailedSaveWithoutChangingRoom() {
        begin(["--seed-desk-room", "--ui-testing-fail-first-layout-save"])
        tap("rooms-and-layout")
        tap("home-edit-layout")
        let room = prefix("canvas-room-")
        let originalID = room.identifier
        XCTAssertEqual(room.label, "主卧")
        room.tap()
        tap("rename-room")
        tap("clear-place-name")
        type("Library", into: "rename-room-field")
        tap("save-place-name")
        XCTAssertTrue(app.staticTexts["暂时没有保存，请重试。"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.textFields["rename-room-field"].value as? String, "Library")
        tap("cancel-place-name")
        XCTAssertTrue(app.textFields["rename-room-field"].waitForNonExistence(timeout: 10))
        XCTAssertEqual(app.buttons[originalID].label, "主卧")
        XCTAssertFalse(app.buttons["undo-edit"].isEnabled)
        tap("confirm-home")
        XCTAssertTrue(app.buttons["model-room-主卧"].waitForExistence(timeout: 15))
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["model-room-主卧"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["model-room-Library"].exists)
    }

    func testRenamingSpaceAndFurnitureKeepsLinkedItem() {
        begin(["--seed-desk-room", "--seed-linked-item"])

        func rename(_ fieldID: String, to value: String, screenshot: String) {
            let field = app.textFields[fieldID]
            XCTAssertTrue(field.waitForExistence(timeout: 12))
            tap("clear-place-name")
            let save = app.buttons["save-place-name"]
            XCTAssertFalse(save.isEnabled)
            type(value, into: fieldID)
            let entered = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: field)
            XCTAssertEqual(XCTWaiter.wait(for: [entered], timeout: 10), .completed)
            XCTAssertTrue(save.isEnabled)
            shot(screenshot)
            tap("save-place-name")
            XCTAssertTrue(field.waitForNonExistence(timeout: 10))
        }

        tap("switch-space")
        let menu = prefix("manage-space-")
        let menuID = menu.identifier
        menu.tap()
        tap("改名")
        rename("rename-space-field", to: "Lake House", screenshot: "M02-save")
        XCTAssertTrue(app.buttons[menuID].label.contains("Lake House"))
        tap("关闭")
        XCTAssertTrue(app.buttons["switch-space"].label.contains("Lake House"))
        tap("model-room-主卧")
        let desk = prefix("furniture-")
        let deskID = desk.identifier
        desk.tap()
        bringUp("rename-furniture")
        rename("rename-furniture-name", to: "Oak Desk", screenshot: "M02-desk")
        XCTAssertTrue(app.buttons[deskID].label.contains("Oak Desk"))

        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["switch-space"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["switch-space"].label.contains("Lake House"))
        tab("物品")
        let item = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'item-' AND label CONTAINS 'Pending Notebook'")).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 12))
        item.tap()
        let location = app.descendants(matching: .any).matching(identifier: "item-detail-location").firstMatch
        XCTAssertTrue(location.waitForExistence(timeout: 12))
        for label in ["Lake House", "主卧", "Oak Desk", "上抽屉"] {
            XCTAssertTrue(location.label.contains(label), location.label)
        }
        shot("P26-renamed")
    }

    func testReviewTransferAndArchive() {
        begin(["--seed-desk-room", "--seed-linked-item"])
        tap("switch-space")
        let menu = prefix("manage-space-")
        shot("M03-switcher")
        menu.tap()
        captureWhenReady("改名", "P08-manage")
        tap("改名")
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 8))
        let oldName = app.textFields["rename-space-field"].value as? String
        shot("M02-name")
        tap("clear-place-name")
        tap("cancel-place-name")
        XCTAssertTrue(app.textFields["rename-space-field"].waitForNonExistence(timeout: 8))
        XCTAssertTrue(menu.label.contains(oldName ?? "missing original name"))
        menu.tap()
        tap("归档空间")
        tap("确认归档")
        let entry = prefix("restore-space-")
        shot("P08-archived")
        entry.tap()
        tap("model-room-主卧")
        prefix("furniture-").tap()
        bringUp("remove-furniture")
        captureWhenReady("transfer-all", "P16-removal")
        tap("transfer-all")
        tap("position-manual")
        type("Shelf A", into: "position-text")
        tap("position-confirm")
        tap("review-removal")
        captureWhenReady("确认移除", "M08-remove")
        tap("确认移除")
        XCTAssertTrue(app.buttons["empty-room-add-furniture"].waitForExistence(timeout: 15))
        app.terminate()
        app.launch()
        tab("物品")
        let card = prefix("item-")
        XCTAssertTrue(card.label.contains("Shelf A"))
        card.tap()
        XCTAssertFalse(app.buttons["locate-item"].exists)
        tap("set-item-state")
        captureWhenReady("借出", "M11-state")
        tap("借出")
        let changed = app.buttons.matching(NSPredicate(format: "identifier == %@ AND value == %@", "set-item-state", "借出")).firstMatch
        XCTAssertTrue(changed.waitForExistence(timeout: 8))
        shot("P26-loan")
        app.terminate()
        app.launch()
        tab("物品")
        prefix("item-").tap()
        XCTAssertTrue(app.buttons["set-item-state"].waitForExistence(timeout: 12))
        XCTAssertEqual(app.buttons["set-item-state"].value as? String, "借出")
        XCTAssertTrue(app.staticTexts["item-detail-location"].label.contains("Shelf A"))
    }

    func testPausedReviewAndPartialCompletion() throws {
        try frontendFixture()
        tap("home-continue-organizing")
        bringUp("organizing-conditions")
        captureWhenReady("save-conditions", "P34-before")
        tap("save-conditions")
        tap("organizing-begin")
        captureWhenReady("organizing-complete-group", "P37-step")
        bringUp("pause-journey")
        captureWhenReady("resume-journey", "P38-paused")
        type("Tomorrow", into: "resume-note")
        tap("keep-paused")
        app.terminate()
        app.launch()
        tap("home-continue-organizing")
        XCTAssertTrue(app.textFields["resume-note"].waitForExistence(timeout: 14))
        XCTAssertEqual(app.textFields["resume-note"].value as? String, "Tomorrow")
        tap("resume-journey")
        tap("organizing-complete-group")
        bringUp("review-partial")
        captureWhenReady("confirm-completion", "P40-partial")
        tap("confirm-completion")
        XCTAssertTrue(app.staticTexts["pause-count"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["pause-count"].label.contains("1 / 2"))
        tap("resume-journey")
        tap("organizing-complete-group")
        captureWhenReady("confirm-completion", "P40-review")
        tap("back-to-steps")
        XCTAssertTrue(app.staticTexts["organizing-progress"].label.contains("1 / 2"))
        tap("organizing-complete-group")
        tap("confirm-completion")
        captureWhenReady("organizing-after-photo", "P41-without-comparison")
        XCTAssertFalse(app.buttons["organizing-compare-first"].exists)
        bringUp("result-growth")
        XCTAssertTrue(app.buttons["growth-history"].waitForExistence(timeout: 12))
    }

    func testDailyResetAndBaselineSelection() throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "OrganizingDeskFixture", withExtension: "jpg"))
        app.launchEnvironment["ORGANIZING_TEST_INITIAL"] = try Data(contentsOf: url).base64EncodedString()
        try frontendFixture()
        tap("home-start-organizing")
        captureWhenReady("area-daily-reset", "P33-area")
        tap("area-daily-reset")
        captureWhenReady("select-baseline", "P39-baseline")
        tap("select-baseline")
        let baseline = prefix("baseline-")
        shot("M12-baselines")
        baseline.tap()
        XCTAssertFalse(app.buttons["start-reset"].isEnabled)
        bringUp("organizing-test-photo")
        XCTAssertTrue(app.buttons["start-reset"].isEnabled)
        tap("start-reset")
        captureWhenReady("organizing-current-reference", "P36-reset")
        tap("organizing-begin")
        XCTAssertTrue(app.staticTexts["organizing-progress"].waitForExistence(timeout: 16))
        XCTAssertTrue(app.staticTexts["organizing-progress"].label.contains("0 / 1"))
    }

    func testSharePreviewLocalBackupAndRestore() {
        begin()
        tab("收藏")
        captureWhenReady("share-import", "P29-empty")
        tap("share-import")
        captureWhenReady("parse-share", "P32-share")
        XCTAssertFalse(app.buttons["parse-share"].isEnabled)
        type("https://example.org/desk", into: "share-url")
        tap("parse-share")
        captureWhenReady("save-inspiration", "P31-confirm-share")
        type("My desk", into: "inspiration-title")
        tap("save-inspiration")
        let item = prefix("inspiration-")
        XCTAssertTrue(item.label.contains("My desk"))
        shot("P29-collection")
        item.tap()
        captureWhenReady("apply-inspiration", "P30-collection")
        tab("我的")
        tap("profile-settings")
        tap("create-snapshot")
        tap("知道了")
        tap("backup-list")
        prefix("snapshot-manual-").tap()
        captureWhenReady("preview-restore", "P51-preview")
        tap("preview-restore")
        tap("备份当前数据并恢复")
        XCTAssertTrue(app.buttons["backup-list"].waitForExistence(timeout: 15))
        app.terminate()
        app.launch()
        tab("收藏")
        XCTAssertTrue(prefix("inspiration-").label.contains("My desk"))
    }

    func testGrowthAndLedgerInDarkMode() throws {
        let before = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "OrganizingDeskFixture", withExtension: "jpg"))
        let after = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "OrganizingShelfFixture", withExtension: "jpg"))
        app.launchEnvironment["FRONTEND_BEFORE"] = try Data(contentsOf: before).base64EncodedString()
        app.launchEnvironment["FRONTEND_AFTER"] = try Data(contentsOf: after).base64EncodedString()
        begin(["--seed-frontend", "--ui-testing-dark"])
        tab("我的")
        bringUp("profile-growth")
        let preview = prefix("growth-preview-")
        shot("P42-room")
        preview.tap()
        captureWhenReady("upgrade-window", "P43-upgrade")
        XCTAssertTrue(app.buttons["upgrade-window"].isEnabled)
        tap("upgrade-window")
        captureWhenReady("确认升级", "M14-upgrade")
        tap("确认升级")
        tap("growth-history")
        let entries = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'growth-entry-'"))
        XCTAssertTrue(entries.firstMatch.waitForExistence(timeout: 12))
        XCTAssertEqual(entries.count, 2)
        shot("P44-ledger")
        entries.firstMatch.tap()
        captureWhenReady("关闭", "M13-entry")
    }

    func testAccessibilitySizeGuideAndInventoryFilters() {
        begin(["--ui-testing-dark", "--ui-testing-large-type", "--seed-desk-room", "--seed-linked-item"])
        tap("home-options")
        captureWhenReady("功能导览", "M01-options")
        tap("功能导览")
        captureWhenReady("收起", "P05-guide")
        tap("收起")
        tap("rooms-and-layout")
        tap("home-edit-layout")
        captureWhenReady("editor-back", "P10-large")
        tap("editor-back")
        tab("物品")
        tap("inventory-options")
        tap("分类管理")
        captureWhenReady("category-save", "M04-categories")
        type("Tools", into: "category-name")
        tap("category-save")
        tap("完成")
        tap("inventory-options")
        tap("筛选排序")
        shot("M05-filters")
        tap("完成")
        tab("我的")
        captureWhenReady("profile-settings", "P46-large")
        tap("profile-settings")
        bringUp("create-snapshot")
        tap("知道了")
        shot("P51-large")
    }
    func testCameraDenialAndNativeLibraryCancelKeepDraftEmpty() {
        begin(["--test-camera-denied"])
        tab("拍照")
        tap("take-photo")
        captureWhenReady("打开设置", "M07-permission")
        tap("取消")
        tap("import-photo")
        let photos = app.images.matching(identifier: "PXGGridLayout-Info")
        let cancel = app.buttons.matching(NSPredicate(format: "label IN %@", ["Cancel", "取消", "Close", "关闭"])).firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 35))
        let gallery = app.scrollViews.otherElements.images.firstMatch
        let empty = app.staticTexts.matching(NSPredicate(format: "label IN %@", ["No Photos or Videos", "没有照片或视频", "No Photos", "暂无照片"])).firstMatch
        let loaded = photos.firstMatch.waitForExistence(timeout: 55) || gallery.waitForExistence(timeout: 5) || empty.exists
        if loaded { shot("M06-photos") }
        else { shot("picker-unavailable") }
        cancel.tap()
        XCTAssertTrue(app.buttons["try-item-photo"].waitForExistence(timeout: 12))
        tap("photo-library")
        XCTAssertTrue(app.buttons["import-photo"].waitForExistence(timeout: 12))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'photo-record-'")).count, 0)
        tab("物品")
        XCTAssertTrue(app.buttons["add-item"].waitForExistence(timeout: 8))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'item-'")).count, 0)
    }
}
