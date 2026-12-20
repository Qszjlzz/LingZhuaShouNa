import XCTest
import UIKit

@MainActor final class CollectionFlowUITests: XCTestCase {
    func testLinklessTextSearchEditAndRelaunch() throws {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: "com.qszjlzz.smartpaw.nest")
        app.launchArguments = ["--ui-testing", "--reset-ui-testing-store", "--open-collections"]
        app.launch()
        app.launchArguments = ["--ui-testing", "--open-collections"]
        XCTAssertTrue(app.buttons["add-inspiration"].waitForExistence(timeout: 15))
        app.buttons["add-inspiration"].tap()
        XCTAssertTrue(app.buttons["save-inspiration"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["save-inspiration"].isEnabled)
        enter("A quiet desktop", in: app.textFields["inspiration-title"])
        enter("Leave room for writing", in: app.textFields["inspiration-body"])
        enter("workspace, warm", in: app.textFields["inspiration-tags"])
        XCTAssertTrue(app.buttons["save-inspiration"].isEnabled)
        app.buttons["save-inspiration"].tap()
        let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "inspiration-")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5)); let recordID = card.identifier
        shot("linkless-saved", app)
        app.terminate(); app.launch()
        XCTAssertTrue(app.buttons[recordID].waitForExistence(timeout: 8))
        card.tap()
        XCTAssertTrue(app.staticTexts["Leave room for writing"].exists)
        XCTAssertFalse(app.buttons["open-inspiration-source"].exists)
        app.buttons["收藏操作"].tap(); app.buttons["编辑"].tap()
        let title = app.textFields["inspiration-title"]
        app.buttons["clear-inspiration-title"].tap()
        enter("Desk revised", in: title)
        shot("P31-edit", app)
        app.buttons["save-inspiration"].tap()
        XCTAssertTrue(app.staticTexts["Desk revised"].waitForExistence(timeout: 5))
        app.terminate(); app.launch()
        XCTAssertTrue(app.buttons[recordID].waitForExistence(timeout: 8))
        let search = app.searchFields.firstMatch
        if !search.isHittable { app.swipeDown() }
        search.tap(); search.typeText("warm\n")
        XCTAssertTrue(app.buttons[recordID].waitForExistence(timeout: 5))
        app.buttons[recordID].tap(); app.buttons["收藏操作"].tap(); app.buttons["删除收藏"].tap()
        app.buttons["删除收藏"].tap()
        // Search presentation may still be active after popping the deleted detail.
        if app.buttons["Cancel"].exists { app.buttons["Cancel"].tap() }
        if app.buttons["取消"].exists { app.buttons["取消"].tap() }
        XCTAssertFalse(app.buttons[recordID].exists)
        app.terminate(); app.launch()
        XCTAssertTrue(app.buttons["收藏一条灵感"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons[recordID].exists)
        XCTAssertTrue(app.staticTexts["把喜欢的摆法留下"].exists)
        shot("deleted-linkless-only", app)
    }
    // Clipboard contains the unmodified text copied by Xiaohongshu's own share menu.
    // Photos are the two verified images of that same note, imported via simctl addmedia.
    func testZRealXHSClipboardPhotosAndRelaunch() throws {
        // Exact string copied from Xiaohongshu's own Copy Link action, captured for repeatable UI runs.
        UIPasteboard.general.string = """
        44 【宿舍好物分享|欢迎参观我的宿舍桌面 - 示例作者（在校版） | 小红书 - 你的生活兴趣社区】 😆 DemoShare 😆 https://www.xiaohongshu.com/discovery/item/000000000000000000000001?source=webshare&xsec_token=example&xsec_source=pc_share
        """
        let app = XCUIApplication(bundleIdentifier: "com.qszjlzz.smartpaw.nest")
        app.launchArguments = ["--ui-testing", "--open-collections"]
        app.launch()
        app.buttons["paste-shared-collection"].tap()
        let title = app.textFields["inspiration-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.value as? String, "宿舍好物分享|欢迎参观我的宿舍桌面")
        XCTAssertEqual(app.textFields["inspiration-author"].value as? String, "示例作者（在校版）")
        let url = try XCTUnwrap(app.textFields["inspiration-url"].value as? String)
        XCTAssertTrue(url.contains("xsec_token=")); XCTAssertTrue(url.contains("xsec_source=pc_share"))
        app.buttons["inspiration-photos"].tap()
        let thumbnails = app.images.matching(identifier: "PXGGridLayout-Info")
        XCTAssertTrue(thumbnails.firstMatch.waitForExistence(timeout: 20))
        thumbnails.element(boundBy: 0).tap(); thumbnails.element(boundBy: 1).tap()
        shot("system-picker-two-real-xhs-photos", app)
        app.buttons.matching(NSPredicate(format: "label == '添加' OR label == 'Add'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["save-inspiration"].waitForExistence(timeout: 8))
        app.buttons["save-inspiration"].tap()
        let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'inspiration-' AND label CONTAINS %@", "宿舍好物分享")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 8)); let id = card.identifier
        shot("native-real-xhs-collection-navigation", app)
        app.terminate(); app.launch()
        XCTAssertTrue(app.buttons[id].waitForExistence(timeout: 8)); app.buttons[id].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "示例作者（在校版）")).firstMatch.exists)
        XCTAssertTrue(app.staticTexts["2 张图片 · 左右滑动查看"].exists)
        XCTAssertTrue(app.buttons["open-inspiration-source"].exists)
        shot("real-xhs-detail-after-relaunch", app)
        app.scrollViews["inspiration-images"].swipeLeft()
        shot("real-xhs-second-photo-after-relaunch", app)
    }
    func testSystemShareExtensionProbe() throws {
        guard let sourceURL = ProcessInfo.processInfo.environment["TEST_PUBLIC_NOTE_URL"],
              let source = URL(string: sourceURL), source.scheme == "https",
              source.host == "www.xiaohongshu.com" else {
            throw XCTSkip("Supply a public demo note URL for this network integration test.")
        }
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        safari.open(source)
        XCTAssertTrue(safari.buttons["ShareButton"].waitForExistence(timeout: 15))
        _ = safari.buttons["ReloadButton"].waitForExistence(timeout: 20)
        safari.buttons["ShareButton"].tap()
        _ = safari.buttons["更多"].waitForExistence(timeout: 10)
        print("SAFARI_SHARE_TREE_BEGIN\n" + safari.debugDescription + "\nSAFARI_SHARE_TREE_END")
        shot("safari-system-share-menu", safari)
        let shareTarget = safari.cells.matching(NSPredicate(format: "label CONTAINS %@", "灵爪收纳")).firstMatch
        XCTAssertTrue(shareTarget.waitForExistence(timeout: 8))
        shareTarget.tap()
        XCTAssertTrue(safari.textViews["share-import-text"].waitForExistence(timeout: 12))
        XCTAssertTrue(safari.buttons["share-save"].isEnabled)
        shot("xhs-note-in-share-extension", safari)
        safari.buttons["share-save"].tap()
        let app = XCUIApplication(bundleIdentifier: "com.qszjlzz.smartpaw.nest")
        app.activate()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'pending-' ")).firstMatch.waitForExistence(timeout: 12))
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'pending-' ")).firstMatch.tap()
        XCTAssertTrue(app.textFields["inspiration-title"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.textFields["inspiration-url"].value as? String == nil || (app.textFields["inspiration-url"].value as? String)?.contains(source.lastPathComponent) == true)
        app.textFields["inspiration-title"].tap(); app.textFields["inspiration-title"].typeText("系统分享导入原帖")
        app.buttons["save-inspiration"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'inspiration-' AND label CONTAINS %@", "系统分享导入原帖")).firstMatch.waitForExistence(timeout: 10))
        shot("xhs-extension-saved-to-native-library", app)
    }
    func testXHSLinkOnlyPreview() throws {
        guard let sourceURL = ProcessInfo.processInfo.environment["TEST_PUBLIC_NOTE_URL"],
              let source = URL(string: sourceURL), source.scheme == "https",
              source.host == "www.xiaohongshu.com",
              let expectedTitle = ProcessInfo.processInfo.environment["TEST_PUBLIC_NOTE_TITLE"],
              !expectedTitle.isEmpty else {
            throw XCTSkip("Supply a public demo note URL and title for this network integration test.")
        }
        let app = XCUIApplication(bundleIdentifier: "com.qszjlzz.smartpaw.nest")
        app.launchArguments = ["--ui-testing", "--open-collections"]
        app.launch()
        app.buttons["add-inspiration"].tap()
        enter(sourceURL, in: app.textFields["inspiration-url"])
        app.buttons["fetch-inspiration-preview"].tap()
        let status = app.staticTexts["inspiration-status"]
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label BEGINSWITH %@", "已获取标题，但未取得可用封面"), object: status)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 25), .completed)
        XCTAssertTrue((app.textFields["inspiration-title"].value as? String)?.contains(expectedTitle) == true)
        shot("xhs-link-only-auto-title-and-cover", app)
        app.buttons["save-inspiration"].tap()
        let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'inspiration-' AND label CONTAINS %@", expectedTitle)).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 8)); let id = card.identifier
        app.terminate(); app.launch()
        XCTAssertTrue(app.buttons[id].waitForExistence(timeout: 8)); app.buttons[id].tap()
        XCTAssertTrue(app.staticTexts["没有图片，回到列表也仍能打开原帖"].exists)
        shot("xhs-automatic-cover-after-relaunch", app)
    }
    func testPublicWebsitePreview() throws {
        let app = XCUIApplication(bundleIdentifier: "com.qszjlzz.smartpaw.nest")
        app.launchArguments = ["--ui-testing", "--open-collections"]
        app.launch()
        app.buttons["add-inspiration"].tap()
        enter("https://www.apple.com", in: app.textFields["inspiration-url"])
        app.buttons["fetch-inspiration-preview"].tap()
        let status = app.staticTexts["inspiration-status"]
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label BEGINSWITH %@", "已获取"), object: status)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 25), .completed)
        XCTAssertTrue((app.textFields["inspiration-title"].value as? String)?.localizedCaseInsensitiveContains("Apple") == true)
        shot("live-apple-metadata-preview", app)
        app.buttons["取消"].tap()
        if app.buttons["放弃修改"].waitForExistence(timeout: 3) { app.buttons["放弃修改"].tap() }
    }
    func testLargeDarkProfileAndBackupEntry() throws {
        let app = XCUIApplication(bundleIdentifier: "com.qszjlzz.smartpaw.nest")
        app.launchArguments = ["--ui-testing", "--reset-ui-testing-store", "--ui-testing-dark", "--ui-testing-large-type"]
        app.launch()
        continueAfterFailure = false
        let profile = app.tabBars.buttons["我的"].firstMatch
        XCTAssertTrue(profile.waitForExistence(timeout: 15))
        profile.tap()
        let identity = app.buttons["profile-identity"]
        XCTAssertTrue(identity.waitForExistence(timeout: 12))
        shot("native-large-dark-profile", app)
        identity.tap()
        let field = app.textFields["profile-name"]
        XCTAssertTrue(field.waitForExistence(timeout: 12))
        XCTAssertTrue(field.isHittable)
        app.buttons["取消"].firstMatch.tap()
        app.buttons["profile-settings"].tap()
        let export = app.buttons["export-backup"]
        XCTAssertTrue(export.waitForExistence(timeout: 12))
        for _ in 0..<8 where !export.isHittable { app.swipeUp() }
        XCTAssertTrue(export.isHittable); export.tap()
        let saveAction = app.buttons.matching(NSPredicate(format: "label IN %@", ["保存", "存储", "移动", "Save", "Move"])).firstMatch
        // Files can launch cold, especially with accessibility font sizes.
        XCTAssertTrue(saveAction.waitForExistence(timeout: 85))
        XCTAssertTrue(saveAction.isHittable)
        XCTAssertFalse(app.alerts.firstMatch.exists)
        let cancel = app.buttons.matching(NSPredicate(format: "label IN %@", ["取消", "Cancel"])).firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 8))
        cancel.tap()
        XCTAssertTrue(saveAction.waitForNonExistence(timeout: 10))
        XCTAssertTrue(export.waitForExistence(timeout: 10))
        XCTAssertFalse(app.alerts.firstMatch.exists)
        shot("P51-return", app)
    }

    func testDemoIsolation() throws {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: "com.qszjlzz.smartpaw.nest")
        app.launchArguments = ["--ui-testing", "--reset-ui-testing-store"]
        app.launch()
        try XCTUnwrap(app.tabBars.buttons.matching(identifier: "我的").allElementsBoundByIndex.first(where: { $0.isHittable })).tap()
        let demo = app.buttons["open-demo"]
        for _ in 0..<4 where !demo.isHittable { app.swipeUp() }
        XCTAssertTrue(demo.waitForExistence(timeout: 8)); demo.tap()
        XCTAssertTrue(app.buttons["退出演示"].waitForExistence(timeout: 12))
        try XCTUnwrap(app.tabBars.buttons.matching(identifier: "物品").allElementsBoundByIndex.first(where: { $0.isHittable })).tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "item-")).firstMatch.waitForExistence(timeout: 8))
        try XCTUnwrap(app.tabBars.buttons.matching(identifier: "我的").allElementsBoundByIndex.first(where: { $0.isHittable })).tap()
        let task = app.buttons["profile-continue-steps"]
        XCTAssertTrue(task.waitForExistence(timeout: 15))
        XCTAssertTrue(task.label.contains("桌面只留下常用的"))
        XCTAssertTrue(task.label.contains("继续整理"))
        task.tap()
        let step = app.buttons["把线材分类放回"]
        XCTAssertTrue(step.waitForExistence(timeout: 12))
        XCTAssertFalse(step.isSelected)
        step.tap()
        XCTAssertTrue(step.isSelected)
        shot("P37-checklist", app)
        app.buttons["完成"].tap()
        XCTAssertTrue(task.waitForNonExistence(timeout: 12))
        XCTAssertTrue(app.buttons["exit-demo"].waitForExistence(timeout: 12))
        shot("P46-demo", app)
        app.buttons["exit-demo"].tap()
        XCTAssertTrue(app.buttons["exit-demo"].waitForNonExistence(timeout: 12))
        try XCTUnwrap(app.tabBars.buttons.matching(identifier: "物品").allElementsBoundByIndex.first(where: { $0.isHittable })).tap()
        XCTAssertTrue(app.buttons["记下第一件"].waitForExistence(timeout: 8))
        app.terminate(); app.launchArguments = ["--ui-testing"]; app.launch()
        try XCTUnwrap(app.tabBars.buttons.matching(identifier: "物品").allElementsBoundByIndex.first(where: { $0.isHittable })).tap()
        XCTAssertTrue(app.buttons["记下第一件"].waitForExistence(timeout: 8))
    }

    func testNavigationFiveEntries() throws {
        let app = XCUIApplication(bundleIdentifier: "com.qszjlzz.smartpaw.nest")
        app.launchArguments = ["--ui-testing", "--open-collections"]
        app.launch()
        for tab in ["我的", "物品", "空间", "拍照", "收藏"] {
            let button = app.tabBars.buttons[tab]
            XCTAssertTrue(button.waitForExistence(timeout: 8)); button.tap()
            XCTAssertTrue(button.isSelected)
        }
        XCTAssertTrue(app.buttons["add-inspiration"].exists)
        XCTAssertEqual(app.tabBars.count, 1)
        shot("native-five-entry-navigation", app)
    }
    private func enter(_ text: String, in field: XCUIElement) {
        let app = XCUIApplication(bundleIdentifier: "com.qszjlzz.smartpaw.nest")
        XCTAssertTrue(field.waitForExistence(timeout: 12))
        if !field.isHittable || field.frame.midY > app.frame.maxY - 80 {
            app.swipeUp()
        }
        XCTAssertTrue(field.wait(for: \.isHittable, toEqual: true, timeout: 8))
        field.tap()
        // The first software keyboard can take an extra presentation cycle.
        if !app.keyboards.firstMatch.waitForExistence(timeout: 4) && field.isHittable {
            field.tap()
        }
        field.typeText(text)
    }
    private func shot(_ name: String, _ app: XCUIApplication) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }
}
