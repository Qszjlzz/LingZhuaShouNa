import XCTest
import SwiftData
@testable import SmartPawNest

final class SortingTests:XCTestCase {
    func testGeometryAndLock() throws {
        let items=[Sighting(name:"键盘",box:CGRect(x:0.1,y:0.6,width:0.6,height:0.17),score:0.91),
                   Sighting(name:"杯子",box:CGRect(x:0.65,y:0.52,width:0.12,height:0.18),score:0.8)]
        var p=SortingPlan(evidence:.init(scene:"书桌",style:"",objects:items,panels:[],elapsedMS:0))
        XCTAssertEqual(p.steps.map(\.object.name),["杯子"])
        XCTAssertTrue(p.findings.contains{$0.title.contains("饮品")})
        p.rendered=Data([1]);p.moves[1].placed=true;p.arrange()
        XCTAssertNil(p.rendered)
        XCTAssertTrue(p.steps.isEmpty)
        let restored=try JSONDecoder().decode(SortingPlan.self,from:JSONEncoder().encode(p))
        XCTAssertEqual(restored.moves.first?.id,items.first?.id)
    }

    func testDrawerRequiresSpaceAndRespectsPlacedItems() throws {
        let items=["笔","耳机","待确认物品"].map { Sighting(name:$0,box:CGRect(x:0.5,y:0.5,width:0.1,height:0.1),score:0.7) }
        var p=SortingPlan(evidence:.init(scene:"书桌",style:"",objects:items,panels:[],elapsedMS:0))
        p.furnitureID=UUID()
        p.preference="小物入抽屉"
        p.arrange()
        XCTAssertEqual(p.steps.count,2)
        XCTAssertFalse(p.moves.contains { $0.target.contains("抽屉") })
        p.reviewDrawer("下抽屉",space:true)
        p.arrange()
        XCTAssertEqual(p.steps.map(\.target),["下抽屉","下抽屉"])
        p.moves[0].placed=true
        p.reviewDrawer(nil,space:false)
        p.arrange()
        XCTAssertEqual(p.moves[0].target,"下抽屉")
        XCTAssertEqual(p.steps.map(\.target),["右侧"])
    }

    func testSameDeskChangesWithHabitAndCanResume() throws {
        let items=["笔","耳机","书本","键盘","待确认物品","杯子"].map {
            Sighting(name:$0,box:CGRect(x:0.5,y:0.5,width:0.1,height:0.1),score:0.7)
        }
        var p=SortingPlan(evidence:.init(scene:"书桌",style:"",objects:items,panels:[],elapsedMS:0))
        p.furnitureID=UUID()
        p.reviewDrawer("下抽屉",space:true)
        p.criteria.interpret("我用左手写字，希望留白")
        p.moves[0].frequent=true
        p.arrange()
        XCTAssertEqual(p.moves[0].target,"左侧")
        XCTAssertEqual(p.moves[1].target,"下抽屉")
        p.criteria.goal = .display
        p.arrange()
        XCTAssertEqual(p.moves[1].target,"右侧")
        p.budget=5
        p.beginRound()
        XCTAssertEqual(p.criteria.queue.count,2)
        XCTAssertEqual(p.currentMove?.object.name,"杯子")
        p.criteria.skipped.insert(items[5].id)
        let next=try XCTUnwrap(p.currentMove)
        XCTAssertFalse(next.pendingName)
        XCTAssertNotEqual(next.object.name,"键盘")
        var restored=try JSONDecoder().decode(SortingPlan.self,from:JSONEncoder().encode(p))
        XCTAssertEqual(restored.currentMove?.id,next.id)
        XCTAssertFalse(restored.moves.contains(where:\.placed))
        restored.moves[try XCTUnwrap(restored.moves.firstIndex(where:{$0.id==next.id}))].placed=true
        XCTAssertNil(restored.currentMove)
        restored.beginRound()
        XCTAssertEqual(restored.criteria.queue.count,2)
        XCTAssertFalse(restored.criteria.queue.contains(next.id))
        XCTAssertFalse(restored.criteria.queue.contains(items[5].id))
    }

    func testReferenceIsOptionalAndDoesNotMoveProtectedItems() throws {
        let book=Sighting(name:"书本",box:CGRect(x:0.74,y:0.5,width:0.12,height:0.2),score:0.85)
        var scan=ScanEvidence(scene:"书桌",style:"桌上物品密集",objects:[book],panels:[],elapsedMS:0)
        var plan=SortingPlan(evidence:scan)
        plan.guide=GuideSettings()
        plan.reference=DeskReference(scan:scan,index:1)
        plan.arrange()
        XCTAssertEqual(plan.moves.first?.target,"左侧")
        XCTAssertEqual(plan.reference?.hints.first?.zone,"右侧")
        plan.reference?.hints[0].enabled=true
        plan.arrange()
        XCTAssertNil(plan.currentMove)
        XCTAssertEqual(plan.moves.first?.target,"右侧")
        plan.setManualPosition(book.id,zone:"中间")
        plan.arrange()
        XCTAssertEqual(plan.moves.first?.target,"中间")
        plan.moves[0].placed=true
        plan.reference=nil
        plan.arrange()
        XCTAssertEqual(plan.moves.first?.target,"中间")
        var other=book
        other.box.origin.x=0.1
        scan.objects.append(other)
        XCTAssertTrue(DeskReference(scan:scan,index:0).hints.isEmpty)
        scan.objects=[book];scan.scene="衣柜"
        XCTAssertTrue(DeskReference(scan:scan,index:0).hints.isEmpty)
    }

