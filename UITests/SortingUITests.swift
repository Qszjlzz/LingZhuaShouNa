import XCTest
final class SortingUITests:XCTestCase {
    @MainActor func testRealDesk() throws {
        continueAfterFailure=false
        let app=XCUIApplication()
        app.launchArguments=["--ui-testing","--reset-ui-testing-store","--seed-desk-room","--sorting-test","--legacy-sorting"]
        let url=try XCTUnwrap(Bundle(for:SortingUITests.self).url(forResource:"SortingFixture",withExtension:"jpg"))
        app.launchEnvironment["SORT_IMAGE"]=try Data(contentsOf:url).base64EncodedString()
        app.launch()

        let pic=app.buttons["sort-photo"].firstMatch
        XCTAssertTrue(pic.waitForExistence(timeout:55));pic.tap()
        let plan=app.buttons["sort-plan"]
        XCTAssertTrue(plan.waitForExistence(timeout:80))
        func shot(_ title:String) {
            let a=XCTAttachment(screenshot:app.screenshot());a.name=title;a.lifetime = .keepAlways;add(a)
        }
        shot("diagnosis")
        if !plan.isHittable { app.swipeUp() }
        plan.tap()
        let preview=app.buttons["guide-preview"]
        XCTAssertTrue(preview.waitForExistence(timeout:20))
        shot("goal")
        let goal=app.buttons["goal-常用放手边"]
        if !goal.isHittable { app.swipeUp() }
        goal.tap()
        preview.tap()
        let begin=app.buttons["guide-begin"]
        XCTAssertTrue(begin.waitForExistence(timeout:16))
        shot("layout")
        begin.tap()
        let step=app.buttons["sort-step"]
        XCTAssertTrue(step.waitForExistence(timeout:16))
        shot("step")
        step.tap()
        let button=app.buttons["save-placement"]
        XCTAssertTrue(button.waitForExistence(timeout:8))
        button.tap()
        XCTAssertTrue(button.waitForNonExistence(timeout:6))
        app.terminate()
        app.launchArguments=["--ui-testing","--sorting-test","--legacy-sorting"]
        app.launch()

        XCTAssertTrue(pic.waitForExistence(timeout:15));pic.tap()
        XCTAssertTrue(app.staticTexts["已归位"].firstMatch.waitForExistence(timeout:15))
        let saved=app.staticTexts["已归位"].firstMatch
        for _ in 0..<10 where !saved.exists { app.swipeUp() }
        XCTAssertTrue(saved.exists);shot("result")
    }
}

