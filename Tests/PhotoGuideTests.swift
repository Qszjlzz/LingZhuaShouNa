import CoreML
import XCTest
@testable import SmartPawNest

final class PhotoGuideTests: XCTestCase {
    func testDetailCropStaysInsideOrientedPhoto() throws {
        let size = CGSize(width: 1200, height: 600)
        let corner = CGRect(x: 0.9, y: 0.8, width: 0.1, height: 0.2)
        let result = try XCTUnwrap(OrganizingDetailPhoto.cropRect(corner, pixels: size))
        XCTAssertEqual(result.maxX, size.width)
        XCTAssertEqual(result.maxY, size.height)
        XCTAssertLessThan(result.minX, 1080)
        XCTAssertLessThan(result.minY, 480)
        XCTAssertNil(OrganizingDetailPhoto.cropRect(.zero, pixels: size))
        XCTAssertNil(OrganizingDetailPhoto.cropRect(corner.offsetBy(dx: 1, dy: 1), pixels: size))
    }

    func testArrowWordingUsesDirectionRatherThanAbsoluteRegion() {
        let phone = CGRect(x: 0.28, y: 0.82, width: 0.19, height: 0.11)
        let point = CGPoint(x: 0.63, y: 0.86)
        XCTAssertEqual(PhotoLayout.location(point), "下方")
        XCTAssertEqual(PhotoLayout.direction(from: phone, to: point), "往右挪到绿圈处")
        XCTAssertEqual(PhotoLayout.direction(from: phone, to: .init(x: 0.2, y: 0.7)), "往左上挪到绿圈处")
        XCTAssertEqual(PhotoLayout.direction(from: phone, to: .init(x: 0.4, y: 0.4)), "往上挪到绿圈处")
    }

    func testEffectPictureOnlyShowsKnownPositions() throws {
        var stage = OrganizingStage(group: .study, observations: [], position: .rightBack)
        XCTAssertEqual(OrganizingIllustratedPlacement(stage), .surface(.rightBack))
        stage.position = .drawer
        XCTAssertEqual(OrganizingIllustratedPlacement(stage), .container(.drawer))
        stage.position = .stay
        XCTAssertEqual(OrganizingIllustratedPlacement(stage), .stays)
        XCTAssertFalse(OrganizingIllustratedPlacement(stage).positioned)
        stage.observations = [.init(group: .study, name: "书本",
                                     box: CGRect(x: 0.2, y: 0.5, width: 0.1, height: 0.2), localized: true)]
        XCTAssertEqual(OrganizingIllustratedPlacement(stage), .unspecified)
        stage.destination = .init(x: 0.84, y: 0.77)
        stage.position = .rightFront
        XCTAssertEqual(OrganizingIllustratedPlacement(stage), .surface(.rightFront))
        stage.observations[0].uncertain = true
        XCTAssertEqual(OrganizingIllustratedPlacement(stage), .check)
        XCTAssertFalse(OrganizingIllustratedPlacement(stage).positioned)
    }

    func testRawViewDoesNotReferToInvisibleMarks() {
        let box = CGRect(x: 0.28, y: 0.82, width: 0.19, height: 0.11)
        var stage = OrganizingStage(group: .equipment, alias: "手机",
                                    observations: [.init(group: .equipment, box: box, localized: true)],
                                    position: .rightFront, destination: .init(x: 0.63, y: 0.86))
        XCTAssertEqual(stage.photoInstruction(showingMarks: true), "把手机往右挪到绿圈处")
        XCTAssertEqual(stage.photoInstruction(showingMarks: false), "把手机移到右前侧")
        XCTAssertEqual(stage.placementLine, "移到右前侧")
        stage.observations[0].uncertain = true
        XCTAssertEqual(stage.photoInstruction(showingMarks: false), "这是手机吗？")
    }

