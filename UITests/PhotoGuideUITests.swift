import XCTest
import UIKit

/// The fixture is passed through the same import and on-device scan as a picked photo.
@MainActor final class PhotoGuideUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "com.qszjlzz.smartpaw.nest")
    private let options = ["--ui-testing", "--sorting-test", "--organizing-photo-fixtures"]
    private var spots: XCUIElementQuery { app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'guide-spot-'")) }

    private func begin(_ extra: [String] = []) throws {
        continueAfterFailure = false
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "OrganizingDeskFixture", withExtension: "jpg"))
        let fixture = try Data(contentsOf: url).base64EncodedString()
        app.launchEnvironment["ORGANIZING_TEST_INITIAL"] = ProcessInfo.processInfo.environment["GUIDE_SAMPLE"] ?? fixture
        app.launchEnvironment["ORGANIZING_TEST_AFTER"] = ProcessInfo.processInfo.environment["GUIDE_RESULT"] ?? fixture
        app.launchEnvironment["ORGANIZING_TEST_REUSE"] = ProcessInfo.processInfo.environment["GUIDE_RESULT"] ?? fixture
        app.launchArguments = options + ["--reset-ui-testing-store"] + extra
        app.launch()
        tap("organizing-test-photo", timeout: 90)
        XCTAssertTrue(app.buttons["organizing-begin"].waitForExistence(timeout: 120))
        app.launchArguments = options
    }

    private func tap(_ name: String, timeout: TimeInterval = 18, file: StaticString = #filePath, line: UInt = #line) {
        if (name.hasPrefix("guide-edit-") || name.hasPrefix("guide-row-")) && !app.buttons[name].firstMatch.exists {
            tap("guide-step-list", timeout: timeout, file: file, line: line)
        }
        let control = app.buttons[name].firstMatch
        XCTAssertTrue(control.waitForExistence(timeout: timeout), "Missing \(name)", file: file, line: line)
        // XCTest sometimes reports an element underneath safeAreaInset as hittable.
        let scrolling = ["pause-journey", "organizing-edit-stage", "match-rotate", "guide-remove",
                         "organizing-after-photo", "guide-step-list", "completion-add-photo", "guide-tools", "guide-zoom", "organizing-match-furniture"].contains(name)
                         || name.hasPrefix("guide-edit-") || name.hasPrefix("guide-name-") || name.hasPrefix("guide-row-")
        let screen = app.frame
        for _ in 0..<6 {
            let frame = control.frame
            let clear = !scrolling || (frame.midY < screen.maxY - 100 && frame.midY > screen.minY + 136)
            if control.isHittable && clear { break }
            let up = frame.midY > screen.midY
            let a = app.coordinate(withNormalizedOffset: .init(dx: 0.96, dy: up ? 0.70 : 0.36))
            let b = app.coordinate(withNormalizedOffset: .init(dx: 0.96, dy: up ? 0.36 : 0.70))
            a.press(forDuration: 0.06, thenDragTo: b)
        }
        XCTAssertTrue(control.isHittable, "\(name) at \(control.frame)", file: file, line: line)
        control.tap()
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testPhotoAndActualStep() throws {
        try begin()
        let count = spots.count
        let scene = ProcessInfo.processInfo.environment["GUIDE_SAMPLE_ID"] ?? "desk"
        print("Guide sample", scene, "count", count, spots.allElementsBoundByIndex.map(\.label))
        shot("01-all-" + scene)
        XCTAssertGreaterThanOrEqual(count, 2)
        if scene == "w10" || scene == "w10d" {
            XCTAssertEqual(spots.matching(NSPredicate(format: "label CONTAINS '杯子'")).count, 2)
        }
        tap("organizing-preview-switch-second")
        XCTAssertEqual(spots.count, 0)
        shot("02-original-" + scene)
        tap("organizing-preview-switch-first")
        XCTAssertEqual(spots.count, count)
        tap("guide-tools")
        tap("guide-layout")
        shot("03-positions-" + scene)
        tap("organizing-preview-switch-first")
        tap("organizing-begin")
        XCTAssertTrue(app.staticTexts["organizing-progress"].waitForExistence(timeout: 20))
        XCTAssertEqual(spots.count, 1)
        if scene == "p14" {
            XCTAssertTrue(app.staticTexts["把手机往右挪到绿圈处"].exists)
            XCTAssertTrue(app.descendants(matching: .any)["guide-arrow"].firstMatch.label.contains("右前侧"))
        }
        shot("04-current-" + scene)
        tap("organizing-step-compare")
        XCTAssertTrue(app.navigationBars["预览整理效果"].waitForExistence(timeout: 20))
        let picture = app.descendants(matching: .any)["organizing-placement-picture"].firstMatch
        XCTAssertTrue(picture.waitForExistence(timeout: 12))
        if scene == "p14" {
            XCTAssertTrue(picture.label.contains("手机，右前侧"), picture.label)
            XCTAssertTrue(picture.label.contains("笔记本电脑，原位"), picture.label)
            XCTAssertTrue(picture.label.contains("鼠标，原位"), picture.label)
            XCTAssertFalse(picture.label.contains("杯子"), picture.label)
        }
        shot("04-effect-" + scene)
        app.navigationBars["预览整理效果"].buttons["关闭"].tap()
        XCTAssertTrue(app.staticTexts["organizing-progress"].waitForExistence(timeout: 20))
        XCTAssertEqual(spots.count, 1)
        if app.buttons["organizing-confirm-group"].exists {
            tap("organizing-confirm-group")
            XCTAssertTrue(app.textFields["organizing-group-name"].waitForExistence(timeout: 10))
            shot("05-review-" + scene)
            tap("organizing-edit-confirm")
        }
        XCTAssertTrue(app.buttons["organizing-complete-group"].waitForExistence(timeout: 15))
        if scene == "p14" {
            XCTAssertTrue(app.descendants(matching: .any)["guide-arrow"].firstMatch.waitForExistence(timeout: 10))
        }
        shot("06-checked-" + scene)
        tap("guide-toggle")
        XCTAssertEqual(spots.count, 0)
        if scene == "p14" {
            XCTAssertTrue(app.staticTexts["把手机移到右前侧"].exists)
            XCTAssertFalse(app.staticTexts["把手机往右挪到绿圈处"].exists)
            XCTAssertTrue(app.descendants(matching: .any)["guide-arrow"].firstMatch.label.contains("右前侧"))
            shot("06-original-step-" + scene)
        }
        tap("guide-toggle")
        XCTAssertEqual(spots.count, 1)
        tap("guide-show-all")
        XCTAssertTrue(app.buttons["organizing-begin"].waitForExistence(timeout: 15))
        XCTAssertEqual(spots.count, count)
    }

    func testFurnitureAndProgressSurviveRelaunch() throws {
        try begin()
        tap("organizing-match-furniture")
        let save = app.buttons["match-save"]
        XCTAssertTrue(save.waitForExistence(timeout: 40))
        let scene = app.descendants(matching: .any)["match-scene"].firstMatch
        XCTAssertTrue(scene.waitForExistence(timeout: 50))
        tap("match-name-edit")
        let rename = app.alerts["修改家具名称"]
        XCTAssertTrue(rename.waitForExistence(timeout: 18))
        let name = rename.textFields.firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 12))
        name.tap()
        name.typeText(" A")
        XCTAssertTrue((name.value as? String ?? "").contains("A"))
        shot("09-renaming")
        rename.buttons["确定"].tap()
        XCTAssertTrue(rename.waitForNonExistence(timeout: 12))
        XCTAssertTrue((app.buttons["match-name-edit"].value as? String ?? "").contains("A"))
        tap("match-rotate")
        XCTAssertTrue(app.staticTexts["match-position"].label.contains("已调整位置"))
        shot("10-furniture")
        tap("match-save")
        let linked = app.buttons["organizing-match-furniture"]
        XCTAssertTrue(linked.waitForExistence(timeout: 20))
        XCTAssertTrue(linked.label.contains("A"), linked.label)
        shot("11-saved")
        tap("organizing-match-furniture")
        XCTAssertTrue(app.buttons["match-existing"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["match-existing"].label.contains("A"))
        tap("match-save")
        tap("organizing-begin")
        if app.buttons["organizing-confirm-group"].waitForExistence(timeout: 2) {
            tap("organizing-confirm-group")
            tap("organizing-edit-confirm")
        }
        tap("organizing-complete-group")
        let progress = app.staticTexts["organizing-progress"]
        XCTAssertTrue(progress.label.contains("已整理 1 /"), progress.label)
        shot("11-progress")
        tap("pause-journey")
        XCTAssertTrue(app.buttons["resume-journey"].waitForExistence(timeout: 18))
        shot("12-paused")
        app.terminate()
        app.launch()
        tap("sort-photo", timeout: 65)
        tap("resume-journey", timeout: 30)
        XCTAssertTrue(progress.waitForExistence(timeout: 18))
        XCTAssertTrue(progress.label.contains("已整理 1 /"), progress.label)
        shot("13-resumed")
        tap("guide-show-all")
        XCTAssertTrue(linked.waitForExistence(timeout: 20))
        XCTAssertTrue(linked.label.contains("A"))
        tap("organizing-match-furniture")
        XCTAssertTrue(app.buttons["match-existing"].waitForExistence(timeout: 25))
        XCTAssertTrue(app.buttons["match-existing"].label.contains("A"))
        shot("14-associated")
    }

    func testDrawEditDestinationRemoveAndUndo() throws {
        try begin()
        let count = spots.count
        tap("guide-tools")
        tap("guide-add")
        let field = app.textFields["organizing-group-name"]
        XCTAssertTrue(field.waitForExistence(timeout: 16))
        let photo = app.descendants(matching: .any)["guide-editor-photo"].firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 16))
        shot("20-start-adding")
        photo.coordinate(withNormalizedOffset: .init(dx: 0.22, dy: 0.69))
            .press(forDuration: 0.16, thenDragTo: photo.coordinate(withNormalizedOffset: .init(dx: 0.42, dy: 0.92)))
        XCTAssertEqual(photo.value as? String, "已圈选")
        tap("guide-name-线缆")
        XCTAssertEqual(field.value as? String, "线缆")
        let position = app.segmentedControls["guide-editor-tool"].buttons.element(boundBy: 1)
        XCTAssertTrue(position.waitForExistence(timeout: 12))
        position.tap()
        photo.coordinate(withNormalizedOffset: .init(dx: 0.29, dy: 0.52)).tap()
        XCTAssertEqual(photo.value as? String, "已指定去处")
        shot("21-mark-with-target")
        tap("organizing-edit-confirm")
        XCTAssertTrue(app.buttons["guide-tools"].waitForExistence(timeout: 18))
        XCTAssertEqual(spots.count, count + 1)
        let cable = spots.matching(NSPredicate(format: "label CONTAINS '线缆'")).firstMatch
        XCTAssertTrue(cable.waitForExistence(timeout: 15))
        shot("22-mark-saved")
        cable.tap()
        XCTAssertTrue(app.staticTexts["organizing-progress"].waitForExistence(timeout: 18))
        XCTAssertTrue(app.descendants(matching: .any)["guide-arrow"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(spots.count, 1)
        XCTAssertTrue(spots.firstMatch.label.contains("线缆"))
        shot("22-follow-manual")
        tap("guide-show-all")
        XCTAssertTrue(cable.waitForExistence(timeout: 18))
        let number = cable.identifier.replacingOccurrences(of: "guide-spot-", with: "")
        tap("guide-edit-" + number)
        XCTAssertTrue(field.waitForExistence(timeout: 18))
        XCTAssertEqual(field.value as? String, "线缆")
        tap("guide-remove")
        tap("guide-remove-confirm")
        XCTAssertTrue(app.buttons["guide-tools"].waitForExistence(timeout: 18))
        XCTAssertEqual(spots.count, count)
        tap("organizing-options")
        tap("organizing-undo-revision")
        XCTAssertTrue(cable.waitForExistence(timeout: 18))
        XCTAssertEqual(spots.count, count + 1)
        tap("guide-tools")
        tap("guide-clear")
        XCTAssertTrue(photo.waitForExistence(timeout: 15))
        photo.coordinate(withNormalizedOffset: .init(dx: 0.43, dy: 0.71))
            .press(forDuration: 0.18, thenDragTo: photo.coordinate(withNormalizedOffset: .init(dx: 0.68, dy: 0.92)))
        XCTAssertEqual(photo.value as? String, "已圈选")
        tap("organizing-edit-confirm")
        XCTAssertTrue(app.buttons["guide-tools"].waitForExistence(timeout: 18))
        shot("23-leave-empty")
    }

    private func prepareFinishedReview(captureSteps: Bool = false) throws -> Int {
        try begin()
        let count = spots.count
        XCTAssertGreaterThan(count, 1)
        if captureSteps { shot("26-before-organizing") }
        tap("organizing-begin")
        for index in 0..<count {
            let pending = app.buttons["organizing-confirm-group"]
            let done = app.buttons["organizing-complete-group"]
            let either = app.buttons.matching(NSPredicate(format: "identifier IN %@", ["organizing-confirm-group","organizing-complete-group"])).firstMatch
            XCTAssertTrue(either.waitForExistence(timeout: 20))
            if captureSteps && index == 0 { shot("27-check-object") }
            if pending.exists {
                pending.tap()
                tap("organizing-edit-confirm")
            }
            XCTAssertTrue(done.waitForExistence(timeout: 15))
            if captureSteps { shot("28-follow-step-\(index + 1)") }
            done.tap()
        }
        XCTAssertTrue(app.buttons["confirm-completion"].waitForExistence(timeout: 18))
        return count
    }

    func testFinishPhotoIsOnlySavedOnConfirm() throws {
        let count = try prepareFinishedReview()
        tap("completion-add-photo")
        let picker = app.navigationBars["完成照"]
        let reference = app.descendants(matching: .any)["organizing-angle-reference"].firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 18))
        XCTAssertTrue(reference.waitForExistence(timeout: 12))
        shot("35-photo-angle")
        picker.buttons["取消"].tap()
        XCTAssertTrue(app.buttons["confirm-completion"].waitForExistence(timeout: 18))
        XCTAssertFalse(app.buttons["organizing-compare-first"].exists)
        tap("completion-add-photo")
        XCTAssertTrue(picker.waitForExistence(timeout: 18))
        tap("organizing-test-photo")
        let comparison = app.buttons["organizing-compare-first"]
        XCTAssertTrue(comparison.waitForExistence(timeout: 18))
        tap("back-to-steps")
        let progress = app.staticTexts["organizing-progress"]
        XCTAssertTrue(progress.waitForExistence(timeout: 16))
        XCTAssertTrue(progress.label.contains("\(count - 1) / \(count)"), progress.label)
        tap("organizing-complete-group")
        XCTAssertTrue(app.buttons["confirm-completion"].waitForExistence(timeout: 18))
        XCTAssertFalse(comparison.exists)
        tap("completion-add-photo")
        XCTAssertTrue(picker.waitForExistence(timeout: 18))
        tap("organizing-test-photo")
        XCTAssertTrue(comparison.waitForExistence(timeout: 18))
        shot("35-review-with-photo")
        tap("confirm-completion")
        XCTAssertTrue(app.buttons["organizing-save-layout"].waitForExistence(timeout: 18))
        XCTAssertTrue(comparison.waitForExistence(timeout: 18))
        XCTAssertTrue(app.buttons["organizing-after-photo"].label.contains("更换"))
    }

    func testReviewAndRetake() throws {
        let count = try prepareFinishedReview(captureSteps: true)
        shot("30-review")
        tap("confirm-completion")
        XCTAssertTrue(app.buttons["organizing-save-layout"].waitForExistence(timeout: 18))
        let summary = app.descendants(matching: .any)["organizing-result-count"].firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 15))
        XCTAssertTrue(summary.label.contains("已完成 \(count) 步"), summary.label)
        XCTAssertFalse(app.buttons["organizing-compare-first"].exists)
        shot("31-before")
        tap("organizing-after-photo")
        tap("organizing-test-photo")
        XCTAssertTrue(app.buttons["organizing-compare-first"].waitForExistence(timeout: 22))
        shot("32-after")
        let split = app.descendants(matching: .any)["organizing-compare"].firstMatch
        XCTAssertTrue(split.waitForExistence(timeout: 12))
        XCTAssertEqual(split.value as? String, "左图 50%")
        split.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: split.coordinate(withNormalizedOffset: .init(dx: 0.72, dy: 0.5)))
        XCTAssertNotEqual(split.value as? String, "左图 50%")
        shot("32-drag")
        tap("organizing-compare-first")
        XCTAssertEqual(split.value as? String, "左图 100%")
        XCTAssertTrue(app.staticTexts["整理前的照片"].waitForExistence(timeout: 12))
        tap("organizing-compare-second")
        XCTAssertEqual(split.value as? String, "左图 0%")
        XCTAssertTrue(app.staticTexts["你的完成照"].waitForExistence(timeout: 12))
        shot("32-full-after")
        tap("organizing-compare-reset")
        XCTAssertEqual(split.value as? String, "左图 50%")
        XCTAssertFalse(app.staticTexts["你的完成照"].exists)
        tap("organizing-save-layout")
        tap("organizing-save-confirm")
        XCTAssertTrue(app.buttons["organizing-done"].waitForExistence(timeout: 20))
        shot("33-bookmarked")
        tap("organizing-done")
        app.terminate()
        app.launch()
        tap("sort-photo", timeout: 60)
        XCTAssertTrue(app.buttons["organizing-compare-first"].waitForExistence(timeout: 24))
        XCTAssertTrue(app.buttons["organizing-done"].waitForExistence(timeout: 12))
        XCTAssertTrue(summary.label.contains("已完成 \(count) 步"), summary.label)
        shot("34-result-restored")
    }

    func testReferenceAndCorrectionKeepIndependentCircles() throws {
        try begin()
        let count = spots.count
        XCTAssertGreaterThanOrEqual(count, 2)
        let isDarkDesk = ["w10", "w10d"].contains(ProcessInfo.processInfo.environment["GUIDE_SAMPLE_ID"] ?? "")
        let name = isDarkDesk ? "花瓶" : "杯子"
        let original = spots.matching(NSPredicate(format: "label CONTAINS %@", name))
        XCTAssertTrue(original.firstMatch.waitForExistence(timeout: 15))
        let index = original.element(boundBy: original.count - 1).identifier.replacingOccurrences(of: "guide-spot-", with: "")
        shot("50-containers")
        tap("organizing-choose-reference")
        tap("organizing-test-reference")
        tap("organizing-preference-中间留白")
        XCTAssertTrue(app.buttons["organizing-preference-中间留白"].isSelected)
        shot("51-reference")
        tap("organizing-reference-apply")
        XCTAssertTrue(app.buttons["organizing-current-reference"].waitForExistence(timeout: 24))
        XCTAssertEqual(spots.count, count)
        shot("52-applied")
        tap("guide-edit-" + index)
        let field = app.textFields["organizing-group-name"]
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        XCTAssertEqual(field.value as? String, name)
        tap("guide-name-笔筒")
        XCTAssertEqual(field.value as? String, "笔筒")
        shot("53-renamed")
        tap("organizing-edit-confirm")
        let corrected = spots.matching(NSPredicate(format: "label CONTAINS '笔筒'")).firstMatch
        XCTAssertTrue(corrected.waitForExistence(timeout: 20))
        XCTAssertEqual(spots.count, count)
        if isDarkDesk { XCTAssertEqual(spots.matching(NSPredicate(format: "label CONTAINS '杯子'")).count, 2) }
        let step = corrected.identifier.replacingOccurrences(of: "guide-spot-", with: "")
        tap("guide-row-" + step)
        XCTAssertTrue(app.staticTexts["organizing-progress"].waitForExistence(timeout: 20))
        XCTAssertEqual(spots.count, 1)
        XCTAssertTrue(spots.firstMatch.label.contains("笔筒"))
        shot("54-corrected-step")
    }

    func testCorrectingKitchenSceneKeepsOriginalCircles() throws {
        try begin()
        let count = spots.count
        XCTAssertGreaterThanOrEqual(count, 2)
        tap("organizing-kind")
        tap("organizing-scene-厨房台面")
        XCTAssertTrue(app.buttons["organizing-kind"].label.contains("厨房台面"))
        XCTAssertEqual(spots.count, count)
        let message = app.descendants(matching: .any)["guide-summary"].firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 12))
        XCTAssertTrue(message.label.contains("备餐"), message.label)
        shot("60-kitchen")
        tap("organizing-begin")
        XCTAssertTrue(app.staticTexts["organizing-progress"].waitForExistence(timeout: 18))
        XCTAssertEqual(spots.count, 1)
        shot("61-kitchen-step")
    }

    func testSupplementKeepsCompletedStepAndOriginalMarks() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let supplement = environment["GUIDE_SUPPLEMENT"],
              let newItem = environment["GUIDE_SUPPLEMENT_NAME"] else {
            throw XCTSkip("Supply a second local photo and the expected name of a newly visible object.")
        }
        app.launchEnvironment["ORGANIZING_TEST_SUPPLEMENT"] = supplement
        try begin()
        let originalIDs = Set(spots.allElementsBoundByIndex.map(\.identifier))
        XCTAssertGreaterThanOrEqual(originalIDs.count, 2)
        tap("organizing-begin")
        if app.buttons["organizing-confirm-group"].waitForExistence(timeout: 2) {
            tap("organizing-confirm-group")
            tap("organizing-edit-confirm")
        }
        tap("organizing-complete-group")
        let progress = app.staticTexts["organizing-progress"]
        XCTAssertTrue(progress.label.contains("已整理 1 /"), progress.label)

        tap("organizing-options")
        tap("补拍")
        tap("organizing-test-photo")
        let added = app.staticTexts["已加入补拍中看清的物品。"]
        XCTAssertTrue(added.waitForExistence(timeout: 90))
        XCTAssertTrue(progress.label.contains("已整理 1 /"), progress.label)
        tap("guide-show-all")
        let supplementalPhoto = app.segmentedControls.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "补拍")).firstMatch
        XCTAssertTrue(supplementalPhoto.waitForExistence(timeout: 18))
        XCTAssertEqual(Set(spots.allElementsBoundByIndex.map(\.identifier)), originalIDs)
        XCTAssertEqual(spots.matching(NSPredicate(format: "label CONTAINS %@", "已完成")).count, 1)
        shot("70-original-after-supplement")
        supplementalPhoto.tap()
        let addedCircle = spots.matching(NSPredicate(format: "label CONTAINS %@", newItem)).firstMatch
        XCTAssertTrue(addedCircle.waitForExistence(timeout: 18))
        XCTAssertTrue(Set(spots.allElementsBoundByIndex.map(\.identifier)).isDisjoint(with: originalIDs))
        shot("71-supplement-marks")
        addedCircle.tap()
        XCTAssertTrue(progress.waitForExistence(timeout: 18))
        XCTAssertTrue(progress.label.contains("已整理 1 /"), progress.label)
        XCTAssertEqual(spots.count, 1)
        XCTAssertTrue(spots.firstMatch.label.contains(newItem))
        shot("72-supplement-step")
        tap("organizing-step-compare")
        let picker = app.segmentedControls["organizing-effect-angle"]
        XCTAssertTrue(picker.waitForExistence(timeout: 18))
        XCTAssertTrue(picker.buttons["补拍"].isSelected)
        XCTAssertFalse(app.buttons["organizing-render-settings"].exists)
        shot("73-supplement-effect")
        picker.buttons["原照"].tap()
        XCTAssertTrue(picker.buttons["原照"].isSelected)
        XCTAssertTrue(app.buttons["organizing-render-settings"].waitForExistence(timeout: 10))
    }

    func testLargeTypeAndDarkMode() throws {
        try begin(["--ui-testing-large-type", "--ui-testing-dark", "-UIPreferredContentSizeCategoryName",
                   UIContentSizeCategory.accessibilityLarge.rawValue])
        XCTAssertTrue(spots.firstMatch.waitForExistence(timeout: 18))
        shot("40-overview-accessibility")
        tap("organizing-begin")
        XCTAssertTrue(app.staticTexts["organizing-progress"].waitForExistence(timeout: 20))
        shot("41-step-accessibility")
        let action = app.buttons["organizing-defer"]
        XCTAssertGreaterThanOrEqual(action.frame.height, 44)
        XCTAssertLessThanOrEqual(action.frame.maxX, app.frame.maxX)
        XCTAssertTrue(action.isHittable)
        if app.buttons["organizing-confirm-group"].exists { tap("organizing-confirm-group") }
        else { tap("organizing-edit-stage") }
        XCTAssertTrue(app.textFields["organizing-group-name"].waitForExistence(timeout: 12))
        shot("42-editor-accessibility")
        XCTAssertTrue(app.textFields["organizing-group-name"].waitForExistence(timeout: 12))
    }
}