@MainActor final class OrganizingJourneyUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "com.qszjlzz.smartpaw.nest")
    private let base = ["--ui-testing", "--sorting-test", "--organizing-photo-fixtures"]

    func testLiveActivityURLResumesItsOwnRecordFromAnotherTab() throws {
        continueAfterFailure = false
        try loadTestPhotos()
        app.launchArguments = ["--ui-testing", "--reset-ui-testing-store", "--seed-activity-routing"]
        app.launch()
        let items = app.tabBars.buttons["物品"]
        XCTAssertTrue(items.waitForExistence(timeout: 40))
        items.tap()
        let route = try XCTUnwrap(URL(string: "smartpawnest://organizing/41A9311D-229E-4784-B5FC-8EC37A6AEABB"))
        app.open(route)
        let progress = app.staticTexts["organizing-progress"]
        XCTAssertTrue(progress.waitForExistence(timeout: 45))
        XCTAssertTrue(progress.label.contains("已整理 1 / 2"), progress.label)
        let photo = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@", "原照 · 日用小物")
        ).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 12))
        XCTAssertFalse(app.staticTexts["照片暂时无法显示"].exists)
        shot("live-activity-link-resumed-its-record")
    }

    func testLiveActivityCanStartAndStopFromOrganizing() throws {
        continueAfterFailure = false
        app.launchArguments = ["--ui-testing", "--reset-ui-testing-store", "--seed-activity-routing"]
        app.launch()
        let route = try XCTUnwrap(URL(string: "smartpawnest://organizing/41A9311D-229E-4784-B5FC-8EC37A6AEABB"))
        app.open(route)
        let progress = app.staticTexts["organizing-progress"]
        XCTAssertTrue(progress.waitForExistence(timeout: 45))
        let activity = app.buttons["organizing-live-activity"]
        if !activity.exists { app.buttons["organizing-options"].tap() }
        guard activity.waitForExistence(timeout: 6) else { throw XCTSkip("Live Activities are unavailable in system settings.") }
        if activity.label == "关闭实时进度" { activity.tap() }
        if !activity.exists { app.buttons["organizing-options"].tap() }
        activity.tap()
        XCTAssertTrue(activity.waitForExistence(timeout: 10))
        XCTAssertEqual(activity.label, "关闭实时进度")
        XCUIDevice.shared.press(.home)
        let island = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        island.name = "live-activity-on-system-home"
        island.lifetime = .keepAlways
        add(island)
        app.activate()
        XCTAssertTrue(activity.waitForExistence(timeout: 15))
        activity.tap()
        app.buttons["organizing-options"].tap()
        XCTAssertTrue(activity.waitForExistence(timeout: 10))
        XCTAssertEqual(activity.label, "在锁屏和灵动岛显示整理进度")
    }

    func testSystemPickerReopensDraft() throws {
        continueAfterFailure = false
        let arguments = ["--ui-testing", "--sorting-test"]
        app.launchArguments = arguments + ["--reset-ui-testing-store"]
        app.launch()
        pickFromLibrary()
        let begin = app.buttons["organizing-begin"]
        XCTAssertTrue(begin.waitForExistence(timeout: 100))
        let action = begin.label
        shot("picker-import")
        app.buttons["organizing-close"].tap()
        app.terminate()
        app.launchArguments = arguments
        app.launch()
        let draft = app.buttons["sort-photo"].firstMatch
        reveal(draft, timeout: 60)
        draft.tap()
        XCTAssertTrue(begin.waitForExistence(timeout: 30))
        XCTAssertEqual(begin.label, action)
        shot("picker-reopened")
    }

    func testNewUserFromSpaceHomeAndSystemPhotoPicker() throws {
        continueAfterFailure = false
        app.launchArguments = ["--ui-testing", "--reset-ui-testing-store"]
        app.launch()
        let start = app.buttons["home-start-organizing"].firstMatch
        reveal(start, timeout: 70)
        shot("home-before-first-photo")
        start.tap()
        XCTAssertTrue(app.buttons["import-photo"].firstMatch.waitForExistence(timeout: 24))
        shot("photo-entry-from-space")
        pickFromLibrary()
        let begin = app.buttons["organizing-begin"]
        XCTAssertTrue(begin.waitForExistence(timeout: 100))
        shot("plan-from-system-photo-picker")
        app.buttons["organizing-close"].tap()
        app.tabBars.buttons["空间"].firstMatch.tap()
        XCTAssertTrue(app.buttons["home-continue-organizing"].firstMatch.waitForExistence(timeout: 25))
    }

    func testManualFallbackFromLibrarySavesAndReusesAcrossLaunches() throws {
        continueAfterFailure = false
        app.launchArguments = ["--ui-testing", "--reset-ui-testing-store"]
        app.launch()
        let start = app.buttons["home-start-organizing"].firstMatch
        reveal(start, timeout: 90)
        shot("warm-space-home")
        start.tap()
        pickFromLibrary()
        let begin = app.buttons["organizing-begin"]
        reveal(begin, timeout: 95)
        if begin.label != "开始整理" {
            let study = app.buttons["organizing-manual-学习资料"]
            reveal(study)
            study.tap()
        }
        reveal(begin)
        XCTAssertEqual(begin.label, "开始整理")
        app.buttons["organizing-options"].tap()
        let scan = app.buttons["organizing-scan-room"]
        reveal(scan)
        scan.tap()
        #if targetEnvironment(simulator)
        XCTAssertTrue(app.staticTexts["这台设备无法扫描房间"].waitForExistence(timeout: 20))
        shot("roomplan-device-fallback")
        app.buttons["room-scan-return-to-photo"].tap()
        #else
        app.navigationBars["实景测量"].buttons["关闭"].tap()
        #endif
        reveal(begin)
        let originalPhoto = app.buttons["organizing-preview-switch-second"]
        reveal(originalPhoto)
        originalPhoto.tap()
        let markedPhoto = app.descendants(matching: .any).matching(identifier: "organizing-original-photo").firstMatch
        XCTAssertTrue(markedPhoto.waitForExistence(timeout: 10))
        let proposedPlacement = app.buttons["organizing-preview-switch-first"]
        reveal(proposedPlacement)
        proposedPlacement.tap()
        reveal(begin)
        shot("warm-native-preview")
        begin.tap()
        app.buttons["organizing-options"].tap()
        let add = app.buttons["添加一组"].firstMatch
        reveal(add)
        add.tap()
        let name = app.textFields["organizing-group-name"]
        reveal(name)
        name.tap()
        name.typeText("Cable clips")
        app.buttons["organizing-edit-confirm"].tap()
        complete()
        let progress = app.staticTexts["organizing-progress"]
        XCTAssertTrue(progress.waitForExistence(timeout: 15))
        XCTAssertTrue(progress.label.contains("已整理 1"))
        app.buttons["organizing-close"].tap()
        app.terminate()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        let resume = app.buttons["home-continue-organizing"]
        reveal(resume, timeout: 85)
        resume.tap()
        XCTAssertTrue(progress.waitForExistence(timeout: 25))
        XCTAssertTrue(progress.label.contains("已整理 1"))
        shot("offline-restored")
        let save = app.buttons["organizing-save-layout"]
        for _ in 0..<10 where !save.exists { complete() }
        reveal(save)
        save.tap()
        app.buttons["organizing-save-confirm"].tap()
        reveal(app.buttons["organizing-done"])
        app.buttons["organizing-done"].tap()
        app.tabBars.buttons["收藏"].firstMatch.tap()
        let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'inspiration-'")).firstMatch
        let inspirations = app.buttons["collection-filter-inspiration"]
        reveal(inspirations)
        inspirations.tap()
        XCTAssertTrue(card.waitForNonExistence(timeout: 8))
        let savedLayouts = app.buttons["collection-filter-arrangements"]
        reveal(savedLayouts)
        savedLayouts.tap()
        reveal(card)
        shot("warm-collection")
        card.tap()
        let reuse = app.buttons["apply-inspiration"]
        reveal(reuse)
        reuse.tap()
        pickFromLibrary(at: 1)
        reveal(begin, timeout: 95)
        if begin.label != "开始整理" {
            let study = app.buttons["organizing-manual-学习资料"]
            reveal(study)
            study.tap()
        }
        XCTAssertEqual(begin.label, "开始整理")
        let reference = app.buttons["organizing-current-reference"]
        XCTAssertTrue(reference.waitForExistence(timeout: 18))
        XCTAssertTrue(reference.isHittable, "The applied arrangement should be visible when the first manual group reveals the plan.")
        shot("reuse-from-saved-arrangement")
        reference.tap()
        XCTAssertTrue(app.navigationBars["参考摆法"].waitForExistence(timeout: 18))
        app.navigationBars["参考摆法"].buttons["取消"].tap()
        reveal(begin)
        begin.tap()
        for _ in 0..<10 where !save.exists { complete() }
        reveal(save)
        save.tap()
        app.buttons["organizing-save-confirm"].tap()
        reveal(app.buttons["organizing-done"])
        shot("second-arrangement-saved")
    }

    private func pickFromLibrary(at index: Int = 0) {
        let album = app.buttons["import-photo"].firstMatch
        reveal(album)
        album.tap()
        pickSystemImage(at: index)
    }

    private func pickSystemImage(at index: Int) {
        let image = app.images.matching(identifier: "PXGGridLayout-Info").element(boundBy: index)
        let grid = app.scrollViews.otherElements.images.element(boundBy: index)
        let picker = app.navigationBars["PUPickerUnavailableView"]
        if !image.waitForExistence(timeout: 90) {
            shot("system-picker-wait")
            if picker.exists {
                XCTFail("Photos UI is still unavailable. The application has not received a photo.")
                return
            }
            guard grid.waitForExistence(timeout: 10) else { XCTFail("Photo library needs at least \(index + 1) selectable image(s)"); return }
            grid.tap()
        } else { image.tap() }
    }

    // The simulator uses replay_fixture.py to re-run planning on a recorded pair.
    func testFurniturePhotoJourney() async throws {
        #if targetEnvironment(simulator)
        continueAfterFailure = false
        let host = "http://127.0.0.1:18928/v1/"
        let status = URLRequest(url: try XCTUnwrap(URL(string: host + "status")), timeoutInterval: 5)
        guard let (data, _) = try? await URLSession.shared.data(for: status),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              json["replay"] as? Bool == true else { throw XCTSkip("Requires local two-photo replay service") }
        try loadTestPhotos()
        app.launchEnvironment["PAW_PLAN_DEBUG_URL"] = host + "plan"
        app.launchArguments = ["--ui-testing", "--reset-ui-testing-store", "--organizing-photo-fixtures"]
        app.launch()
        let home = app.buttons["home-start-organizing"].firstMatch
        reveal(home, timeout: 90)
        shot("flow-01-home")
        home.tap()
        useTestPhoto()
        let match = app.buttons["organizing-match-furniture"].firstMatch
        revealPlanControl(match, above: app.buttons["organizing-begin"], timeout: 120)
        shot("flow-02-photo")
        match.tap()
        let scene = app.descendants(matching: .any).matching(identifier: "match-scene").firstMatch
        reveal(scene, timeout: 60)
        try await Task.sleep(for: .seconds(3))
        shot("flow-03-match")
        let startingPosition = try XCTUnwrap(scene.value as? String)
        XCTAssertFalse(startingPosition.isEmpty)
        let origin = scene.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = scene.coordinate(withNormalizedOffset: CGVector(dx: 0.66, dy: 0.5))
        origin.press(forDuration: 0.35, thenDragTo: end)
        let moved = app.staticTexts["match-position"].firstMatch
        XCTAssertTrue(moved.waitForExistence(timeout: 12))
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "已调整"), object: moved)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 8), .completed, moved.label)
        let adjustedPosition = try XCTUnwrap(scene.value as? String)
        XCTAssertNotEqual(adjustedPosition, startingPosition)
        try await Task.sleep(for: .seconds(1))
        shot("flow-04-moved")
        app.buttons["match-save"].tap()
        XCTAssertTrue(match.waitForExistence(timeout: 30))
        XCTAssertTrue(match.label.contains("桌"), match.label)
        shot("flow-05-linked")
        let reference = app.buttons["organizing-choose-reference"]
        XCTAssertTrue(reference.waitForExistence(timeout: 40))
        scrollToPlanHeader(reference)
        reference.tap()
        let fixture = app.buttons["organizing-test-reference"]
        reveal(fixture)
        fixture.tap()
        let apply = app.buttons["organizing-reference-apply"]
        reveal(apply)
        shot("flow-06-reference")
        apply.tap()
        let compare = app.buttons["organizing-plan-with-reference"]
        reveal(compare, timeout: 60)
        compare.tap()
        let consent = app.buttons["发送两张图并生成方案"].firstMatch
        reveal(consent)
        consent.tap()
        let source = app.descendants(matching: .any).matching(identifier: "organizing-source").firstMatch
        let replay = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "在线服务已对照两张图"), object: source)
        XCTAssertEqual(XCTWaiter.wait(for: [replay], timeout: 60), .completed)
        let start = app.buttons["organizing-begin"]
        reveal(start)
        let firstAction = app.descendants(matching: .any)["organizing-first-action"].firstMatch
        XCTAssertTrue(firstAction.waitForExistence(timeout: 14))
        XCTAssertLessThan(firstAction.frame.minY + 75, start.frame.minY)
        let additional = app.descendants(matching: .any)["organizing-additional-placements"].firstMatch
        XCTAssertTrue(additional.waitForExistence(timeout: 12))
        XCTAssertTrue(additional.isHittable)
        shot("flow-07-plan")
        additional.tap()
        let extraGroup = app.staticTexts["数码设备 · 保留原位"].firstMatch
        XCTAssertTrue(extraGroup.waitForExistence(timeout: 10))
        shot("flow-07-other-groups")
        additional.tap()
        XCTAssertTrue(extraGroup.waitForNonExistence(timeout: 10))
        XCTAssertEqual(start.label, "开始整理")
        start.tap()
        let progress = app.staticTexts["organizing-progress"]
        let save = app.buttons["organizing-save-layout"]
        // The recorded pair has nine groups. Verify every transition so a skipped
        // or duplicated group cannot be hidden by eventually reaching the result.
        for index in 1...9 {
            XCTAssertTrue(progress.waitForExistence(timeout: 25))
            let expected = "已整理 \(index - 1) / 9 组"
            XCTAssertTrue(progress.wait(for: \.label, toEqual: expected, timeout: 10), progress.label)
            try await Task.sleep(for: .milliseconds(650))
            shot(String(format: "flow-%02d-step", index + 7))
            complete()
        }
        reveal(save)
        shot("flow-24-finished")
        save.tap()
        let confirm = app.buttons["organizing-save-confirm"]
        reveal(confirm)
        shot("flow-25-title")
        confirm.tap()
        reveal(app.buttons["organizing-done"])
        shot("flow-26-saved")
        #else
        throw XCTSkip("Simulator replay only")
        #endif
    }

    // Run only against an explicitly started, cloud-configured integration server.
    // Send the two known fixtures only, never arbitrary images from the user's library.
    func testCloudFixturePairResumesAndSaves() async throws {
        #if targetEnvironment(simulator)
        continueAfterFailure = false
        let host = "http://127.0.0.1:8841/v1/"
        let status = URLRequest(url: try XCTUnwrap(URL(string: host + "status")), timeoutInterval: 5)
        guard let (data, _) = try? await URLSession.shared.data(for: status),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              json["cloudConfigured"] as? Bool == true else {
            throw XCTSkip("Start the cloud integration server to run this check")
        }
        try loadTestPhotos()
        app.launchEnvironment["PAW_PLAN_DEBUG_URL"] = host + "plan"
        app.launchArguments = ["--ui-testing", "--reset-ui-testing-store", "--organizing-photo-fixtures"]
        app.launch()
        let home = app.buttons["home-start-organizing"].firstMatch
        reveal(home, timeout: 90)
        home.tap()
        useTestPhoto()
        let reference = app.buttons["organizing-choose-reference"]
        reveal(reference, timeout: 95)
        reference.tap()
        let fixture = app.buttons["organizing-test-reference"]
        reveal(fixture)
        fixture.tap()
        let apply = app.buttons["organizing-reference-apply"]
        reveal(apply)
        apply.tap()
        let compare = app.buttons["organizing-plan-with-reference"]
        reveal(compare, timeout: 60)
        compare.tap()
        let consent = app.buttons["发送两张图并生成方案"].firstMatch
        reveal(consent)
        consent.tap()
        let source = app.descendants(matching: .any).matching(identifier: "organizing-source").firstMatch
        let cloud = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "在线服务已对照两张图"), object: source)
        XCTAssertEqual(XCTWaiter.wait(for: [cloud], timeout: 115), .completed)
        shot("cloud-pair")
        let start = app.buttons["organizing-begin"]
        reveal(start)
        XCTAssertEqual(start.label, "开始整理")
        start.tap()
        let progress = app.staticTexts["organizing-progress"]
        XCTAssertTrue(progress.waitForExistence(timeout: 20))
        shot("cloud-step")
        complete()
        XCTAssertTrue(progress.label.contains("已整理 1"))
        app.buttons["organizing-close"].tap()
        app.terminate()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        let resume = app.buttons["home-continue-organizing"].firstMatch
        reveal(resume, timeout: 90)
        resume.tap()
        XCTAssertTrue(progress.waitForExistence(timeout: 25))
        XCTAssertTrue(progress.label.contains("已整理 1"))
        shot("cloud-resumed")
        let save = app.buttons["organizing-save-layout"]
        for _ in 0..<16 where !save.exists { complete() }
        reveal(save)
        save.tap()
        app.buttons["organizing-save-confirm"].tap()
        reveal(app.buttons["organizing-done"])
        shot("cloud-saved")
        #else
        throw XCTSkip("Integration host requires the simulator")
        #endif
    }

    func testPlanServiceAcceptsAnActualPhotoAndReferenceFromAlbums() async throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("The shared plan service is running on the simulator host.")
        #else
        let endpoint = try XCTUnwrap(URL(string: "http://127.0.0.1:8841/v1/status"))
        let status = URLRequest(url: endpoint, timeoutInterval: 4)
        guard let (_, response) = try? await URLSession.shared.data(for: status),
              (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw XCTSkip("Run the shared plan service on the simulator host.")
        }
        continueAfterFailure = false
        app.launchArguments = ["--ui-testing", "--reset-ui-testing-store"]
        app.launchEnvironment["PAW_PLAN_DEBUG_URL"] = "http://127.0.0.1:8841/v1/plan"
        app.launch()
        let start = app.buttons["home-start-organizing"].firstMatch
        reveal(start, timeout: 80)
        start.tap()
        pickFromLibrary(at: 0)
        reveal(app.buttons["organizing-begin"], timeout: 90)
        app.buttons["organizing-options"].tap()
        let reference = app.buttons["参考摆法"].firstMatch
        XCTAssertTrue(reference.waitForExistence(timeout: 12))
        reference.tap()
        let album = app.buttons["organizing-reference-album"]
        reveal(album)
        album.tap()
        pickSystemImage(at: 1)
        let apply = app.buttons["organizing-reference-apply"]
        reveal(apply, timeout: 35)
        apply.tap()
        let twoImages = app.buttons["organizing-plan-with-reference"]
        if !twoImages.isHittable { app.swipeDown(velocity: .slow) }
        reveal(twoImages, timeout: 25)
        twoImages.tap()
        app.buttons["发送两张图并生成方案"].firstMatch.tap()
        let result = app.descendants(matching: .any).matching(identifier: "organizing-first-action").firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 85), app.debugDescription)
        let source = app.descendants(matching: .any).matching(identifier: "organizing-source").firstMatch
        XCTAssertTrue(source.waitForExistence(timeout: 20))
        XCTAssertTrue(source.label.contains("在线服务") || source.label.contains("本地识别服务"), source.label)
        shot("reference-plan-on-actual-photos")
        let begin = app.buttons["organizing-begin"]
        reveal(begin)
        begin.tap()
        let progress = app.staticTexts["organizing-progress"]
        XCTAssertTrue(progress.waitForExistence(timeout: 20))
        complete()
        shot("reference-first-step-completed")
        #endif
    }

    func testLibrarySupplementAfterPhotoAndReuseWithoutFixtureButtons() throws {
        continueAfterFailure = false
        app.launchArguments = ["--ui-testing", "--reset-ui-testing-store"]
        app.launch()
        let start = app.buttons["home-start-organizing"].firstMatch
        reveal(start, timeout: 80)
        start.tap()
        pickFromLibrary()
        let begin = app.buttons["organizing-begin"]
        reveal(begin, timeout: 95)
        if begin.label != "开始整理" {
            let study = app.buttons["organizing-manual-学习资料"]
            reveal(study)
            study.tap()
        }
        let groupRows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'organizing-stage-'"))
        if groupRows.count < 2 {
            app.buttons["organizing-options"].tap()
            app.buttons["添加一组"].firstMatch.tap()
            let name = app.textFields["organizing-group-name"]
            reveal(name)
            name.tap()
            name.typeText("Cable clips")
            app.buttons["organizing-edit-confirm"].tap()
        }
        reveal(begin)
        begin.tap()
        complete()
        let progress = app.staticTexts["organizing-progress"]
        XCTAssertTrue(progress.waitForExistence(timeout: 15))
        XCTAssertTrue(progress.label.contains("已整理 1"))
        app.buttons["organizing-options"].tap()
        app.buttons["补拍"].firstMatch.tap()
        pickFromLibrary(at: 1)
        let supplementWarning = app.alerts["整理提示"]
        let supplementNotice = app.descendants(matching: .any).matching(NSPredicate(format: "label IN %@", [
            "已补看这一处，摆好的位置保留。", "整理提示"
        ])).firstMatch
        XCTAssertTrue(supplementNotice.waitForExistence(timeout: 70))
        if supplementWarning.exists { supplementWarning.buttons["知道了"].tap() }
        XCTAssertTrue(progress.label.contains("已整理 1"))
        shot("supplement-keeps-first-group")
        let save = app.buttons["organizing-save-layout"]
        for _ in 0..<10 where !save.exists { complete() }
        let after = app.buttons["organizing-after-photo"]
        reveal(after)
        shot("before-after-photo")
        after.tap()
        shot("after-photo-panel")
        XCTAssertTrue(app.navigationBars["完成照"].waitForExistence(timeout: 15))
        pickFromLibrary(at: 1)
        let before = app.buttons["organizing-compare-first"]
        let afterPhoto = app.buttons["organizing-compare-second"]
        reveal(before, timeout: 45)
        before.tap()
        XCTAssertTrue(app.staticTexts["整理前的照片"].firstMatch.waitForExistence(timeout: 10))
        reveal(afterPhoto)
        afterPhoto.tap()
        XCTAssertTrue(app.staticTexts["你的完成照"].firstMatch.waitForExistence(timeout: 10))
        shot("compare-photo-after")
        save.tap()
        app.buttons["organizing-save-confirm"].tap()
        let done = app.buttons["organizing-done"]
        reveal(done)
        done.tap()
        app.tabBars.buttons["空间"].firstMatch.tap()
        reveal(app.buttons["home-recent-organizing"])
        reveal(app.buttons["home-reuse-organizing"])
        shot("home-remembers-first-place")
        app.tabBars.buttons["收藏"].firstMatch.tap()
        let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'inspiration-'")).firstMatch
        reveal(card)
        card.tap()
        let reuse = app.buttons["apply-inspiration"]
        reveal(reuse)
        reuse.tap()
        pickFromLibrary(at: 1)
        reveal(begin, timeout: 95)
        if begin.label != "开始整理" {
            let study = app.buttons["organizing-manual-学习资料"]
            reveal(study)
            study.tap()
        }
        let ref = app.buttons["organizing-current-reference"]
        reveal(ref)
        shot("verified-layout-transfer")
        reveal(begin)
        begin.tap()
        for _ in 0..<10 where !save.exists { complete() }
        reveal(save)
        save.tap()
        app.buttons["organizing-save-confirm"].tap()
        reveal(done)
        shot("second-saved")
    }

    func testLocalPlanServerAndOfflineRecovery() async throws {
        continueAfterFailure = false
        #if !targetEnvironment(simulator)
        throw XCTSkip("The local service runs on the simulator host.")
        #else
        let status = URLRequest(url: URL(string: "http://127.0.0.1:8841/v1/status")!, timeoutInterval: 3)
        guard let (data, _) = try? await URLSession.shared.data(for: status),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              json["cloudConfigured"] as? Bool == false else {
            throw XCTSkip("This integration check requires a local-only test server on 8841.")
        }
        try loadTestPhotos()
        app.launchEnvironment["PAW_PLAN_DEBUG_URL"] = "http://127.0.0.1:8841/v1/plan"
        app.launchArguments = ["--ui-testing", "--reset-ui-testing-store", "--organizing-photo-fixtures"]
        app.launch()
        let start = app.buttons["home-start-organizing"].firstMatch
        reveal(start, timeout: 80)
        start.tap()
        useTestPhoto()
        let begin = app.buttons["organizing-begin"]
        XCTAssertTrue(begin.waitForExistence(timeout: 90))
        XCTAssertEqual(begin.label, "开始整理")
        let source = app.descendants(matching: .any).matching(identifier: "organizing-source").firstMatch
        XCTAssertTrue(source.label.contains("设备"))
        func inspect() {
            app.buttons["organizing-options"].tap()
            let request = app.buttons["用在线识别再看一次"].firstMatch
            XCTAssertTrue(request.waitForExistence(timeout: 16))
            request.tap()
            let send = app.buttons["仅发送这张照片"].firstMatch
            XCTAssertTrue(send.waitForExistence(timeout: 16))
            send.tap()
        }
        inspect()
        let local = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "本地识别服务"), object: source)
        XCTAssertEqual(XCTWaiter.wait(for: [local], timeout: 36), .completed)
        shot("local-service-native-plan")
        begin.tap()
        complete()
        app.buttons["organizing-close"].tap()
        app.terminate()
        app.launchEnvironment["PAW_PLAN_DEBUG_URL"] = "http://127.0.0.1:1/v1/plan"
        app.launchArguments = ["--ui-testing"]
        app.launch()
        let resume = app.buttons["home-continue-organizing"].firstMatch
        reveal(resume, timeout: 80)
        resume.tap()
        let progress = app.staticTexts["organizing-progress"]
        XCTAssertTrue(progress.waitForExistence(timeout: 25))
        XCTAssertTrue(progress.label.contains("已整理 1"))
        let before = progress.label
        inspect()
        let keep = app.alerts["整理提示"].firstMatch
        XCTAssertTrue(keep.waitForExistence(timeout: 34))
        shot("offline-keeps-progress")
        keep.buttons["知道了"].tap()
        XCTAssertTrue(progress.waitForExistence(timeout: 16))
        XCTAssertEqual(progress.label, before)
        #endif
    }

    func testUndoOnResumedPlanPreservesProgress() throws {
        continueAfterFailure = false
        app.launchArguments = ["--ui-testing", "--reset-ui-testing-store", "--seed-activity-routing"]
        app.launch()
        let route = try XCTUnwrap(URL(string: "smartpawnest://organizing/41A9311D-229E-4784-B5FC-8EC37A6AEABB"))
        app.open(route)
        let progress = app.staticTexts["organizing-progress"]
        XCTAssertTrue(progress.waitForExistence(timeout: 60))
        XCTAssertTrue(progress.label.contains("已整理 1 / 2"))
        reviseAndUndo()
        XCTAssertTrue(progress.label.contains("已整理 1 / 2"))
        app.terminate()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        app.open(route)
        XCTAssertTrue(progress.waitForExistence(timeout: 60))
        XCTAssertTrue(progress.label.contains("已整理 1 / 2"))
    }

    private func revisePlacement() {
        let menu = app.buttons["organizing-options"]
        let edit = app.buttons["organizing-revise"]
        if !edit.exists {
            XCTAssertTrue(menu.waitForExistence(timeout: 15))
            menu.tap()
        }
        XCTAssertTrue(edit.waitForExistence(timeout: 15))
        edit.tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 15))
        field.tap()
        field.typeText("左边留空")
        app.alerts.buttons["调整"].tap()
        let ok = app.alerts.buttons["知道了"]
        XCTAssertTrue(ok.waitForExistence(timeout: 15))
        ok.tap()
    }

    private func reviseAndUndo() {
        revisePlacement()
        let menu = app.buttons["organizing-options"]
        menu.tap()
        let undo = app.buttons["organizing-undo-revision"]
        XCTAssertTrue(undo.waitForExistence(timeout: 15))
        undo.tap()
        XCTAssertTrue(undo.waitForNonExistence(timeout: 15))
        menu.tap()
        XCTAssertTrue(app.buttons["organizing-revise"].waitForExistence(timeout: 15))
        XCTAssertFalse(undo.exists)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.035, dy: 0.32)).tap()
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
    }

    func testStopWaitingKeepsManualChanges() async throws {
        #if targetEnvironment(simulator)
        continueAfterFailure = false
        let host = "http://127.0.0.1:18849/"
        func signal(_ path: String) async throws -> [String: Any] {
            let url = try XCTUnwrap(URL(string: host + path))
            let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
            let (data, _) = try await URLSession.shared.data(for: request)
            return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        }
        guard let status = try? await signal("status"),
              status["fixture"] as? String == "manual-cancellation-v1" else {
            throw XCTSkip("Start delayed_fixture.py on the simulator host.")
        }
        try loadTestPhotos()
        app.launchEnvironment["PAW_PLAN_DEBUG_URL"] = host + "v1/plan"
        app.launchArguments = base + ["--reset-ui-testing-store", "--seed-desk-room"]
        app.launch()
        useTestPhoto()
        let start = app.buttons["organizing-begin"]
        XCTAssertTrue(start.waitForExistence(timeout: 90))
        let retry = app.buttons["organizing-retry-online"].firstMatch
        reveal(retry)
        retry.tap()
        let send = app.buttons["仅发送这张照片"].firstMatch
        reveal(send)
        send.tap()
        let received = try await signal("received")
        XCTAssertEqual(received["received"] as? Bool, true)
        let stop = app.buttons["organizing-stop-waiting"].firstMatch
        reveal(stop)
        shot("waiting-before-cancel")
        stop.tap()
        XCTAssertTrue(stop.waitForNonExistence(timeout: 15))
        for group in ["学习资料", "日用小物"] {
            selectManualGroup(group, above: start)
        }
        start.tap()
        let progress = app.staticTexts["organizing-progress"]
        XCTAssertTrue(progress.waitForExistence(timeout: 30))
        XCTAssertTrue(progress.label.contains("0 / 2"))
        complete()
        let finished = try await signal("release")
        XCTAssertEqual(finished["finished"] as? Bool, true)
        XCTAssertTrue(progress.label.contains("1 / 2"), progress.label)
        shot("cancel-after-late-response")
        app.buttons["organizing-close"].tap()
        app.terminate()
        app.launchArguments = base
        app.launch()
        let draft = app.buttons["sort-photo"].firstMatch
        reveal(draft, timeout: 60)
        draft.tap()
        XCTAssertTrue(progress.waitForExistence(timeout: 30))
        XCTAssertTrue(progress.label.contains("1 / 2"), progress.label)
        shot("cancel-reopened")
        #else
        throw XCTSkip("The delay fixture is local to the simulator.")
        #endif
    }

    func testAddSeveralGroupsAndResume() throws {
        continueAfterFailure = false
        try loadTestPhotos()
        app.launchArguments = base + ["--reset-ui-testing-store", "--seed-desk-room"]
        app.launch()
        useTestPhoto()
        let start = app.buttons["organizing-begin"]
        XCTAssertTrue(start.waitForExistence(timeout: 90))
        guard start.label == "自己添加一组" else {
            throw XCTSkip("Device recognition succeeded. This test requires a photo with no local matches.")
        }
        let kind = app.buttons["organizing-kind"].firstMatch
        reveal(kind)
        kind.tap()
        let desk = app.buttons["organizing-kind-桌面"].firstMatch
        XCTAssertTrue(desk.waitForExistence(timeout: 10))
        desk.tap()
        XCTAssertTrue(kind.label.contains("桌面"))
        XCTAssertTrue(app.buttons["organizing-manual-杯壶餐具"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["organizing-manual-衣物"].exists)
        selectManualGroup("学习资料", above: start)
        let second = app.buttons["organizing-manual-日用小物"]
        XCTAssertTrue(second.wait(for: \.isHittable, toEqual: true, timeout: 10))
        XCTAssertLessThanOrEqual(second.frame.maxY, start.frame.minY)
        selectManualGroup("日用小物", above: start)
        shot("manual-two-groups")
        start.tap()
        let progress = app.staticTexts["organizing-progress"]
        XCTAssertTrue(progress.waitForExistence(timeout: 30))
        XCTAssertTrue(progress.label.contains("0 / 2"))
        complete()
        app.buttons["organizing-close"].tap()
        app.terminate()
        app.launchArguments = base
        app.launch()
        let draft = app.buttons["sort-photo"].firstMatch
        reveal(draft, timeout: 60)
        draft.tap()
        XCTAssertTrue(progress.waitForExistence(timeout: 30))
        XCTAssertTrue(progress.label.contains("1 / 2"))
        shot("manual-resumed")
    }

    func testConfirmSlotAndPreviewConsent() throws {
        continueAfterFailure = false
        try loadTestPhotos()
        app.launchArguments = base + ["--reset-ui-testing-store", "--seed-desk-room"]
        app.launch()
        useTestPhoto()
        let structure = app.buttons["organizing-structure"]
        let start = app.buttons["organizing-begin"]
        XCTAssertTrue(start.waitForExistence(timeout: 110))
        if structure.exists {
            revealPlanControl(structure, above: start)
            structure.tap()
        } else {
            app.buttons["organizing-options"].tap()
            let storage = app.buttons["organizing-menu-storage"]
            XCTAssertTrue(storage.waitForExistence(timeout: 15))
            storage.tap()
        }
        XCTAssertTrue(app.navigationBars["检查摆放位置"].waitForExistence(timeout: 15))
        let slot = app.buttons["organizing-confirm-slot"]
        reveal(slot)
        slot.tap()
        XCTAssertFalse(slot.isEnabled)
        shot("verified-slot")
        app.navigationBars["检查摆放位置"].buttons["完成"].tap()
        let render = app.buttons["organizing-render"]
        if !render.exists {
            returnToPlanHeader()
            selectManualGroup("学习资料", above: start)
        }
        revealPlanControl(render, above: start)
        render.tap()
        let settings = app.buttons["organizing-render-settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        let send = app.buttons["organizing-render-send"]
        XCTAssertFalse(send.exists)
        for _ in 0..<4 where !settings.isHittable { app.swipeUp(velocity: .slow) }
        settings.tap()
        app.swipeUp(velocity: .slow)
        XCTAssertTrue(send.waitForExistence(timeout: 20))
        XCTAssertFalse(send.isEnabled)
        shot("render-consent")
        app.navigationBars["预览整理效果"].buttons["关闭"].tap()
        XCTAssertTrue(render.waitForExistence(timeout: 20))
    }

    func testChangeAndUndoPlacement() throws {
        continueAfterFailure = false
        try loadTestPhotos()
        app.launchArguments = base + ["--reset-ui-testing-store", "--seed-desk-room"]
        app.launch()
        useTestPhoto()
        let start = app.buttons["organizing-begin"]
        XCTAssertTrue(start.waitForExistence(timeout: 90))
        if start.label == "自己添加一组" {
            shot("desk-manual-fallback")
            start.tap()
            let confirm = app.buttons["organizing-edit-confirm"]
            XCTAssertTrue(confirm.waitForExistence(timeout: 30))
            confirm.tap()
            XCTAssertTrue(confirm.waitForNonExistence(timeout: 30))
        }
        XCTAssertEqual(start.label, "开始整理")
        start.tap()
        let progress = app.staticTexts["organizing-progress"]
        XCTAssertTrue(progress.waitForExistence(timeout: 60))
        shot("desk-before-revision")
        let menu = app.buttons["organizing-options"].firstMatch
        let undo = app.buttons["organizing-undo-revision"]
        reviseAndUndo()
        revisePlacement()
        complete()
        let finished = app.buttons["organizing-save-layout"].waitForExistence(timeout: 5)
        if !finished {
            XCTAssertTrue(progress.waitForExistence(timeout: 30))
            XCTAssertTrue(progress.label.contains("已整理 1 /"), progress.label)
        }
        menu.tap()
        XCTAssertTrue(app.buttons["关联到我的空间"].waitForExistence(timeout: 20))
        XCTAssertEqual(app.buttons["organizing-revise"].exists, !finished)
        XCTAssertFalse(undo.exists)
    }

    func testRealPhotosPlanPauseCompleteSaveAndReuse() throws {
        continueAfterFailure = false
        try loadTestPhotos()
        app.launchArguments = base + ["--reset-ui-testing-store", "--seed-desk-room"]
        app.launch()
        useTestPhoto()
        let start = app.buttons["organizing-begin"]
        XCTAssertTrue(start.waitForExistence(timeout: 90))
        if start.label == "自己添加一组" {
            XCTAssertTrue(app.buttons["organizing-manual-学习资料"].waitForExistence(timeout: 12))
            shot("P36-empty")
        }
        prepareTwoGroupsIfNeeded(start)
        XCTAssertEqual(start.label, "开始整理")
        shot("01-native-photo-plan")
        returnToPlanHeader()
        let original = app.buttons["organizing-preview-switch-second"]
        reveal(original, timeout: 16)
        let unmarked = original.label == "整理前照片"
        let captions = app.staticTexts.matching(NSPredicate(format: "label == %@", "整理前的照片"))
        XCTAssertEqual(captions.count, 0)
        original.tap()
        if unmarked {
            XCTAssertTrue(captions.firstMatch.waitForExistence(timeout: 8))
            XCTAssertEqual(captions.count, 1, "整理前照片只应出现一次")
        }
        shot("02-original-photo")
        let diagram = app.buttons["organizing-preview-switch-first"]
        reveal(diagram)
        diagram.tap()
        XCTAssertTrue(captions.firstMatch.waitForNonExistence(timeout: 8))
        start.tap()
        let progress = app.staticTexts["organizing-progress"]
        XCTAssertTrue(progress.waitForExistence(timeout: 12))
        let review = app.buttons["organizing-confirm-group"]
        let edit = review.exists ? review : app.buttons["organizing-edit-stage"]
        reveal(edit)
        shot("work-before-edit")
        edit.tap()
        shot("work-after-edit")
        let editor = app.textFields["organizing-group-name"]
        XCTAssertTrue(editor.waitForExistence(timeout: 12))
        editor.tap()
        if let old = editor.value as? String, old != editor.placeholderValue, !old.isEmpty {
            editor.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count))
        }
        editor.typeText("Daily")
        let confirmEdit = app.buttons["organizing-edit-confirm"]
        if !confirmEdit.isEnabled && app.segmentedControls["guide-editor-tool"].exists {
            app.segmentedControls["guide-editor-tool"].buttons.element(boundBy: 0).tap()
        }
        XCTAssertTrue(confirmEdit.isEnabled)
        confirmEdit.tap()
        let changed = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Daily")).firstMatch
        XCTAssertTrue(changed.waitForExistence(timeout: 12))
        complete()
        XCTAssertTrue(progress.waitForExistence(timeout: 12))
        XCTAssertTrue(progress.label.contains("已整理 1 /"), progress.label)
        app.buttons["organizing-close"].tap()
        app.terminate()
        app.launchArguments = base
        app.launch()
        let photo = app.buttons["sort-photo"].firstMatch
        reveal(photo, timeout: 60)
        photo.tap()
        XCTAssertTrue(progress.waitForExistence(timeout: 22))
        XCTAssertTrue(progress.label.contains("已整理 1"))
        shot("03-resumed-with-progress")
        app.buttons["organizing-defer"].tap()
        let partial = app.buttons["confirm-completion"]
        if partial.waitForExistence(timeout: 4) {
            XCTAssertEqual(partial.label, "确认部分完成")
            partial.tap()
            let resume = app.buttons["resume-journey"]
            XCTAssertTrue(resume.waitForExistence(timeout: 12))
            resume.tap()
        }
        let save = app.buttons["organizing-save-layout"]
        for _ in 0..<12 where !save.exists {
            let resume = app.buttons["organizing-resume-deferred"]
            if resume.exists { resume.tap() } else { complete() }
        }
        XCTAssertTrue(save.waitForExistence(timeout: 12))
        shot("04-completed-groups")
        save.tap()
        XCTAssertTrue(app.textFields["organizing-layout-title"].waitForExistence(timeout: 12))
        app.buttons["organizing-save-confirm"].tap()
        let done = app.buttons["organizing-done"]
        XCTAssertTrue(done.waitForExistence(timeout: 12))
        done.tap()
        app.tabBars.buttons["收藏"].firstMatch.tap()
        let card = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'inspiration-'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 18))
        card.tap()
        XCTAssertTrue(app.staticTexts["我整理好的摆法"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "封面是整理前照片")).firstMatch.exists)
        shot("05-saved-layout")
        let reuse = app.buttons["apply-inspiration"]
        reveal(reuse)
        reuse.tap()
        useTestPhoto()
        prepareTwoGroupsIfNeeded(start)
        XCTAssertEqual(start.label, "开始整理")
        let reference = app.buttons["organizing-current-reference"]
        returnToPlanHeader()
        reveal(reference)
        XCTAssertFalse(reference.label.isEmpty)
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "organizing-adaptation").firstMatch.exists
                      || reference.label.contains("参考") || reference.label.contains("摆法"))
        shot("06-reused-in-a-new-space")
        start.tap()
        XCTAssertTrue(progress.waitForExistence(timeout: 20))
        complete()
        XCTAssertTrue(progress.waitForExistence(timeout: 12))
        app.buttons["organizing-close"].tap()
        let close = app.buttons["关闭"].firstMatch
        if close.waitForExistence(timeout: 5) { close.tap() }
        let mine = app.tabBars.buttons["我的"].firstMatch
        reveal(mine, timeout: 16)
        mine.tap()
        let draft = app.buttons["profile-continue-organizing"].firstMatch
        for _ in 0..<4 where !draft.isHittable { app.swipeUp(velocity: .slow) }
        reveal(draft)
        draft.tap()
        XCTAssertTrue(progress.waitForExistence(timeout: 20))
        XCTAssertTrue(progress.label.contains("已整理 1"))
        for _ in 0..<10 where !save.exists { complete() }
        XCTAssertTrue(save.waitForExistence(timeout: 16))
        XCTAssertTrue(app.staticTexts["这一处整理好了"].firstMatch.waitForExistence(timeout: 10))
        shot("07-finished-second-space")
    }

    /// The simulator may have no on-device classifications. Exercise the two
    /// visible manual choices using the same local photos in that case.
    private func prepareTwoGroupsIfNeeded(_ start: XCUIElement) {
        XCTAssertTrue(start.waitForExistence(timeout: 90))
        guard start.label == "自己添加一组" else { return }
        let kind = app.buttons["organizing-kind"].firstMatch
        reveal(kind)
        kind.tap()
        let desk = app.buttons["organizing-kind-桌面"].firstMatch
        XCTAssertTrue(desk.waitForExistence(timeout: 12))
        desk.tap()
        for group in ["学习资料", "日用小物"] {
            selectManualGroup(group, above: start)
        }
        XCTAssertTrue(app.buttons["organizing-stage-学习资料"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.buttons["organizing-stage-日用小物"].exists)
    }

    private func returnToPlanHeader() {
        let kind = app.buttons["organizing-kind"].firstMatch
        guard kind.exists else { return }
        scrollToPlanHeader(kind)
    }

    private func scrollToPlanHeader(_ button: XCUIElement) {
        for _ in 0..<5 {
            if button.isHittable && button.frame.minY > app.navigationBars.firstMatch.frame.maxY { break }
            app.swipeDown(velocity: .slow)
        }
        XCTAssertTrue(button.isHittable)
    }

    private func selectManualGroup(_ group: String, above footer: XCUIElement) {
        let choice = app.buttons["organizing-manual-\(group)"]
        // LazyVGrid creates rows as they scroll into view, including when a saved reference adds a header.
        for _ in 0..<3 where !choice.waitForExistence(timeout: 2) {
            scrollPlan(by: -165)
        }
        revealPlanControl(choice, above: footer)
        choice.tap()
        XCTAssertTrue(choice.waitForNonExistence(timeout: 15))
        XCTAssertTrue(app.buttons["organizing-stage-\(group)"].waitForExistence(timeout: 12))
    }

    private func revealPlanControl(_ choice: XCUIElement, above footer: XCUIElement, timeout: TimeInterval = 25,
                                   file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(choice.waitForExistence(timeout: timeout), file: file, line: line)
        XCTAssertTrue(footer.waitForExistence(timeout: 10), file: file, line: line)
        // A visible sliver counts as hittable, even when the fixed action bar
        // covers the center of the button. Scroll the whole choice into view.
        let top = app.buttons["organizing-close"].firstMatch.frame.maxY + 6
        for _ in 0..<7 {
            let frame = choice.frame
            if choice.isHittable && frame.minY >= top && frame.maxY + 10 <= footer.frame.minY { break }
            scrollPlan(by: frame.minY < top ? 165 : -165)
        }
        XCTAssertTrue(choice.isHittable, "\(choice.identifier) at \(choice.frame), footer at \(footer.frame)", file: file, line: line)
        XCTAssertGreaterThanOrEqual(choice.frame.minY, top, file: file, line: line)
        XCTAssertLessThanOrEqual(choice.frame.maxY, footer.frame.minY, file: file, line: line)
    }

    private func scrollPlan(by offset: CGFloat) {
        // Stay inside the presented sheet, even when iOS adds margins around it.
        let origin = app.coordinate(withNormalizedOffset: CGVector(dx: 0.90, dy: 0.52))
        origin.press(forDuration: 0.12, thenDragTo: origin.withOffset(CGVector(dx: 0, dy: offset)),
                     withVelocity: .slow, thenHoldForDuration: 0.15)
    }

    private func loadTestPhotos() throws {
        for (role, filename) in [("INITIAL", "OrganizingDeskFixture"), ("REUSE", "OrganizingShelfFixture")] {
            let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: filename, withExtension: "jpg"))
            app.launchEnvironment["ORGANIZING_TEST_\(role)"] = try Data(contentsOf: url).base64EncodedString()
        }
    }

    private func useTestPhoto() {
        let button = app.buttons["organizing-test-photo"].firstMatch
        reveal(button, timeout: 55)
        button.tap()
    }

    private func reveal(_ element: XCUIElement, timeout: TimeInterval = 18, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), file: file, line: line)
        for _ in 0..<4 where !element.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(element.isHittable, file: file, line: line)
    }

    private func complete() {
        let verify = app.buttons["organizing-confirm-group"]
        let placed = app.buttons["organizing-complete-group"]
        if verify.exists {
            verify.tap()
            let confirm = app.buttons["organizing-edit-confirm"]
            XCTAssertTrue(confirm.waitForExistence(timeout: 12))
            confirm.tap()
        }
        XCTAssertTrue(placed.waitForExistence(timeout: 15))
        placed.tap()
        let check = app.buttons["confirm-completion"]
        if check.waitForExistence(timeout: 1.5) {
            check.tap()
            if app.buttons["resume-journey"].waitForExistence(timeout: 1) { app.buttons["resume-journey"].tap() }
        }
    }

    private func shot(_ title: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = title
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