    func testHabitCannotTransferToOtherDeskOrUnverifiedDrawer() throws {
        let item=Sighting(name:"耳机",box:CGRect(x:0.7,y:0.5,width:0.1,height:0.1),score:0.88)
        let id=UUID()
        var memory=DeskMemory()
        var move=SortMove(object:item,target:"下抽屉")
        memory.remember(move,on:id)
        XCTAssertTrue(memory.entries.isEmpty)
        move.itemID=UUID();move.placed=true
        memory.remember(move,on:id)
        let copied=try JSONDecoder().decode(DeskMemory.self,from:JSONEncoder().encode(memory))
        var plan=SortingPlan(evidence:.init(scene:"书桌",style:"",objects:[item],panels:[],elapsedMS:0))
        plan.criteria.goal = .display
        plan.deskHabits=copied.entries
        plan.furnitureID=id
        plan.arrange()
        XCTAssertEqual(plan.moves[0].target,"左侧")
        plan.reviewDrawer("下抽屉",space:true)
        plan.arrange()
        XCTAssertEqual(plan.moves[0].target,"下抽屉")
        plan.moves[0].frequent=true;plan.arrange()
        XCTAssertEqual(plan.moves[0].target,"右侧")
        plan.moves[0].frequent=false;plan.furnitureID=UUID();plan.arrange()
        XCTAssertEqual(plan.moves[0].target,"左侧")
        memory.forget(id,name:"耳机")
        XCTAssertTrue(memory.on(id).isEmpty)
    }

    func testOnlyMatchingPostAndOrderedGallery() throws {
        let raw = #"<script>window.__INITIAL_STATE__={"note":{"noteDetailMap":{"abc":{"note":{"noteId":"abc","desc":"角落留空","imageList":[{"urlDefault":"https://a.xhscdn.com/z"},{"urlDefault":"https://a.xhscdn.com/b"}]}}}}}</script>"#
        let note=try XCTUnwrap(PublicNote.parse(raw,id:"abc"))
        XCTAssertEqual(note.urls.map(\.lastPathComponent),["z","b"])
        XCTAssertEqual(note.body,"角落留空")
        XCTAssertTrue(note.completeList)
        XCTAssertNil(PublicNote.parse(raw,id:"zzz"))
        XCTAssertNil(PublicNote.parse("你访问的页面不见了",id:"abc"))
    }

    @MainActor func testExtendedAlbumAndPlanRestore() throws {
        let schema=Schema([HabitatRecord.self,CaptureRecord.self,InspirationRecord.self,InventoryRecord.self])
        let container=try ModelContainer(for:schema,configurations:ModelConfiguration(isStoredInMemoryOnly:true))
        let context=ModelContext(container)
        let photo=CaptureRecord(imageData:Data([9]))
        photo.sortingData=Data([8,3])
        let gallery=InspirationRecord(title:"参考",sourceURL:"",note:"")
        gallery.images=(1...12).map { Data([UInt8($0)]) }
        context.insert(photo);context.insert(gallery);try context.save()
        let bytes=try NestBackup.export(from:context)
        let copy=try JSONDecoder().decode(NestBackup.self,from:bytes)
        XCTAssertEqual(copy.captures.first?.sorting,photo.sortingData)
        XCTAssertEqual(copy.inspirations.first?.images.count,12)
    }
}

final class OrganizingSessionTests: XCTestCase {
    func testReferenceChangesStepOrderAndPositionForTheSamePhoto() throws {
        let scan = OrganizingScan(kind: .desk, observations: [
            .init(group: .study, name: "笔记本"), .init(group: .daily, name: "钥匙")
        ], source: .service, elapsedMS: 30)
        let study = OrganizingServiceAdvice.Step(group: .study, position: .leftBack,
            action: "笔记本靠左后摆。", check: nil, reason: "中间用来写字。")
        let daily = OrganizingServiceAdvice.Step(group: .daily, position: .rightFront,
            action: "钥匙放到右前侧。", check: nil, reason: "进门后顺手放回。")
        var session = OrganizingSession(kind: .desk)
        session.setReference(.init(image: Data([1])))
        session.applyService(scan, advice: .init(steps: [study, daily], reference: "中间留白。", referenceSource: .cloud))
        let first = try XCTUnwrap(session.pending)
        XCTAssertEqual(first.position, .leftBack)
        XCTAssertEqual(session.serviceStep(for: first)?.action, "笔记本靠左后摆。")
        XCTAssertEqual(session.adaptation, "中间留白。")
        session.setReference(.init(image: Data([2])))
        XCTAssertNil(session.serviceAdvice)
        let keepBookOutside = OrganizingServiceAdvice.Step(group: .study, position: .leftFront,
            action: "笔记本放到左前侧。", check: nil, reason: "常用资料朝外。")
        session.applyService(scan, advice: .init(steps: [daily, keepBookOutside], reference: "常用物朝外。", referenceSource: .cloud))
        let next = try XCTUnwrap(session.pending)
        XCTAssertEqual(next.group, .daily)
        XCTAssertEqual(session.serviceStep(for: next)?.action, "钥匙放到右前侧。")
        XCTAssertEqual(session.stages.first { $0.group == .study }?.position, .leftFront)
        XCTAssertEqual(OrganizingSession.read(try JSONEncoder().encode(session))?.serviceAdvice, session.serviceAdvice)
    }

    func testAdviceCannotUseUnconfirmedStorageOrMoveAlreadyFinishedItems() throws {
        let scan = OrganizingScan(kind: .desk, observations: [
            .init(group: .study, name: "书本"), .init(group: .daily, name: "纸巾"), .init(group: .storage, uncertain: true)
        ], source: .service, elapsedMS: 30)
        let advice = OrganizingServiceAdvice(steps: [
            .init(group: .study, position: .shelf, action: "放到层架。", check: nil, reason: nil),
            .init(group: .daily, position: .leftFront, action: "放到左前侧。", check: nil, reason: nil),
            .init(group: .storage, position: .rightBack, action: "放到右后侧。", check: nil, reason: nil)
        ], reference: "利用层架。", referenceSource: .cloud)
        var session = OrganizingSession(kind: .desk)
        session.applyService(scan, advice: advice)
        let daily = try XCTUnwrap(session.stages.first { $0.group == .daily })
        let book = try XCTUnwrap(session.stages.first { $0.group == .study })
        XCTAssertEqual(daily.position, .leftFront)
        XCTAssertNotEqual(book.position, .shelf)
        XCTAssertNil(session.serviceStep(for: book))
        XCTAssertEqual(session.stages.last?.group, .storage)
        XCTAssertEqual(session.stages.last?.position, .stay)
        session.setStatus(.done, for: daily.id)
        session.setReserved([.leftFront, .leftBack], true)
        XCTAssertEqual(session.stages.first { $0.id == daily.id }?.position, .leftFront)
        XCTAssertNotEqual(session.stages.first { $0.id == book.id }?.position, .leftBack)
        let context = OrganizingPlanService.Context(session)
        XCTAssertEqual(context.fixed, ["日用小物": "leftFront"])
        XCTAssertEqual(context.blocked, ["leftBack", "leftFront"])
        XCTAssertTrue(context.available.isEmpty)
    }