    func testPlacementPictureSeparatesAnglesAndCompletedItems() throws {
        var session = OrganizingSession()
        let box = CGRect(x: 0.3, y: 0.38, width: 0.2, height: 0.3)
        let source = OrganizingObservation(group: .equipment, box: box, keepsInPlace: true, localized: true)
        let laptop = OrganizingStage(group: .equipment, alias: "电脑", observations: [source], position: .stay, status: .done)
        let plant = OrganizingStage(group: .plants, observations: [.init(group: .plants, box: box, photo: .supplement,
                                                                        localized: true)], position: .stay)
        let unplaced = OrganizingStage(group: .study, observations: [.init(group: .study, box: box, localized: true)],
                                       position: .stay, status: .done)
        let waiting = OrganizingStage(group: .plants, observations: [.init(group: .plants, box: box, uncertain: true,
                                                                          localized: true)], position: .stay)
        let drawer = OrganizingStage(group: .daily, observations: [], position: .drawer, status: .done)
        session.stages = [laptop, plant, unplaced, waiting, drawer]
        let proposed = OrganizingPicturePlan(session, completedOnly: false)
        XCTAssertEqual(proposed.surface(.original).map(\.id), [laptop.id])
        XCTAssertEqual(proposed.surface(.original).first?.point, CGPoint(x: box.midX, y: box.midY))
        XCTAssertEqual(proposed.surface(.supplement).map(\.id), [plant.id])
        XCTAssertEqual(proposed.omitted, 2)
        let confirmed = OrganizingPicturePlan(session, completedOnly: true)
        XCTAssertTrue(confirmed.surface(.supplement).isEmpty)
        XCTAssertEqual(confirmed.items.map(\.id), [laptop.id, drawer.id])
        XCTAssertEqual(confirmed.stored.map(\.id), [drawer.id])
        XCTAssertEqual(confirmed.omitted, 1)
    }

    func testPictureSpacingKeepsNearbyItemsOnTheCorrectSide() throws {
        let positions = try XCTUnwrap(OrganizingPicturePlan.centers([0.04, 0.63, 0.76], width: 308, cell: 78))
        XCTAssertGreaterThanOrEqual(positions[0], 39)
        XCTAssertGreaterThanOrEqual(positions[1], 154)
        XCTAssertGreaterThanOrEqual(positions[2] - positions[1], 78)
        XCTAssertLessThanOrEqual(positions[2], 308 - 39)
        XCTAssertNil(OrganizingPicturePlan.centers([0.58, 0.71, 0.82], width: 308, cell: 78))
        XCTAssertNil(OrganizingPicturePlan.centers([0.2, 0.8], width: 130, cell: 78))
    }

    func testFinishPictureKeepsUserPhotoAndConfirmedMoveSeparate() throws {
        var session = OrganizingSession()
        session.stages = [.init(group: .daily, observations: [], position: .leftBack)]
        let stage = try XCTUnwrap(session.pending)
        let completed = session.completion(finishing: stage.id)
        XCTAssertNil(completed.after)
        XCTAssertEqual(completed.completed, 1)
        XCTAssertEqual(session.completed, 0)
        var withPhoto = completed
        withPhoto.after = Data([1, 5, 9])
        let restored = try XCTUnwrap(OrganizingSession.read(JSONEncoder().encode(withPhoto)))
        XCTAssertEqual(restored.after, withPhoto.after)
        XCTAssertTrue(restored.isFinished)
        XCTAssertEqual(OrganizingIllustratedPlacement(try XCTUnwrap(restored.stages.first)), .surface(.leftBack))
    }