    func testPlanParserRejectsMismatchedZonesAndIgnoresAdviceForUnseenGroups() throws {
        let response = Data(#"""
        {
          "version": 1, "status": "ready", "source": "cloud", "elapsedMs": 15,
          "items": [{"group":"学习资料","name":"书本","box":[0.1,0.1,0.3,0.3]},
                    {"group":"护肤美妆","name":"瓶子","box":[0.5,0.4,0.7,0.6],"uncertain":true}],
          "layout": [{"group":"学习资料","positionCode":"rightBack"},
                     {"group":"护肤美妆","positionCode":"stay"},
                     {"group":"衣物","positionCode":"hanging"}],
          "stages": [{"group":"学习资料","positionCode":"leftBack","action":"放到左侧。"},
                     {"group":"护肤美妆","positionCode":"stay","action":"先留在原位。"},
                     {"group":"衣物","positionCode":"hanging","action":"挂起来。"}],
          "reference": "常用物朝外。", "referenceSource": "cloud"
        }
        """#.utf8)
        let result = try OrganizingPlanService.decode(response, kind: .desk, hasReference: true)
        XCTAssertEqual(result.advice?.steps.map(\.group), [.care])
        XCTAssertEqual(result.advice?.referenceSource, .cloud)
        XCTAssertEqual(result.scan.observations.first(where: { $0.group == .care })?.uncertain, true)
        XCTAssertNil(result.scan.observations.first(where: { $0.group == .care })?.name)
        let single = try OrganizingPlanService.decode(response, kind: .desk, hasReference: false)
        XCTAssertNil(single.advice?.referenceSource)
        XCTAssertNil(single.advice?.reference)
    }

    func testScannedSizeComparesWithoutClaimingDrawerCapacity() throws {
        let original = try XCTUnwrap(OrganizingSurfaceMeasurement(id: UUID(), category: .table, width: 1.4, depth: 0.7))
        let current = try XCTUnwrap(OrganizingSurfaceMeasurement(id: UUID(), category: .table, width: 1.4, depth: 0.45))
        XCTAssertTrue(current.isSmaller(than: original))
        XCTAssertNil(OrganizingSurfaceMeasurement(id: UUID(), category: .table, width: 1, depth: .nan))
        var first = OrganizingSession(kind: .desk)
        first.setSurface(original)
        first.add(group: .daily)
        first.setStatus(.done, for: try XCTUnwrap(first.pending?.id))
        let arrangement = try XCTUnwrap(SavedArrangement.read(JSONEncoder().encode(first.reusableLayout)))
        XCTAssertEqual(arrangement.surface, original)
        var next = OrganizingSession(kind: .desk)
        next.setSurface(current)
        XCTAssertTrue(next.confirmed.isEmpty)
        XCTAssertEqual(OrganizingSession.read(try JSONEncoder().encode(next))?.surface, current)
        next.confirmKind(.drawer)
        XCTAssertNil(next.surface)
    }

    func testLiveActivityDestinationAcceptsOnlyAnExactSessionURL() throws {
        let id = UUID()
        let url = try XCTUnwrap(OrganizingActivityAttributes(captureID: id).resumeURL)
        XCTAssertEqual(OrganizingActivityAttributes.captureID(for: url), id)
        XCTAssertNil(OrganizingActivityAttributes.captureID(for: try XCTUnwrap(URL(string: url.absoluteString + "/extra"))))
        XCTAssertNil(OrganizingActivityAttributes.captureID(for: try XCTUnwrap(URL(string: url.absoluteString + "?open=settings"))))
    }

    func testUncertainGroupsWaitAndCannotReserveUsefulSpace() throws {
        var session = OrganizingSession()
        session.apply(.init(kind: .desk, observations: [
            .init(group: .drinks, uncertain: true), .init(group: .study)
        ], source: .device, elapsedMS: 5), photo: .original)
        let books = try XCTUnwrap(session.pending)
        XCTAssertEqual(books.group, .study)
        XCTAssertEqual(books.position, .leftBack)
        XCTAssertEqual(session.stages.last?.position, .stay)
        session.setStatus(.done, for: books.id)
        session.add(group: .drinks)
        XCTAssertEqual(session.pending?.position, .rightBack)
        XCTAssertEqual(session.stages.first { $0.id == books.id }?.position, .leftBack)
    }

    func testOnlyClothingInConfirmedWardrobeCanUseHangingSpace() throws {
        var session = OrganizingSession(kind: .desk)
        session.setAvailable(.hanging, true)
        XCTAssertFalse(session.confirmed.contains(.hanging))
        session.kind = .wardrobe
        session.setAvailable(.hanging, true)
        session.add(group: .daily)
        session.add(group: .clothes)
        XCTAssertFalse(session.canAssign(.hanging, to: try XCTUnwrap(session.pending)))
        XCTAssertEqual(session.stages.last?.position, .hanging)
        session.kind = .drawer
        session.arrange()
        XCTAssertFalse(session.possiblePositions.contains(.hanging))
        XCTAssertNotEqual(session.stages.last?.position, .hanging)
    }

    @MainActor func testPhotoDraftKeepsDestinationAndReferenceBeforeAnalysis() throws {
        let schema = Schema([HabitatRecord.self, CaptureRecord.self, InspirationRecord.self, InventoryRecord.self])
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let home = HabitatRecord(name: "我的家", template: QuickHomeRecipe().makeTemplate())
        let location = try XCTUnwrap(OrganizingTarget.choices(in: [home]).first)
        let reference = InspirationRecord(title: "同类集中", sourceURL: "")
        _ = try CaptureRecord.insertPhoto(Data([1, 2, 3]), in: container.mainContext, target: location, reference: reference)
        let reopened = ModelContext(container)
        let photo = try XCTUnwrap(reopened.fetch(FetchDescriptor<CaptureRecord>()).first)
        let draft = try XCTUnwrap(OrganizingSession.read(photo.sortingData))
        XCTAssertFalse(draft.analyzed)
        XCTAssertTrue(draft.isActive)
        XCTAssertEqual(draft.target, location)
        XCTAssertEqual(draft.reference?.collectionID, reference.id)
        XCTAssertEqual(photo.imageData, Data([1, 2, 3]))
    }

    func testReuseProtectsSavedPositionBeforeAssigningNewGroupsAndExplainsChanges() throws {
        let collection = InspirationRecord(title: "我的书桌", sourceURL: "")
        let layout = SavedArrangement(kind: .desk, placements: [
            .init(group: .daily, position: .drawer),
            .init(group: .care, position: .leftBack),
            .init(group: .storage, position: .tray)
        ])
        collection.arrangementData = try JSONEncoder().encode(layout)
        var next = OrganizingSession(kind: .desk, kindConfirmed: true, reference: .init(collection: collection))
        next.add(group: .study)
        next.add(group: .care)
        next.add(group: .daily)
        XCTAssertEqual(next.stages.first { $0.group == .care }?.position, .leftBack)
        XCTAssertNotEqual(next.stages.first { $0.group == .study }?.position, .leftBack)
        XCTAssertTrue(next.adaptation?.contains("抽屉还没确认有空位") == true)
        XCTAssertTrue(next.adaptation?.contains("护肤美妆继续放在左后侧") == true)
        XCTAssertEqual(next.placementAdaptations.map(\.reason), [.unavailable, .reused, .missing])
        next.setAvailable(.drawer, true)
        XCTAssertEqual(next.stages.first { $0.group == .daily }?.position, .drawer)
        let study = try XCTUnwrap(next.stages.first { $0.group == .study })
        next.setPosition(.leftBack, for: study.id)
        XCTAssertEqual(next.stages.first { $0.group == .study }?.position, .leftBack)
        XCTAssertNotEqual(next.stages.first { $0.group == .care }?.position, .leftBack)
        next.setStatus(.done, for: study.id)
        next.setAvailable(.leftBack, false)
        XCTAssertEqual(next.stages.first { $0.group == .study }?.position, .leftBack)
        XCTAssertFalse(next.stages.contains { $0.group == .storage })
    }

    func testUncertainEvidenceDoesNotClaimTheLayoutWasApplied() throws {
        let collection = InspirationRecord(title: "杯壶", sourceURL: "")
        let layout = SavedArrangement(kind: .desk, placements: [.init(group: .drinks, position: .leftBack)])
        collection.arrangementData = try JSONEncoder().encode(layout)
        var next = OrganizingSession(reference: .init(collection: collection))
        next.apply(.init(kind: .desk, observations: [.init(group: .drinks, uncertain: true)], source: .device, elapsedMS: 10), photo: .original)
        XCTAssertFalse(next.adaptation?.contains("沿用你的摆法") == true)
        next.add(group: .drinks)
        XCTAssertEqual(next.placementAdaptations.first?.reason, .reused)
        next.apply(.init(kind: .shelf, observations: [.init(group: .study)], source: .localService, elapsedMS: 22), photo: .original)
        XCTAssertEqual(next.placementAdaptations.first?.reason, .differentKind)
    }

    func testConflictingContainerDetectionsRequireAssistedConfirmation() throws {
        let samples: [OrganizingObservation] = [
            .init(group: .drinks, name: "杯子", box: CGRect(x: 0.4, y: 0.6, width: 0.1, height: 0.1)),
            .init(group: .drinks, name: "杯子", box: CGRect(x: 0.7, y: 0.5, width: 0.2, height: 0.2)),
            .init(group: .study, box: CGRect(x: 0, y: 0, width: 0.5, height: 0.5), uncertain: true),
            .init(group: .study, name: "书本", box: CGRect(x: 0.2, y: 0.2, width: 0.1, height: 0.1))
        ]
        var session = OrganizingSession(kind: .desk, kindConfirmed: true)
        session.apply(.init(kind: .desk, observations: OrganizingScan.reviewable(samples),
                            source: .localService, elapsedMS: 20), photo: .original)
        let drink = try XCTUnwrap(session.stages.first { $0.group == .drinks })
        let book = try XCTUnwrap(session.stages.first { $0.group == .study })
        XCTAssertTrue(drink.needsReview)
        XCTAssertTrue(drink.observations.allSatisfy { $0.name == nil })
        XCTAssertFalse(book.needsReview)
        XCTAssertEqual(book.observations.count, 1)
        session.replaceGroup(for: drink.id, with: .daily, title: "我的笔筒")
        session.apply(.init(kind: .desk, observations: OrganizingScan.reviewable(samples),
                            source: .localService, elapsedMS: 20), photo: .original)
        let corrected = try XCTUnwrap(session.stages.first { $0.group == .daily })
        XCTAssertFalse(corrected.needsReview)
        XCTAssertFalse(session.stages.contains { $0.group == .drinks })
        session.setStatus(.done, for: corrected.id)
        let restored = try JSONDecoder().decode(SavedArrangement.self, from: JSONEncoder().encode(session.reusableLayout))
        XCTAssertEqual(restored.placements.first?.title, "我的笔筒")
    }

    func testLegacySavedArrangementWithoutCustomNamesLoads() throws {
        let previous = Data(#"{"kind":"桌面","placements":[{"group":"日用小物","position":"保留原位"}]}"#.utf8)
        let layout = try XCTUnwrap(SavedArrangement.read(previous))
        XCTAssertEqual(layout.placements.first?.title, "日用小物")
    }

    func testSavedDrawerPlacementRequiresRoomInNewSpace() throws {
        var origin = OrganizingSession(kind: .desk, kindConfirmed: true)
        origin.add(group: .daily)
        let stage = try XCTUnwrap(origin.pending)
        origin.setAvailable(.drawer, true)
        origin.setPosition(.drawer, for: stage.id)
        origin.setStatus(.done, for: stage.id)
        XCTAssertEqual(origin.reusableLayout.placements.first?.position, .drawer)

        let collection = InspirationRecord(title: "自己的小物摆法", sourceURL: "")
        collection.arrangementData = try JSONEncoder().encode(origin.reusableLayout)
        var next = OrganizingSession(kind: .desk, kindConfirmed: true, reference: .init(collection: collection))
        next.add(group: .daily)
        XCTAssertNotEqual(next.pending?.position, .drawer)
        next.setAvailable(.drawer, true)
        XCTAssertEqual(next.pending?.position, .drawer)
        next.setAvailable(.drawer, false)
        XCTAssertNotEqual(next.pending?.position, .drawer)
    }

    func testReassigningSpaceRequiresFreshStorageAndPreservesCompletedGroups() throws {
        let home = UUID(), room = UUID()
        let a = OrganizingTarget(homeID: home, roomID: room, furnitureID: UUID(), title: "桌 A", kind: .desk)
        let b = OrganizingTarget(homeID: home, roomID: room, furnitureID: UUID(), title: "桌 B", kind: .desk)
        var session = OrganizingSession(target: a, kind: .desk, kindConfirmed: true)
        session.add(group: .study)
        let study = try XCTUnwrap(session.pending)
        session.setStatus(.done, for: study.id)
        session.add(group: .daily)
        session.setAvailable(.drawer, true)
        XCTAssertEqual(session.pending?.position, .drawer)
        session.assignTarget(b)
        XCTAssertFalse(session.confirmed.contains(.drawer))
        XCTAssertNotEqual(session.pending?.position, .drawer)
        XCTAssertEqual(session.stages.first { $0.id == study.id }?.position, study.position)
        XCTAssertEqual(session.completed, 1)
    }

    func testSupplementAndReferenceDoNotMoveCompletedGroup() throws {
        let original: [OrganizingObservation] = [
            .init(group: .equipment, name: "显示屏", box: CGRect(x: 0.54, y: 0.1, width: 0.37, height: 0.28), keepsInPlace: true),
            .init(group: .study, uncertain: true)
        ]
        var session = OrganizingSession()
        session.apply(.init(kind: .desk, observations: original, source: .device, elapsedMS: 40), photo: .original)
        let fixed = try XCTUnwrap(session.pending)
        XCTAssertEqual(fixed.position, .stay)
        session.setStatus(.done, for: fixed.id)
        let study = try XCTUnwrap(session.pending)
        session.setStatus(.later, for: study.id)
        var restored = try XCTUnwrap(OrganizingSession.read(JSONEncoder().encode(session)))
        XCTAssertEqual(restored.completed, 1)
        XCTAssertEqual(restored.deferred, 1)
        restored.resumeDeferred()
        restored.apply(.init(kind: .shelf, observations: [.init(group: .study, name: "书本", photo: .supplement)],
                             source: .device, elapsedMS: 5), photo: .supplement)
        XCTAssertEqual(restored.pending?.id, study.id)
        XCTAssertEqual(restored.pending?.needsReview, false)
        XCTAssertEqual(restored.stages.first?.id, fixed.id)
        XCTAssertEqual(restored.stages.first?.status, .done)
        XCTAssertEqual(restored.stages.first?.position, .stay)
    }

    @MainActor func testBackupKeepsCompletedLayoutAndSpace() throws {
        let schema = Schema([HabitatRecord.self, CaptureRecord.self, InspirationRecord.self, InventoryRecord.self])
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        let home = HabitatRecord(name: "测试空间", template: QuickHomeRecipe().makeTemplate())
        let destination = try XCTUnwrap(OrganizingTarget.choices(in: [home]).first)
        var session = OrganizingSession(target: destination)
        session.add(group: .study)
        session.setStatus(.done, for: try XCTUnwrap(session.pending).id)
        let photo = CaptureRecord(imageData: Data([9]))
        photo.sortingData = try JSONEncoder().encode(session)
        let favorite = InspirationRecord(title: "我摆好的桌子", sourceURL: "")
        favorite.arrangementData = try JSONEncoder().encode(session.reusableLayout)
        context.insert(home)
        context.insert(photo)
        context.insert(favorite)
        try context.save()
        let archive = try JSONDecoder().decode(NestBackup.self, from: NestBackup.export(from: context))
        XCTAssertEqual(OrganizingSession.read(archive.captures.first?.sorting)?.target?.id, destination.id)
        XCTAssertEqual(archive.inspirations.first?.arrangement.flatMap(SavedArrangement.read), session.reusableLayout)
    }
}

final class OrganizingMetricTests: XCTestCase {
    func testMetricOmitsPrivateDataAndSkipsUnchangedProgress() throws {
        let empty = OrganizingSession(kind: .desk)
        var draft = empty
        draft.add(group: .study, title: "私人资料")
        let plan = try XCTUnwrap(OrganizingMetric(before: empty, after: draft))
        XCTAssertEqual(plan.kind, "plan")
        let fields = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(plan)) as? [String:Any])
        XCTAssertEqual(Set(fields.keys), ["id","kind","groups","completed","reference"])
        XCTAssertNil(OrganizingMetric(before: draft, after: draft))
        var done = draft
        done.setStatus(.done, for: try XCTUnwrap(draft.pending).id)
        XCTAssertEqual(OrganizingMetric(before: draft, after: done)?.kind, "finish")
    }
}

extension OrganizingSessionTests {
    func testDistinctHouseholdTasksPersist() throws {
        var session = OrganizingSession(kind: .desk)
        for group in [OrganizingGroup.plants, .sorting, .bin, .storage] { session.add(group: group) }
        let restored = try XCTUnwrap(OrganizingSession.read(JSONEncoder().encode(session)))
        XCTAssertEqual(restored.stages.count, 4)
        for stage in restored.stages where stage.group != .storage {
            XCTAssertEqual(stage.position, .stay)
            XCTAssertFalse(stage.instruction(in: .desk).isEmpty)
        }
    }
}

final class ArrangementContinuityTests: XCTestCase {
    func testManualRecoverySurvivesPauseAndTransfersOnlyConfirmedPlacements() throws {
        var draft = OrganizingSession(kind: .desk, kindConfirmed: true)
        draft.add(group: .study, title: "本周讲义")
        draft.add(group: .daily)
        let study = try XCTUnwrap(draft.stages.first { $0.group == .study })
        draft.setPosition(.rightBack, for: study.id)
        draft.setStatus(.done, for: study.id)
        let remaining = try XCTUnwrap(draft.pending)
        draft.setStatus(.later, for: remaining.id)
        XCTAssertFalse(draft.isFinished)
        var resumed = try XCTUnwrap(OrganizingSession.read(JSONEncoder().encode(draft)))
        XCTAssertEqual(resumed.completed, 1)
        XCTAssertEqual(resumed.deferred, 1)
        resumed.resumeDeferred()
        XCTAssertEqual(resumed.pending?.id, remaining.id)
        resumed.setStatus(.done, for: remaining.id)
        XCTAssertTrue(resumed.isFinished)
        let saved = InspirationRecord(title: "书桌", sourceURL: "")
        saved.arrangementData = try JSONEncoder().encode(resumed.reusableLayout)
        var other = OrganizingSession(kind: .desk, kindConfirmed: true, reference: .init(collection: saved))
        other.add(group: .study)
        XCTAssertEqual(other.stages.count, 1)
        XCTAssertEqual(other.pending?.position, .rightBack)
        XCTAssertEqual(other.completed, 0)
        other.setAvailable(.rightBack, false)
        XCTAssertNotEqual(other.pending?.position, .rightBack)
        XCTAssertEqual(saved.savedArrangement?.placements.first { $0.group == .study }?.position, .rightBack)
    }
}

final class PlanRevisionTests: XCTestCase {
    func testRevisionSupersedesSummaryEvenWhenOtherAdviceSurvives() throws {
        var draft = OrganizingSession(kind: .desk)
        draft.setReference(.init(image: Data([1])))
        let scan = OrganizingScan(kind: .desk, observations: [
            .init(group: .study, name: "书"), .init(group: .daily, name: "钥匙")
        ], source: .service, elapsedMS: 12)
        let advice = OrganizingServiceAdvice(steps: [
            .init(group: .study, position: .leftBack, action: "书放左后侧", check: nil, reason: "腾空前排"),
            .init(group: .daily, position: .rightBack, action: "钥匙放右后侧", check: nil, reason: "集中")
        ], reference: "前排留空", referenceSource: .cloud)
        draft.applyService(scan, advice: advice)
        XCTAssertEqual(draft.adaptation, "前排留空")
        _ = draft.revisePlan("书放近一点")
        draft.applyService(scan, advice: advice)
        let resumed = try XCTUnwrap(OrganizingSession.read(JSONEncoder().encode(draft)))
        let books = try XCTUnwrap(resumed.stages.first { $0.group == .study })
        XCTAssertEqual(books.position, .rightFront)
        XCTAssertNil(resumed.serviceStep(for: books))
        XCTAssertNotNil(resumed.serviceStep(for: try XCTUnwrap(resumed.stages.first { $0.group == .daily })))
        XCTAssertTrue(try XCTUnwrap(resumed.adaptation).contains(books.position.shortName))
        XCTAssertFalse(try XCTUnwrap(resumed.adaptation).contains("前排留空"))
    }

    func testExplicitPlacementsWinOverGeneralRequests() throws {
        var draft = OrganizingSession(kind: .desk)
        draft.add(group: .study)
        draft.add(group: .equipment)
        let study = try XCTUnwrap(draft.stages.first { $0.group == .study })
        let device = try XCTUnwrap(draft.stages.first { $0.group == .equipment })
        draft.setPosition(.leftBack, for: study.id)
        draft.setPosition(.rightBack, for: device.id)
        _ = draft.revisePlan("左边留空，书放近一点，电脑别动")
        XCTAssertEqual(draft.stages.first { $0.id == study.id }?.position, .leftBack)
        XCTAssertEqual(draft.stages.first { $0.id == device.id }?.position, .rightBack)
    }

    func testCombinedRequestAndRestore() throws {
        var draft = OrganizingSession(kind: .desk)
        for group in [OrganizingGroup.study, .equipment, .daily] { draft.add(group: group) }
        _ = draft.revisePlan("书每天都用，左边不方便拿，电脑别动")
        let saved = try XCTUnwrap(OrganizingSession.read(JSONEncoder().encode(draft)))
        XCTAssertEqual(saved.stages.first { $0.group == .study }?.position, .rightFront)
        XCTAssertEqual(saved.stages.first { $0.group == .equipment }?.position, .stay)
        XCTAssertFalse(saved.stages.contains { [.leftBack, .leftFront].contains($0.position) })
    }

    func testBlockedFrontAndUnknownInput() throws {
        var draft = OrganizingSession(kind: .desk)
        draft.add(group: .study)
        draft.setReserved([.leftFront,.rightFront], true)
        let original = draft
        XCTAssertTrue(draft.revisePlan("书放近一点").contains("没有可用位置"))
        XCTAssertTrue(draft.revisePlan("不要把书放近一点").contains("没能识别"))
        XCTAssertEqual(original, draft)
    }

    func testCompletedPlacementSurvivesNewConstraint() throws {
        var draft = OrganizingSession(kind: .desk)
        draft.add(group: .study)
        let id = try XCTUnwrap(draft.pending).id
        draft.setPosition(.leftFront, for: id)
        draft.setStatus(.done, for: id)
        draft.add(group: .care)
        _ = draft.revisePlan("左边留空，书每天都用")
        XCTAssertEqual(draft.completed, 1)
        XCTAssertEqual(draft.stages.first { $0.id == id }?.position, .leftFront)
        XCTAssertFalse([OrganizingPosition.leftBack, .leftFront].contains(try XCTUnwrap(draft.pending).position))
    }
}

extension PlanRevisionTests {
    func testUndoCannotReplaceLaterWork() throws {
        var before = OrganizingSession(kind: .desk)
        before.add(group: .daily)
        before.add(group: .study)
        let first = try XCTUnwrap(before.pending)
        before.setStatus(.done, for: first.id)
        var draft = before
        _ = draft.revisePlan("左边留空")
        let undo = PlanRevisionUndo(before: before, applied: draft)
        XCTAssertEqual(undo.previous(ifUnchanged: draft), before)
        let pending = try XCTUnwrap(draft.pending)
        draft.setStatus(.done, for: pending.id)
        XCTAssertNil(undo.previous(ifUnchanged: draft))
        XCTAssertEqual(draft.completed, 2)
    }
}

extension PlanRevisionTests {
    func testOneGroupAfterPlacementChangesSurvivesResume() throws {
        var plan = OrganizingSession(kind: .desk)
        for group in [OrganizingGroup.study, .daily, .care, .equipment] { plan.add(group: group) }
        let done = try XCTUnwrap(plan.pending)
        plan.setStatus(.done, for: done.id)
        _ = plan.revisePlan("今天只整理一组，右边留空")
        let active = try XCTUnwrap(plan.pending)
        plan.setStatus(.done, for: active.id)
        let restored = try XCTUnwrap(OrganizingSession.read(JSONEncoder().encode(plan)))
        XCTAssertEqual(restored.completed, 2)
        XCTAssertEqual(restored.deferred, 2)
        XCTAssertNil(restored.pending)
        XCTAssertFalse(restored.isFinished)
    }

    func testNoPurchaseKeepsExistingBoxButUnavailableBoxIsRemoved() throws {
        var plan = OrganizingSession(kind: .desk)
        plan.setAvailable(.tray, true)
        plan.add(group: .daily)
        XCTAssertEqual(plan.pending?.position, .tray)
        _ = plan.revisePlan("不买收纳盒")
        XCTAssertEqual(plan.pending?.position, .tray)
        _ = plan.revisePlan("没有收纳盒")
        XCTAssertFalse(plan.possiblePositions.contains(.tray))
        XCTAssertNotEqual(plan.pending?.position, .tray)
    }
}

extension PlanRevisionTests {
    func testReviewBeforeStationaryDevicesAndRearrangeOnConfirmation() throws {
        var plan = OrganizingSession(kind: .desk)
        plan.apply(.init(kind: .desk, observations: [
            .init(group: .equipment, name: "笔记本电脑", keepsInPlace: true),
            .init(group: .storage, name: nil, uncertain: true),
            .init(group: .drinks, name: nil, uncertain: true)
        ], source: .localService, elapsedMS: 1), photo: .original)
        XCTAssertTrue(try XCTUnwrap(plan.pending).needsReview)
        plan.add(group: .storage)
        XCTAssertEqual(plan.pending?.group, .storage)
        XCTAssertNotEqual(plan.pending?.position, .stay)
        let saved = try XCTUnwrap(OrganizingSession.read(JSONEncoder().encode(plan)))
        XCTAssertEqual(saved.pending?.id, plan.pending?.id)
        XCTAssertEqual(saved.stages.first { $0.group == .equipment }?.position, .stay)
    }

    func testReviewPromptSurvivesDecodingButNotGroupChanges() throws {
        let data = Data("""
        {"version":1,"status":"ready","source":"local","elapsedMs":638,
         "items":[{"group":"数码设备","name":"笔记本电脑","box":[0.03,0.2,0.42,0.51]},
                  {"group":"杯壶餐具","name":"水瓶","box":[0.59,0.41,0.64,0.51],"uncertain":true},
                  {"group":"收纳工具","box":[0,0,0.53,0.36],"uncertain":true}],
         "layout":[{"group":"数码设备","positionCode":"stay"},{"group":"杯壶餐具","positionCode":"stay"},
                   {"group":"收纳工具","positionCode":"stay"}],
         "stages":[{"group":"数码设备","positionCode":"stay"},{"group":"杯壶餐具","positionCode":"stay"},
                   {"group":"收纳工具","positionCode":"stay"}],
         "referenceSource":"local","reference":"参考图的摆法是集中展示。先确认照片里是否有杯壶餐具，再决定放哪。"}
        """.utf8)
        let result = try OrganizingPlanService.decode(data, kind: .desk, hasReference: true)
        var session = OrganizingSession(kind: .desk)
        session.setReference(.init(image: Data([1])))
        session.applyService(result.scan, advice: result.advice)
        let restored = try XCTUnwrap(OrganizingSession.read(JSONEncoder().encode(session)))
        let drinks = try XCTUnwrap(restored.stages.first { $0.group == .drinks })
        XCTAssertTrue(drinks.needsReview)
        XCTAssertNil(restored.serviceStep(for: drinks))
        XCTAssertEqual(restored.adaptation, "参考图的摆法是集中展示。先确认照片里是否有杯壶餐具，再决定放哪。")
        var corrected = restored
        corrected.replaceGroup(for: drinks.id, with: .study, title: "笔记本")
        XCTAssertFalse(try XCTUnwrap(corrected.adaptation).contains("杯壶餐具"))
        var removed = restored
        removed.remove(drinks.id)
        XCTAssertFalse(try XCTUnwrap(removed.adaptation).contains("杯壶餐具"))
        var confirmed = restored
        confirmed.add(group: .drinks)
        XCTAssertFalse(try XCTUnwrap(confirmed.adaptation).contains("先确认照片里是否有杯壶餐具"))
    }

    func testMixedAndUnreadableReferenceSources() throws {
        for source in ["cloud", "local"] {
            for reference in ["cloud", "local", "unreadable", "unknown"] {
                let data = Data("""
                {"version":1,"status":"ready","source":"\(source)","elapsedMs":3,
                 "items":[{"name":"书","group":"学习资料","box":[0.1,0.2,0.3,0.5]}],
                 "referenceSource":"\(reference)","reference":"常用物朝外"}
                """.utf8)
                let result = try OrganizingPlanService.decode(data, kind: .desk, hasReference: true)
                var session = OrganizingSession(kind: .desk)
                session.applyService(result.scan, advice: result.advice)
                let saved = try XCTUnwrap(OrganizingSession.read(JSONEncoder().encode(session)))
                let detail = try XCTUnwrap(saved.serviceDescription)
                if ["cloud", "local"].contains(reference) {
                    XCTAssertTrue(saved.usedImageReference)
                    if source != reference {
                        XCTAssertTrue(detail.contains("在线服务") && detail.contains("本地识别服务"))
                    }
                } else {
                    XCTAssertFalse(saved.usedImageReference)
                    XCTAssertNil(saved.serviceAdvice?.reference)
                    XCTAssertTrue(detail.contains("未读清"))
                }
            }
        }
    }

    func testCorrectedSceneSurvivesRetryAndReload() throws {
        var plan = OrganizingSession(kind: .corner)
        plan.add(group: .study)
        plan.confirmKind(.desk)
        let originalID = try XCTUnwrap(plan.stages.first?.id)
        plan.applyService(.init(kind: .wardrobe, observations: [.init(group: .daily, name: "钥匙")],
            source: .service, elapsedMS: 3), advice: nil)
        let restored = try XCTUnwrap(OrganizingSession.read(JSONEncoder().encode(plan)))
        XCTAssertEqual(restored.kind, .desk)
        XCTAssertTrue(restored.kindConfirmed)
        XCTAssertTrue(restored.stages.contains { $0.id == originalID })
        XCTAssertTrue(restored.quickAddGroups.contains(.drinks))
        XCTAssertFalse(restored.quickAddGroups.contains(.clothes))
    }

    func testManualChoicesSurviveRestoreAndExcludeExistingGroups() throws {
        var plan = OrganizingSession(kind: .desk)
        XCTAssertEqual(plan.quickAddGroups.first, .study)
        plan.add(group: .study)
        XCTAssertTrue(plan.isBuildingManually)
        XCTAssertFalse(plan.quickAddGroups.contains(.study))
        plan.add(group: .equipment)
        let saved = try XCTUnwrap(OrganizingSession.read(JSONEncoder().encode(plan)))
        XCTAssertTrue(saved.isBuildingManually)
        XCTAssertEqual(saved.stages.count, 2)
        XCTAssertFalse(saved.quickAddGroups.contains(.equipment))
        XCTAssertEqual(OrganizingSession(kind: .wardrobe).quickAddGroups.first, .clothes)
    }

    func testServiceRetryKeepsDeferredGroupMissingFromNewScan() throws {
        var plan = OrganizingSession(kind: .desk)
        plan.apply(.init(kind: .desk, observations: [.init(group: .study, name: "书"),
            .init(group: .daily, name: "钥匙")], source: .service, elapsedMS: 5), photo: .original)
        let id = try XCTUnwrap(plan.stages.first { $0.group == .study }).id
        plan.setStatus(.later, for: id)
        let before = plan
        plan.applyService(.init(kind: .desk, observations: [], source: .service, elapsedMS: 9), advice: nil)
        XCTAssertEqual(plan, before)
        plan.applyService(.init(kind: .desk, observations: [.init(group: .daily, name: "钥匙")],
            source: .service, elapsedMS: 10), advice: nil)
        XCTAssertEqual(plan.deferred, 1)
        XCTAssertEqual(plan.stages.first { $0.id == id }?.observations.first?.name, "书")
        plan.resumeDeferred()
        XCTAssertEqual(plan.stages.first { $0.id == id }?.status, .pending)
    }
}

extension OrganizingSessionTests {
    func testStructureAndShelfStayWithCorrectFurniture() throws {
        let summary = RoomStructureSummary(walls: 4, doors: 1, windows: 2, openings: 0, tables: 1, storage: 2)
        let desk = try XCTUnwrap(OrganizingSurfaceMeasurement(id: UUID(), category: .table, width: 1.2, depth: 0.6, height: 0.76, room: summary))
        var session = OrganizingSession(kind: .desk)
        session.setSurface(desk)
        XCTAssertFalse(session.confirmed.contains(.shelf))
        XCTAssertNil(VerifiedShelf(levels: 2, columns: 3, level: 3, column: 2))
        let slot = try XCTUnwrap(VerifiedShelf(levels: 2, columns: 3, level: 2, column: 3))
        session.confirmSlot(slot)
        XCTAssertTrue(session.confirmed.contains(.shelf))
        let restored = try XCTUnwrap(OrganizingSession.read(JSONEncoder().encode(session)))
        XCTAssertEqual(restored.surface?.room, summary)
        XCTAssertEqual(restored.shelfSlot, slot)
        XCTAssertEqual(restored.reusableLayout.shelfSlot, slot)
        session.setAvailable(.shelf, false)
        XCTAssertNil(session.shelfSlot)
        session.confirmSlot(slot)
        session.setSurface(nil)
        XCTAssertNil(session.shelfSlot)
        XCTAssertFalse(session.confirmed.contains(.shelf))
        session.confirmKind(.drawer)
        session.confirmSlot(slot)
        XCTAssertNil(session.shelfSlot)
    }
}