    func testDetectorOnOrientedDeskJPEG() async throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "OrganizingDeskFixture", withExtension: "jpg"))
        let data = try Data(contentsOf: url)
        let scan = try await RoomLens.shared.organizingScan(data)
        XCTAssertEqual(scan.source, .device)
        let located = scan.observations.filter { $0.localized == true }
        XCTAssertTrue(located.contains { $0.group == .equipment })
        XCTAssertTrue(located.contains { $0.group == .drinks && $0.uncertain })
        XCTAssertGreaterThanOrEqual(located.count, 3)
        XCTAssertTrue(located.allSatisfy { CGRect(x: 0, y: 0, width: 1, height: 1).contains($0.box ?? .null) })
        var session = OrganizingSession()
        session.apply(scan, photo: .original)
        let paperBin = CGRect(x: 0, y: 0.5, width: 0.28, height: 0.38)
        XCTAssertFalse(session.marks(in: .original).compactMap(\.destination).contains(where: paperBin.contains))
        XCTAssertFalse(located.contains { $0.name == "键盘" }, "Do not move the laptop keyboard separately.")
        XCTAssertEqual(session.furnitureSuggestion, .desk)
        XCTAssertNotNil(Bundle.main.url(forResource: "YOLOX-NOTICE", withExtension: "txt"))
    }

    func testDetectorUsesTopLeftAndRejectsPaddingAndDuplicate() throws {
        let values = try MLMultiArray(shape: [1, 5376, 84], dataType: .float32)
        values.withUnsafeMutableBufferPointer(ofType: Float.self) { buffer, _ in
            buffer.update(repeating: 0)
            for (i, dx) in [(16 * 64 + 8, 0), (16 * 64 + 9, -1), (16 * 64 + 20, 0), (49 * 64 + 20, 0)] {
                buffer[84 * i] = Float(dx)
                buffer[84 * i + 2] = log(6)
                buffer[84 * i + 3] = log(6)
                buffer[84 * i + 45] = 0.93
            }
        }
        let hits = try PhotoObjectDetector.decode(values, size: .init(width: 512, height: 256))
        XCTAssertEqual(hits.count, 2)
        XCTAssertEqual(try XCTUnwrap(hits.first).box.midY, 0.5, accuracy: 0.0001)
        XCTAssertTrue(hits.contains { abs($0.box.midX - 0.125) < 0.001 })
        let invalid = try MLMultiArray(shape: [1, 2], dataType: .float32)
        XCTAssertThrowsError(try PhotoObjectDetector.decode(invalid, size: .init(width: 512, height: 256)))
    }

    func testInvalidImageDoesNotInventResults() async {
        do {
            _ = try await RoomLens.shared.organizingScan(Data([0, 25, 123]))
            XCTFail("Invalid image accepted")
        } catch { XCTAssertTrue(error is CocoaError) }
    }

    private func example(_ code: Int, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat = 0.11, _ height: CGFloat = 0.16) -> PhotoObjectDetector.Hit {
        .init(code: code, score: 0.89, box: CGRect(x: x, y: y, width: width, height: height))
    }
    private func make(_ hits: [PhotoObjectDetector.Hit]) -> OrganizingSession {
        var session = OrganizingSession()
        session.apply(PhotoObjectDetector.scan(hits, scene: "书桌", photo: .original), photo: .original)
        return session
    }

    func testTwoCupsNeedIndividualConfirmationAndSurviveRelaunch() throws {
        let samples = [example(41, 0.08, 0.68), example(41, 0.41, 0.71)]
        var session = make(samples)
        XCTAssertEqual(session.marks(in: .original).count, 2)
        XCTAssertTrue(session.stages.allSatisfy { $0.needsReview && $0.destination == nil })
        let first = try XCTUnwrap(session.pending)
        session.setStatus(.done, for: first.id)
        XCTAssertEqual(session.completed, 0)
        session.phase = .working
        XCTAssertTrue(session.saveMark(id: first.id, photo: .original, name: "马克杯", group: .drinks,
                                       box: try XCTUnwrap(first.photograph?.box), move: .point(.init(x: 0.78, y: 0.52))))
        let mark = try XCTUnwrap(session.marks(in: .original, only: first.id).first)
        XCTAssertEqual(mark.destination, .init(x: 0.78, y: 0.52))
        session.setStatus(.done, for: first.id)
        let second = try XCTUnwrap(session.pending)
        XCTAssertTrue(second.needsReview)
        XCTAssertNotEqual(second.id, first.id)
        session.setStatus(.later, for: second.id)
        session.pause(note: "剩下一只")
        var restored = try XCTUnwrap(OrganizingSession.read(JSONEncoder().encode(session)))
        XCTAssertEqual(restored, session)
        restored.resume(note: "剩下一只")
        XCTAssertEqual(restored.pending?.id, second.id)
        XCTAssertEqual(restored.completed, 1)
        XCTAssertTrue(restored.saveMark(id: second.id, photo: .original, name: "笔筒", group: .storage,
                                        box: try XCTUnwrap(second.photograph?.box), move: .stay))
        let complete = restored.completion(finishing: second.id)
        XCTAssertTrue(complete.isFinished)
        XCTAssertEqual(complete.marks(in: .original, only: first.id).first?.destination, mark.destination)
        XCTAssertEqual(complete.stages.last?.title, "笔筒")
        XCTAssertFalse(restored.isFinished)
    }

    func testClearAreaAvoidsTargetsAndPreservesCompletedLocations() throws {
        var session = make([example(67, 0.41, 0.68), example(64, 0.53, 0.44)])
        let first = try XCTUnwrap(session.pending)
        let initial = try XCTUnwrap(first.destination)
        let area = CGRect(x: initial.x - 0.09, y: initial.y - 0.07, width: 0.18, height: 0.14)
        session.clearArea = area
        session.arrange()
        XCTAssertTrue(session.stages.compactMap(\.destination).allSatisfy { !area.contains($0) })
        let draft = session
        XCTAssertFalse(session.saveMark(id: first.id, photo: .original, name: first.title, group: first.group,
                                        box: try XCTUnwrap(first.photograph?.box), move: .point(initial)))
        XCTAssertEqual(session, draft)
        let placement = try XCTUnwrap(session.pending)
        session.setStatus(.done, for: placement.id)
        session.setReserved([.leftBack, .rightBack], true)
        XCTAssertEqual(session.stages.first { $0.id == placement.id }?.destination, placement.destination)
        XCTAssertFalse(session.saveMark(id: placement.id, photo: .original, name: "已完成", group: .other,
                                        box: try XCTUnwrap(placement.photograph?.box), move: .stay))
    }

    func testManualCircleUndoAndRemovalNeverEraseItsNeighbour() throws {
        var session = make([example(73, 0.2, 0.6)])
        let existing = try XCTUnwrap(session.stages.first)
        let before = session
        let box = try XCTUnwrap(PhotoLayout.box(from: CGPoint(x: 0.64, y: 0.82), to: CGPoint(x: 0.42, y: 0.59)))
        XCTAssertTrue(session.saveMark(id: nil, photo: .original, name: "讲义", group: .study, box: box, move: .suggested))
        XCTAssertEqual(session.marks(in: .original).count, 2)
        let undo = PlanRevisionUndo(before: before, applied: session)
        XCTAssertEqual(undo.previous(ifUnchanged: session), before)
        session.remove(existing.id)
        XCTAssertEqual(session.stages.first?.title, "讲义")
        XCTAssertNil(undo.previous(ifUnchanged: session))
        XCTAssertFalse(session.ignoredGroups.contains(.study))
        XCTAssertFalse(session.saveMark(id: nil, photo: .original, name: "", group: .study, box: box, move: .stay))
    }

    func testNoArrowOnEquipmentOrWhenNoSafePointExists() throws {
        let device = example(63, 0.11, 0.3, 0.71, 0.4)
        var session = make([device, example(41, 0.42, 0.76)])
        let cup = try XCTUnwrap(session.stages.first { $0.group == .drinks })
        let box = try XCTUnwrap(cup.photograph?.box)
        for point in [CGPoint(x: 0.5, y: 0.79), CGPoint(x: 0.6, y: 0.3), CGPoint(x: 0.94, y: 0.41)] {
            XCTAssertFalse(session.saveMark(id: cup.id, photo: .original, name: "杯", group: .drinks, box: box, move: .point(point)))
        }
        session.clearArea = PhotoLayout.bounds
        XCTAssertTrue(session.saveMark(id: cup.id, photo: .original, name: "水杯", group: .drinks, box: box, move: .suggested))
        XCTAssertTrue(session.marks(in: .original).allSatisfy { $0.destination == nil })
    }

    func testPhotoLayoutIsNotTruncatedAndEachViewUsesItsOwnImage() throws {
        let hits = (0..<15).map { i in example(67, CGFloat(i % 5) * 0.19, CGFloat(i / 5) * 0.20) }
        var session = make(hits)
        XCTAssertEqual(session.marks(in: .original).count, 15)
        session.supplement = Data([1])
        session.apply(PhotoObjectDetector.scan([example(24, 0.42, 0.36)], scene: nil, photo: .supplement), photo: .supplement)
        XCTAssertEqual(session.marks(in: .supplement).count, 1)
        XCTAssertEqual(session.marks(in: .original).count, 15)
        let only = try XCTUnwrap(session.marks(in: .supplement).first)
        XCTAssertTrue(session.marks(in: .original, only: only.id).isEmpty)
        let samples = session.marks(in: .original).compactMap(\.destination)
        XCTAssertEqual(Set(samples.map { "\($0.x)/\($0.y)" }).count, samples.count)
    }

    func testVersionOneGroupSessionKeepsLegacyBehavior() throws {
        var original = OrganizingSession()
        original.add(group: .study, title: "课本")
        let data = try JSONEncoder().encode(original)
        let saved = try XCTUnwrap(OrganizingSession.read(data))
        XCTAssertFalse(saved.hasPhotoGuide)
        XCTAssertNil(saved.clearArea)
        XCTAssertEqual(saved.pending?.title, "课本")
        XCTAssertEqual(saved.version, 1)
    }

    func testFollowingSelectedMarkPreservesNumbersProgressAndPausedSelection() throws {
        var session = make([example(41, 0.18, 0.51), example(67, 0.62, 0.68), example(64, 0.31, 0.35)])
        let ids = session.stages.map(\.id)
        XCTAssertFalse(session.followMark(UUID()))
        XCTAssertTrue(session.followMark(ids[2]))
        XCTAssertEqual(session.pending?.id, ids[2])
        XCTAssertEqual(session.completed, 0)
        XCTAssertEqual(session.deferred, 0)
        session.pause(note: "")
        var restored = try XCTUnwrap(OrganizingSession.read(JSONEncoder().encode(session)))
        restored.resume(note: "")
        XCTAssertEqual(restored.pending?.id, ids[2])
        restored.setStatus(.later, for: ids[2])
        XCTAssertEqual(restored.pending?.id, ids[0])
        XCTAssertTrue(restored.followMark(ids[2]))
        XCTAssertEqual(restored.deferred, 0)
        restored.setStatus(.done, for: ids[2])
        XCTAssertEqual(restored.completed, 1)
        XCTAssertFalse(restored.followMark(ids[2]))
        XCTAssertEqual(restored.pending?.id, ids[0])
        XCTAssertEqual(restored.stages.map(\.id), ids)
        XCTAssertTrue(restored.followMark(ids[1]))
        restored.remove(ids[1])
        XCTAssertNil(restored.focusedStageID)
        XCTAssertEqual(restored.pending?.id, ids[0])
    }

    func testInwardPointerAlwaysFacesTheMarkAndNeverInventsALanding() throws {
        for size in [CGSize(width: 195, height: 342), CGSize(width: 350, height: 160)] {
            let ink = PhotoInk(size: size)
            for center in [CGPoint(x: 0.1, y: 0.1), .init(x: 0.9, y: 0.9), .init(x: 0.5, y: 0.5)] {
                let mark = PhotoMark(id: UUID(), number: 1, box: PhotoLayout.centered(at: center, size: .init(width: 0.2, height: 0.2)), name: "杯子", destination: nil)
                let rect = ink.frame(mark, mode: .step)
                let pointer = try XCTUnwrap(ink.pointer(toward: rect))
                XCTAssertTrue(CGRect(origin: .zero, size: size).contains(pointer.start))
                XCTAssertLessThan(hypot(pointer.tip.x - rect.midX, pointer.tip.y - rect.midY),
                                  hypot(pointer.start.x - rect.midX, pointer.start.y - rect.midY))
                XCTAssertNil(mark.destination)
            }
        }
    }

    func testAdjacentBadgesRemainLegibleAtThePhotoEdge() {
        let drawing = PhotoInk(size: .init(width: 320, height: 200))
        let marks = [0.0, 0.052, 0.105].enumerated().map { index, x in
            PhotoMark(id: UUID(), number: index + 1, box: .init(x: x, y: 0, width: 0.05, height: 0.18),
                      name: "杯子", destination: nil)
        }
        let points = drawing.numberCenters(marks, mode: .overview)
        XCTAssertEqual(points.count, 3)
        for (index, point) in points.enumerated() {
            XCTAssertTrue(point.x >= 12 && point.y >= 12)
            for neighbor in points.prefix(index) {
                XCTAssertGreaterThanOrEqual(hypot(point.x - neighbor.x, point.y - neighbor.y), 21)
            }
        }
    }

    func testPortraitLandscapeAndOutOfRangeGeometry() throws {
        let unit = CGRect(x: 0.2, y: 0.35, width: 0.4, height: 0.18)
        for size in [CGSize(width: 390, height: 145), CGSize(width: 202, height: 391)] {
            let drawing = PhotoInk(size: size)
            let mark = PhotoMark(id: UUID(), number: 1, box: unit, name: "书", destination: nil)
            let frame = drawing.frame(mark, mode: .overview)
            let normalized = drawing.normalized(CGPoint(x: frame.midX, y: frame.midY))
            XCTAssertEqual(normalized.x, unit.midX, accuracy: 0.001)
            XCTAssertEqual(normalized.y, unit.midY, accuracy: 0.001)
            XCTAssertEqual(drawing.normalized(CGPoint(x: -1, y: 500)), CGPoint(x: 0, y: 1))
        }
    }

    func testUnlocatedPlacementIsReportedAsDoneAfterCompleting() throws {
        var session = make([example(67, 0.33, 0.6)])
        session.clearArea = PhotoLayout.bounds
        session.arrange()
        let item = try XCTUnwrap(session.pending)
        XCTAssertEqual(item.placementLine, "请选一个空位")
        let done = session.completion(finishing: item.id)
        XCTAssertEqual(done.stages.first?.placementLine, "已自行摆好")
        XCTAssertNil(done.marks(in: .original).first?.destination)
    }

    func testReplacingSupplementDoesNotReuseCoordinatesOrDropConfirmedWork() throws {
        var session = make([example(67, 0.23, 0.66)])
        let first = PhotoObjectDetector.scan([example(24, 0.62, 0.6), example(41, 0.13, 0.57), example(73, 0.31, 0.5)],
                                             scene: "书桌", photo: .supplement)
        XCTAssertTrue(session.replaceSupplement(Data([4]), with: first))
        let moved = try XCTUnwrap(session.stages.first { $0.title == "背包" })
        session.setStatus(.done, for: moved.id)
        let revised = try XCTUnwrap(session.stages.first { $0.title == "杯子" })
        XCTAssertTrue(session.saveMark(id: revised.id, photo: .supplement, name: "笔筒", group: .storage,
                                      box: try XCTUnwrap(revised.photograph?.box), move: .point(.init(x: 0.87, y: 0.42))))
        let deferred = try XCTUnwrap(session.stages.first { $0.title == "书本" })
        session.setStatus(.later, for: deferred.id)
        let original = session.marks(in: .original)
        let previous = session
        let duplicate = PhotoObjectDetector.scan([example(67, 0.63, 0.62)], scene: "书桌", photo: .supplement)
        XCTAssertFalse(session.replaceSupplement(Data([5]), with: duplicate))
        XCTAssertEqual(session, previous)
        let next = PhotoObjectDetector.scan([example(76, 0.25, 0.5)], scene: nil, photo: .supplement)
        XCTAssertTrue(session.replaceSupplement(Data([6]), with: next))
        XCTAssertEqual(session.marks(in: .supplement).map(\.name), ["剪刀"])
        XCTAssertEqual(session.marks(in: .original).map(\.id), original.map(\.id))
        XCTAssertEqual(session.stages.first { $0.id == moved.id }?.status, .done)
        XCTAssertEqual(session.stages.first { $0.id == deferred.id }?.status, .later)
        let kept = try XCTUnwrap(session.stages.first { $0.id == revised.id })
        XCTAssertEqual(kept.title, "笔筒")
        XCTAssertNil(kept.destination)
        XCTAssertNil(kept.photograph)
        XCTAssertEqual(PlanRevisionUndo(before: previous, applied: session).previous(ifUnchanged: session), previous)
    }

    func testServicePlanRespectsCorrectionsAndUsesOnlyConfirmedStorage() throws {
        var session = make([example(73, 0.51, 0.63), example(67, 0.22, 0.71)])
        let book = try XCTUnwrap(session.stages.first { $0.group == .study })
        let phone = try XCTUnwrap(session.stages.first { $0.group == .equipment })
        XCTAssertTrue(session.saveMark(id: phone.id, photo: .original, name: "备用机", group: .equipment,
                                      box: try XCTUnwrap(phone.photograph?.box), move: .stay))
        let advice = OrganizingServiceAdvice(steps: [
            .init(group: .study, position: .shelf, action: "放入层架", check: nil, reason: nil),
            .init(group: .equipment, position: .rightBack, action: nil, check: nil, reason: nil)
        ], reference: nil, referenceSource: nil)
        let scan = OrganizingScan(kind: .desk, observations: [
            .init(group: .study, name: "课本", box: book.photograph?.box),
            .init(group: .equipment, name: "手机", box: phone.photograph?.box),
            .init(group: .daily, name: "手提包", box: .init(x: 0.7, y: 0.28, width: 0.2, height: 0.15))
        ], source: .service, elapsedMS: 24)
        session.applyService(scan, advice: advice)
        XCTAssertEqual(session.marks(in: .original).count, 3)
        XCTAssertNotEqual(session.stages.first { $0.id == book.id }?.position, .shelf)
        session.setAvailable(.shelf, true)
        XCTAssertEqual(session.stages.first { $0.id == book.id }?.position, .shelf)
        XCTAssertEqual(session.stages.first { $0.id == phone.id }?.title, "备用机")
        XCTAssertEqual(session.stages.first { $0.id == phone.id }?.position, .stay)
        session.setStatus(.done, for: book.id)
        session.setAvailable(.shelf, false)
        session.applyService(scan, advice: nil)
        XCTAssertEqual(session.stages.first { $0.id == book.id }?.position, .shelf)
        XCTAssertEqual(session.marks(in: .original).count, 3)
    }

    func testNoForcedMovesOnShelvesCloseupsOrStationaryTools() {
        let shelf = PhotoObjectDetector.scan([example(73, 0.23, 0.4), example(73, 0.53, 0.35)],
                                             scene: "开放架", photo: .original)
        var session = OrganizingSession()
        session.apply(shelf, photo: .original)
        XCTAssertEqual(session.furnitureSuggestion, .shelf)
        XCTAssertTrue(session.marks(in: .original).allSatisfy { $0.destination == nil })
        let detail = PhotoObjectDetector.scan([example(74, 0.42, 0.58)], scene: "相机特写", photo: .original)
        XCTAssertTrue(detail.observations.isEmpty)
        let desk = make([example(64, 0.68, 0.73), example(67, 0.42, 0.65)])
        XCTAssertNil(desk.stages.first { $0.title == "鼠标" }?.destination)
        XCTAssertNotNil(desk.stages.first { $0.title == "手机" }?.destination)
        let cups = make([example(41, 0.28, 0.68), example(41, 0.43, 0.68)])
        XCTAssertTrue(cups.summaryOfPhoto(.original)?.contains("2件") == true)
    }

    func testNewDrawingCannotResetCompletedStepsOrBorrowAnotherAngle() throws {
        var session = make([example(67, 0.42, 0.65), example(64, 0.76, 0.55)])
        let original = try XCTUnwrap(session.pending)
        session.setStatus(.done, for: original.id)
        let completed = try XCTUnwrap(session.stages.first { $0.id == original.id })
        session.apply(PhotoObjectDetector.scan([example(41, 0.25, 0.32)], scene: nil, photo: .supplement), photo: .original)
        XCTAssertFalse(session.stages.contains { $0.group == .drinks })
        XCTAssertTrue(session.saveMark(id: nil, photo: .original, name: "书本", group: .study,
                                       box: .init(x: 0.12, y: 0.34, width: 0.12, height: 0.14), move: .stay))
        XCTAssertEqual(session.stages.first { $0.id == original.id }, completed)
    }

    func testReferenceChoicesMoveOnlyCompatiblePhotoItems() throws {
        var session = make([example(67, 0.445, 0.51)])
        var ref = OrganizingReference(image: Data())
        ref.preference = .clear
        session.setReference(ref)
        let original = try XCTUnwrap(session.pending)
        let clear = try XCTUnwrap(original.destination)
        XCTAssertFalse((0.33...0.67).contains(clear.x))
        XCTAssertTrue(original.reason(avoiding: nil, preference: .clear).contains("中间留空"))
        ref.preference = .visible
        session.setReference(ref)
        let near = try XCTUnwrap(session.pending?.destination)
        XCTAssertGreaterThanOrEqual(near.y, 0.69)
        XCTAssertNotEqual(clear, near)
        let box = try XCTUnwrap(original.photograph?.box)
        XCTAssertTrue(session.saveMark(id: original.id, photo: .original, name: "手机", group: .equipment,
                                       box: box, move: .point(near)))
        ref.preference = .clear
        session.setReference(ref)
        XCTAssertEqual(session.pending?.destination, near)

        var storage = make([example(77, 0.34, 0.53), example(24, 0.70, 0.43)])
        ref.preference = .grouped
        storage.setReference(ref)
        XCTAssertFalse(storage.stages.contains { $0.position == .tray })
        storage.setAvailable(.tray, true)
        XCTAssertEqual(storage.stages.first { $0.title == "毛绒玩具" }?.position, .tray)
        XCTAssertNotEqual(storage.stages.first { $0.title == "背包" }?.position, .tray)
        storage.setAvailable(.tray, false)
        XCTAssertFalse(storage.stages.contains { $0.position == .tray })
    }

    func testGroupedPreferenceHonoursKnownNeighbourWithoutCopyingItsPoint() throws {
        var session = make([])
        let first = CGRect(x: 0.15, y: 0.31, width: 0.09, height: 0.07)
        let second = CGRect(x: 0.36, y: 0.42, width: 0.07, height: 0.07)
        let fixed = CGPoint(x: 0.79, y: 0.69)
        XCTAssertTrue(session.saveMark(id: nil, photo: .original, name: "笔", group: .study, box: first, move: .point(fixed)))
        XCTAssertTrue(session.saveMark(id: nil, photo: .original, name: "铅笔", group: .study, box: second, move: .suggested))
        var ref = OrganizingReference(image: Data())
        ref.preference = .grouped
        session.setReference(ref)
        let point = try XCTUnwrap(session.stages.first { $0.title == "铅笔" }?.destination)
        XCTAssertGreaterThan(point.x, 0.5)
        XCTAssertGreaterThan(hypot(point.x - fixed.x, point.y - fixed.y), 0.104)
        session.setReserved([.rightBack, .rightFront], true)
        XCTAssertLessThan(try XCTUnwrap(session.stages.first { $0.title == "铅笔" }?.destination).x, 0.5)
    }

    func testCorrectingSceneChangesAdviceAndKeepsConfirmedPhotoWork() throws {
        var session = make([example(41, 0.06, 0.67), example(41, 0.5, 0.7)])
        let ids = session.stages.map(\.id)
        session.confirmPhotoScene("厨房台面")
        XCTAssertEqual(session.kind, .corner)
        XCTAssertTrue(session.summaryOfPhoto(.original)?.contains("备餐") == true)
        XCTAssertNil(session.furnitureSuggestion)
        XCTAssertEqual(session.stages.map(\.id), ids)
        session.confirmPhotoScene("洗手台")
        XCTAssertTrue(session.stages[0].reason(avoiding: nil, scene: session.sceneHint).contains("洗护用品"))
        session.confirmPhotoScene("沙发")
        XCTAssertEqual(session.furnitureSuggestion, .sofa)
        session.confirmKind(.desk)
        XCTAssertNil(session.sceneHint)
        XCTAssertEqual(session.furnitureSuggestion, .desk)
        XCTAssertEqual(session.stages.map(\.id), ids)
    }

    /// Optional local evaluation set. Photos stay outside the application and the repository.
    func testExternalPhotoSetWhenSupplied() async throws {
        guard let folder = ProcessInfo.processInfo.environment["GUIDE_EVAL_FOLDER"] else {
            throw XCTSkip("Set GUIDE_EVAL_FOLDER for real-photo validation.")
        }
        let images = try FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: folder), includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "jpg" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        XCTAssertFalse(images.isEmpty)
        for image in images {
            let raw = try Data(contentsOf: image)
            let input = try XCTUnwrap(LibraryImageData.downsample(raw))
            let scan = try await RoomLens.shared.organizingScan(input)
            var sample = OrganizingSession()
            sample.apply(scan, photo: .original)
            let marks = sample.marks(in: .original)
            XCTAssertTrue(marks.allSatisfy { PhotoLayout.bounds.contains($0.box) })
            let needles = marks.compactMap(\.destination)
            XCTAssertTrue(needles.allSatisfy { target in !marks.contains { $0.box.contains(target) } })
            XCTAssertEqual(Set(marks.map(\.id)).count, marks.count)
            let report = try JSONEncoder().encode(sample)
            print("PHOTO_REPORT", image.deletingPathExtension().lastPathComponent, String(decoding: report, as: UTF8.self))
        }
    }
}
