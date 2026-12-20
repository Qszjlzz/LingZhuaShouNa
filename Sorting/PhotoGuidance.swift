import Foundation
import CoreGraphics

/// Coordinates refer to the oriented original image, never the device's screen.
struct PhotoMark: Identifiable, Equatable {
    var id: UUID
    var number: Int
    var box: CGRect
    var name: String
    var destination: CGPoint?
    var done = false
}

enum PhotoMove: Equatable {
    case suggested
    case stay
    case point(CGPoint)
    case storage(OrganizingPosition)
}

extension OrganizingStage {
    var photograph: OrganizingObservation? {
        guard observations.count == 1, let item = observations.first, item.localized == true,
              item.photo != .manual, item.box != nil else { return nil }
        return item
    }

    var photoChoice: PhotoMove {
        guard manualPosition else { return .suggested }
        if let destination { return .point(destination) }
        return position.needsConfirmation ? .storage(position) : .stay
    }

    var wantsPlacement: Bool {
        guard let item = photograph, !needsReview, !manualPosition, !item.keepsInPlace, position == .stay else { return false }
        return ![.bin, .sorting, .plants].contains(group) && !["鼠标", "时钟"].contains(title)
    }

    var placementLine: String {
        if wantsPlacement { return status == .done ? "已自行摆好" : "请选一个空位" }
        if needsReview { return "先确认物品" }
        if position == .shelf { return "放到层架上" }
        if position == .hanging { return "挂到挂衣区" }
        if position.needsConfirmation { return "放进" + position.shortName }
        guard let destination else { return "留在原处" }
        return "移到" + PhotoLayout.zone(destination).shortName
    }

    func reason(avoiding freeArea: CGRect?, scene: String? = nil, preference: OrganizingPreference? = nil) -> String {
        guard let item = photograph, let box = item.box else { return "" }
        let location = PhotoLayout.location(.init(x: box.midX, y: box.midY))
        if needsReview {
            if scene == "厨房台面", group == .drinks {
                return "看一下\(location)圈里的餐具。待洗的先放到水槽旁，洗净的先沥干，给备餐留出地方。"
            }
            if scene == "洗手台", group == .drinks {
                return "核对\(location)的瓶罐。洗护用品可以改成对应名称，放到不容易溅水的一边。"
            }
            if ["杯子", "花瓶", "瓶子"].contains(title) { return "\(location)的容器也可能是笔筒。先核对名称，再决定放哪儿。" }
            return "核对\(location)圈内的物品，认错了可以改名或移除。"
        }
        if position == .stay {
            if manualPosition { return "按你选的位置保留，确认拿取旁边的物品时不会碰到它。" }
            if let freeArea, item.photo == .original, freeArea.intersects(box), !manualPosition {
                if item.keepsInPlace { return "它占到了你想留空的范围。先确认能不能移动设备，再调整留空范围或手选去处。" }
                return "它在你想留空的范围内。请在「调整标记」中选好去处，或者先把它放到这块区域外。"
            }
            if item.keepsInPlace { return "这件设备留在原处，理顺旁边的线，留足操作和散热空间。" }
            if title == "鼠标" { return "留在惯用手一侧，滑动时检查会不会碰到杯子或纸张。" }
            if title == "时钟" { return "能看清时间、拿东西时不挡手，就可以留在原处。" }
            if group == .plants { return "留在光照合适的地方，检查底下有没有积水，和电源分开。" }
            if scene == "厨房台面", group == .drinks {
                return "先把待洗的放到水槽旁，洗净的沥干后放回常用的位置，给备餐留出地方。"
            }
            if scene == "洗手台", group == .drinks || group == .care {
                return "把瓶罐直立放在干燥的一侧，常用的放前排，留出洗手的位置。"
            }
            if title == "线缆" { return "沿设备后侧理顺线缆，给插头留一点余量，避开杯子和经常开合的抽屉。" }
            if title == "手机" { return "把手机移到手边的平稳处，避开水杯和桌沿。点「指定去处」可以在图上记下位置。" }
            if group == .drinks { return "照片里没有看清稳妥的空位。先把它放到平稳、远离电源和纸张的地方，腾出手边的位置。" }
            if group == .study { return "先把散放的纸张和书叠齐，常用的放上面。看好空位后，点「指定去处」。" }
            if group == .bin { return "检查是否挡住走动或拉椅子的路线。" }
            if group == .sorting { return "逐张核对票据和笔记，拿不准的先保留。" }
            return "照片里没有看清足够的空位。点「指定去处」选一块能放下的地方，也可以保留原位。"
        }
        if title == "线缆", destination != nil { return "沿设备后侧理顺线缆，给插头留一点余量，再把松散的部分拢到选定的位置。" }
        if let freeArea, freeArea.intersects(box) { return "\(location)的\(title)占了你要留空的地方，先腾出这块区域。" }
        if group == .drinks { return "杯壶和纸张、电源分开放，伸手时不容易碰倒。" }
        if preference == .grouped && position == .tray {
            return "用你确认过的收纳盒，把同类小物放在一起，常用的放在上面。"
        }
        if preference == .clear, let destination, !(0.34...0.66).contains(destination.x) {
            return "按参考图把中间留空。把\(location)的\(title)往边上挪，试试中间能否摊开一本书。"
        }
        if preference == .visible && (position == .leftFront || position == .rightFront) {
            return "按你选的「常用物朝外」，把它放在手边，看看拿取时会不会碰到旁边的物品。"
        }
        if title == "手机" {
            return "把手机从\(location)移开，给手腕和纸笔留出空间。试一下坐着能不能顺手拿到。"
        }
        if preference == .shelf && position == .shelf { return "借用参考图的分层摆法，放在已经确认有空位的层架上，常用的靠前。" }
        if box.midX > 0.32 && box.midX < 0.68 && box.midY > 0.4 {
            return "\(title)占着中间的操作区，挪开后这里能空出来。"
        }
        switch group {
        case .study: return "把散放的书和纸集中到一侧，常用的放在上面。"
        case .equipment: return "把小设备放到伸手够得着的地方，留出走线空间。"
        case .clothes: return "按穿着频率归放，常穿的放外面。"
        case .care: return "让瓶罐站稳，常用的放前排。"
        case .storage: return "开口朝外，前面留出拿取的空间。"
        case .plants: return "选光照合适、远离插座的位置，检查托盘是否平稳。"
        default: return "让\(location)的\(title)有个固定位置，方便下次拿取。"
        }
    }

    /// One concrete action for the visible step. Keep the longer reasoning behind “检查摆法”.
    func actionHint(scene: String?) -> String {
        if needsReview { return "对照下方的局部图，认错了可以改名或移除。" }
        if position == .stay && manualPosition { return "试着拿取旁边的物品，确认不会碰到它。" }
        if photograph?.keepsInPlace == true { return "理顺旁边的线，留出操作和散热的空间。" }
        if title == "手机" { return "放在伸手就能拿到的地方，离水杯和桌沿远一点。" }
        if title == "线缆" { return "沿设备后侧理顺，给插头留一点余量。" }
        if title == "鼠标" { return "左右滑动一下，给手腕留出活动的空间。" }
        if title == "时钟" { return "坐下来看看，确保能看清时间。" }
        if scene == "厨房台面" && group == .drinks { return "待洗的先放水槽旁，洗好的沥干再收。" }
        if scene == "洗手台" && (group == .drinks || group == .care) { return "擦干瓶底，放在不容易溅水的一侧。" }
        switch group {
        case .equipment: return "给电线留点余量，别挡住设备的散热口。"
        case .study: return title == "笔" ? "把常用的笔放在顺手的一侧。" : "把散开的书和纸叠齐，常用的放在上面。"
        case .drinks: return "找一块平稳的地方，和电源、纸张分开放。"
        case .care: return "瓶罐直立摆放，常用的放在前排。"
        case .clothes: return position == .hanging ? "把常穿的衣服挂在容易拿到的一侧。" : "把同类衣物放在一起，常穿的放在外面。"
        case .plants: return "检查托盘有没有积水，别让水流到插座旁。"
        case .bin: return "拉开椅子，看看脚边有没有被挡住。"
        case .sorting: return "逐张检查票据和笔记，拿不准的先留着。"
        case .storage: return "把开口朝向自己，留出伸手拿东西的位置。"
        case .daily, .other: return wantsPlacement ? "找一个方便拿取的空位，点「指定去处」记下来。" : "放好后试着拿一次，别挡住旁边的物品。"
        }
    }

    func photoInstruction(showingMarks: Bool) -> String {
        if needsReview { return showingMarks ? "圈里是\(title)吗？" : "这是\(title)吗？" }
        if wantsPlacement { return "给\(title)选个位置" }
        if position == .stay { return "\(title)留在原处" }
        if position == .hanging { return "把\(title)挂到挂衣区" }
        if position == .shelf { return "把\(title)放到确认好的层架上" }
        if position.needsConfirmation { return "把\(title)放进\(position.shortName)" }
        if showingMarks, let box = photograph?.box, let destination {
            return "把\(title)" + PhotoLayout.direction(from: box, to: destination)
        }
        return "把\(title)" + placementLine
    }
}

enum PhotoLayout {
    static let bounds = CGRect(x: 0, y: 0, width: 1, height: 1)

    static func location(_ point: CGPoint) -> String {
        let x = point.x < 0.36 ? -1 : point.x > 0.64 ? 1 : 0
        let y = point.y < 0.35 ? -1 : point.y > 0.68 ? 1 : 0
        return ["左上方", "上方", "右上方", "左侧", "中间", "右侧", "左下方", "下方", "右下方"][(y + 1) * 3 + x + 1]
    }

    /// Instructions describe the movement of the arrow. The recorded place is absolute.
    static func direction(from box: CGRect, to target: CGPoint) -> String {
        let dx = target.x - box.midX, dy = target.y - box.midY
        guard hypot(dx, dy) > 0.025 else { return "放到绿圈处" }
        let horizontal = abs(dx) < abs(dy) * 0.45 ? "" : dx < 0 ? "左" : "右"
        let vertical = abs(dy) < abs(dx) * 0.45 ? "" : dy < 0 ? "上" : "下"
        return "往" + horizontal + vertical + "挪到绿圈处"
    }

    static func zone(_ point: CGPoint) -> OrganizingPosition {
        if point.x < 0.5 { return point.y < 0.69 ? .leftBack : .leftFront }
        return point.y < 0.69 ? .rightBack : .rightFront
    }

    static func box(from start: CGPoint, to end: CGPoint) -> CGRect? {
        let proposed = CGRect(x: min(start.x, end.x), y: min(start.y, end.y),
                              width: abs(start.x - end.x), height: abs(start.y - end.y)).intersection(bounds)
        guard !proposed.isNull, proposed.width >= 0.035, proposed.height >= 0.035 else { return nil }
        return proposed
    }

    static func centered(at point: CGPoint, size: CGSize) -> CGRect {
        let width = min(1, max(0.04, size.width))
        let height = min(1, max(0.04, size.height))
        return CGRect(x: min(1 - width, max(0, point.x - width / 2)),
                      y: min(1 - height, max(0, point.y - height / 2)), width: width, height: height)
    }
}

extension OrganizingSession {
    var unitName: String { hasPhotoGuide ? "步" : "组" }
    var hasPhotoGuide: Bool { stages.contains { $0.photograph != nil } }
    var furnitureSuggestion: FurnitureKind? {
        if let suggestedFurniture { return suggestedFurniture }
        if sceneHint != nil && kind == .corner { return nil }
        switch kind {
        case .desk: return .desk
        case .wardrobe: return .wardrobe
        case .drawer: return .cabinet
        case .shelf: return .shelf
        case .corner:
            let groups = Set(stages.filter { !$0.needsReview }.map(\.group))
            if groups.contains(.clothes) { return .wardrobe }
            if groups.contains(.equipment) || groups.contains(.study) { return .desk }
            if groups.contains(.storage) { return .shelf }
            return nil
        }
    }

    // Retain the persisted v1 kind while allowing a user to correct the scene.
    static let additionalPhotoScenes = ["厨房台面", "洗手台", "沙发", "床", "收纳柜", "鞋柜"]

    mutating func confirmPhotoScene(_ label: String) {
        guard Self.additionalPhotoScenes.contains(label) else { return }
        confirmKind(.corner)
        sceneHint = label
        serviceAdvice = nil
        suggestedFurniture = ["沙发": FurnitureKind.sofa, "床": .bed, "收纳柜": .cabinet, "鞋柜": .shoes][label]
        arrange()
    }

    /// Describe a visible relationship rather than treating every detection as clutter.
    func summaryOfPhoto(_ photo: OrganizingPhoto) -> String? {
        let active = stages.filter { $0.photograph?.photo == photo && $0.status != .done }
        guard !active.isEmpty else { return nil }
        if photo == .original, let clearArea,
           let conflict = active.first(where: { $0.photograph?.box.map(clearArea.intersects) == true }) {
            return conflict.needsReview ? "要留空的区域里还有物品，先看一下圈里是什么。" : "先处理留空区域里的\(conflict.title)，腾出这块地方。"
        }
        if sceneHint == "厨房台面" {
            let utensils = active.filter { $0.group == .drinks }
            if utensils.count > 1 { return "先核对台面上的杯碗和瓶罐。把待洗的放在一起，给清洗和备餐留一块空位。" }
            return "先检查这里是否影响清洗和备餐，不挡手的物品可以留在原处。"
        }
        if sceneHint == "洗手台" { return "瓶罐集中放在干燥的一侧，给水龙头和洗手的位置留空。" }
        let front = active.filter { ($0.photograph?.box?.midY ?? 0) > 0.65 }
        let cups = front.filter { $0.group == .drinks && ["杯子","高脚杯","水杯","马克杯"].contains($0.title) }
        if kind == .desk && cups.count >= 2 {
            return "桌前这\(cups.count)件物品像是杯子，占了手边的位置。先逐个核对，给写字腾出空间。"
        }
        if kind == .desk, let drink = active.first(where: { $0.group == .drinks }),
           let box = drink.photograph?.box, active.contains(where: { stage in
               stage.group == .equipment && stage.photograph?.box?.intersects(box.insetBy(dx: -0.09, dy: -0.06)) == true
           }) {
            return "有个容器靠近电子设备。先确认里面有没有水，再把它和设备分开。"
        }
        if kind == .desk, let middle = active.first(where: { stage in
            guard !stage.needsReview, stage.photograph?.keepsInPlace != true, !stage.manualPosition,
                  let box = stage.photograph?.box else { return false }
            return (0.36...0.64).contains(box.midX) && box.midY > 0.51
        }) {
            return "\(middle.title)在桌面中间。需要写字时，可以先把它挪到一侧。"
        }
        if kind == .shelf { return "先看哪些物品挡住了取用。已经收好的书可以留在原处。" }
        if sceneHint == "沙发" { return "先腾出座位。常用的小物放在伸手够得着的地方，别塞进坐垫缝隙。" }
        if sceneHint == "床" { return "先腾出睡觉的位置。把衣物和随身物品分开，留出上下床的通道。" }
        let checks = active.filter(\.needsReview).count
        if checks > 0 { return "有\(checks)处需要核对。点橙圈逐个看，认错了可以改名或移除。" }
        return nil
    }

    func marks(in photo: OrganizingPhoto, only id: UUID? = nil) -> [PhotoMark] {
        stages.enumerated().compactMap { offset, stage in
            guard id == nil || id == stage.id, let item = stage.photograph,
                  item.photo == photo, let box = item.box else { return nil }
            return .init(id: stage.id, number: offset + 1, box: box, name: stage.title,
                         destination: stage.needsReview || stage.position == .stay ? nil : stage.destination,
                         done: stage.status == .done)
        }
    }

    /// The draft has one supplemental photo. Never reproject the last angle's
    /// annotations onto the new one. Commit only when the new angle adds evidence.
    @discardableResult
    mutating func replaceSupplement(_ data: Data, with scan: OrganizingScan) -> Bool {
        guard !data.isEmpty, supplement != data, !scan.observations.isEmpty else { return false }
        var draft = self
        for index in draft.stages.indices {
            var stage = draft.stages[index]
            guard stage.observations.contains(where: { $0.photo == .supplement }) else { continue }
            let keep = stage.status != .pending || stage.manualPosition || stage.userConfirmed == true
            if keep {
                for item in stage.observations.indices where stage.observations[item].photo == .supplement {
                    stage.observations[item].photo = .manual
                    stage.observations[item].box = nil
                    stage.observations[item].localized = nil
                }
                stage.destination = nil
            } else {
                stage.observations.removeAll { $0.photo == .supplement }
            }
            draft.stages[index] = stage
        }
        draft.stages.removeAll { $0.observations.isEmpty && $0.status == .pending && !$0.manualPosition && $0.userConfirmed != true }
        if let focus = draft.focusedStageID, !draft.stages.contains(where: { $0.id == focus }) {
            draft.focusedStageID = nil
        }
        draft.supplement = data
        draft.supplementalSurface = scan.surfaceMap
        if draft.stages.isEmpty { draft.source = scan.source }
        draft.apply(scan, photo: .supplement)
        guard draft.stages.contains(where: { $0.observations.contains(where: { $0.photo == .supplement }) }) else { return false }
        self = draft
        return true
    }

    /// Scans from two angles are not reliable evidence that an item occurs twice.
    /// Keep the original marks and add newly seen types from a supplemental photo.
    mutating func applyLocated(_ items: [OrganizingObservation], photo: OrganizingPhoto) {
        let existing = stages
        for item in items {
            guard item.photo == photo, let box = item.box, !box.isEmpty, PhotoLayout.bounds.contains(box),
                  !ignoredGroups.contains(item.group),
                  !existing.contains(where: { stage in
                      if stage.id == item.id { return true }
                      if stage.photograph == nil {
                          // A named item from an earlier angle must not hide other
                          // objects in its category when that angle is replaced.
                          guard stage.group == item.group else { return false }
                          if let name = stage.alias, !name.isEmpty { return name == item.name }
                          return true
                      }
                      if stage.photograph?.photo != photo { return stage.photograph?.name == item.name }
                      guard let old = stage.photograph?.box else { return false }
                      let common = old.intersection(box)
                      return !common.isNull && common.width * common.height > 0.5 * min(old.width * old.height, box.width * box.height)
                  }) else { continue }
            stages.append(.init(id: item.id, group: item.group, alias: item.name,
                                observations: [item], position: .stay))
        }
        if phase == .review && !isFinished { phase = .working }
        arrange()
    }

    /// Invalid input leaves the draft untouched. Caller saves a single session transaction.
    @discardableResult
    mutating func saveMark(id: UUID?, photo: OrganizingPhoto, name: String, group: OrganizingGroup,
                           box: CGRect, move: PhotoMove) -> Bool {
        let title = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        guard !title.isEmpty, !box.isEmpty, PhotoLayout.bounds.contains(box),
              photo == .original || (photo == .supplement && supplement != nil) else { return false }
        let index = stages.firstIndex { $0.id == id }
        if id != nil {
            guard let index, stages[index].photograph?.photo == photo, stages[index].status != .done else { return false }
        }
        let key = id ?? UUID()
        let fixed = move == .stay || (move == .suggested && ["笔记本电脑", "键盘", "显示屏"].contains(title) && group == .equipment)
        let item = OrganizingObservation(id: key, group: group, name: title, box: box,
                                         photo: photo, keepsInPlace: fixed, localized: true)
        var stage = OrganizingStage(id: key, group: group, alias: title, observations: [item], position: .stay,
                                    status: index.map { stages[$0].status } ?? .pending,
                                    manualPosition: move != .suggested, userConfirmed: true)
        switch move {
        case .suggested, .stay: break
        case .point(let point):
            guard validPhotoPoint(point, for: stage, pinnedOnly: true) else { return false }
            stage.position = PhotoLayout.zone(point)
            stage.destination = point
        case .storage(let slot):
            guard slot.needsConfirmation, possiblePositions.contains(slot),
                  slot != .hanging || group == .clothes, group != .drinks else { return false }
            stage.position = slot
        }
        if let index { stages[index] = stage } else { stages.append(stage) }
        ignoredGroups.remove(group)
        if source == .unavailable { source = .manual }
        if phase == .review { phase = .working }
        arrange()
        return true
    }

    func validPhotoPoint(_ point: CGPoint, for stage: OrganizingStage, pinnedOnly: Bool) -> Bool {
        guard let item = stage.photograph, let source = item.box, !item.keepsInPlace,
              (0.05...0.95).contains(point.x), (0.05...0.95).contains(point.y),
              blocked?.contains(PhotoLayout.zone(point)) != true,
              !source.insetBy(dx: -0.045, dy: -0.045).contains(point),
              hypot(point.x - source.midX, point.y - source.midY) > 0.14 else { return false }
        if item.photo == .original && clearArea?.insetBy(dx: -0.04, dy: -0.04).contains(point) == true { return false }
        if stage.group == .drinks && (!(0.13...0.87).contains(point.x) || !(0.1...0.88).contains(point.y)) { return false }
        for other in stages where other.id != stage.id {
            guard let observed = other.photograph, observed.photo == item.photo, let box = observed.box else { continue }
            let separate = (other.group == .equipment && stage.group == .drinks) || (stage.group == .equipment && other.group == .drinks)
            let margin: CGFloat = separate ? 0.12 : 0.052
            if box.insetBy(dx: -margin, dy: -margin).contains(point) { return false }
            if let reserved = other.destination, !pinnedOnly || other.status == .done || other.manualPosition {
                if hypot(point.x - reserved.x, point.y - reserved.y) < (separate ? 0.24 : 0.105) { return false }
            }
        }
        return true
    }

    private func photoProposal(for stage: OrganizingStage) -> CGPoint? {
        guard let item = stage.photograph, let source = item.box, !stage.needsReview, !item.keepsInPlace else { return nil }
        // A smooth wall, seat or shelf opening is not evidence of a supporting plane.
        // Use a visible work surface for automatic points. Other scenes still accept
        // an explicit tap or an already confirmed storage space.
        guard kind == .desk || kind == .drawer else { return nil }
        let fixedTool = ["鼠标", "时钟"].contains(stage.title)
        if fixedTool || [.plants, .bin, .sorting].contains(stage.group) {
            guard item.photo == .original && clearArea?.intersects(source) == true else { return nil }
        }
        if stage.group == .study && source.height > source.width * 1.8 { return nil }
        let previous = reference?.personalLayout
        let saved = previous?.kind == kind ? previous?.placements.first(where: { $0.group == stage.group })?.position : nil
        let preferred = saved ?? advisedPosition(for: stage)
        let left = stage.group == .study || stage.group == .daily
        let preference = reference?.preference
        let front = preference == .visible || stage.group == .daily
        // A confirmed item or an earlier suggestion can anchor a group, but never
        // transfer a location from the reference image or the other camera angle.
        let neighbours = stages.compactMap { other -> CGPoint? in
            guard preference == .grouped, other.id != stage.id, other.group == stage.group,
                  !other.needsReview, other.photograph?.photo == item.photo else { return nil }
            if let known = other.destination { return known }
            guard other.position == .stay, other.manualPosition || other.photograph?.keepsInPlace == true,
                  let box = other.photograph?.box else { return nil }
            return CGPoint(x: box.midX, y: box.midY)
        }
        let map = item.photo == .original ? originalSurface : supplementalSurface
        let bottom = stages.compactMap { other -> CGFloat? in
            guard let object = other.photograph, object.photo == item.photo else { return nil }
            return object.box?.maxY
        }.max() ?? 1
        // Limit front-facing suggestions to the visible band near the objects' bases.
        let lower = min(0.87, max(0.68, bottom + 0.045))
        let upper = max(0.47, lower - 0.32)
        var best: (point: CGPoint, cost: Double)?
        for (xi, x) in PhotoSurface.columns.enumerated() {
            for (yi, y) in PhotoSurface.rows.enumerated() where y <= lower && y >= upper {
                let point = CGPoint(x: x, y: y)
                guard validPhotoPoint(point, for: stage, pinnedOnly: false) else { continue }
                let texture = map?.cost(x: xi, y: yi) ?? 0
                // Busy patches may be cables or other objects missed by the detector.
                if texture > 16 || (stage.group == .drinks && (texture > 12 || y > 0.81)) { continue }
                if let map, map.isInShadow(x: xi, y: yi) { continue }
                if let map, !map.hasOpenNeighbour(x: xi, y: yi) { continue }
                // A requested clear centre is a constraint. If only the centre
                // is free, leave the destination open for the user to choose.
                if preference == .clear && (0.33...0.67).contains(x) { continue }
                var cost = Double(texture)
                if preference == .visible && y < 0.69 { cost += 5 }
                if let distance = neighbours.map({ hypot($0.x - x, $0.y - y) }).min() {
                    cost += Double(min(0.65, distance)) * 15
                }
                if (x < 0.5) != left { cost += 2.0 }
                if (y > 0.68) != front { cost += 2.0 }
                if x < 0.16 || x > 0.84 { cost += 2.5 }
                if (0.34...0.66).contains(x) { cost += 5 }
                if preferred == PhotoLayout.zone(point) { cost -= 6 }
                if hypot(x - source.midX, y - source.midY) < 0.23 { cost += 3 }
                if cost < (best?.cost ?? .infinity) { best = (point, cost) }
            }
        }
        return best?.point
    }

    private func advisedPosition(for stage: OrganizingStage) -> OrganizingPosition? {
        guard stage.photograph?.photo == .original, stage.userConfirmed != true,
              !stage.manualPosition, !stage.needsReview, stage.status == .pending,
              let position = serviceAdvice?.steps.first(where: { $0.group == stage.group })?.position,
              possiblePositions.contains(position) else { return nil }
        return position
    }

    mutating func arrangePhotoMarks() {
        let indices = stages.indices.filter { stages[$0].photograph != nil && stages[$0].status != .done }
        for i in indices {
            let stage = stages[i]
            if stage.manualPosition {
                if stage.position == .stay { continue }
                if stage.position.needsConfirmation && possiblePositions.contains(stage.position) { continue }
                if let point = stage.destination, validPhotoPoint(point, for: stage, pinnedOnly: true) { continue }
            }
            stages[i].destination = nil
            stages[i].position = .stay
            stages[i].manualPosition = false
        }
        for i in indices where !stages[i].manualPosition {
            let stage = stages[i]
            guard !stage.needsReview, stage.photograph?.keepsInPlace != true else { continue }
            let template = reference?.personalLayout
            let saved = template?.kind == kind ? template?.placements.first(where: { $0.group == stage.group })?.position : nil
            let preferred = saved ?? advisedPosition(for: stage)
            if let preferred, preferred.needsConfirmation, possiblePositions.contains(preferred),
               stage.group != .drinks, (preferred != .hanging || stage.group == .clothes) {
                stages[i].position = preferred
            } else if stage.group == .clothes && kind == .wardrobe && possiblePositions.contains(.hanging) {
                stages[i].position = .hanging
            } else if reference?.preference == .shelf && possiblePositions.contains(.shelf)
                        && [.study, .storage, .care, .daily].contains(stage.group) {
                stages[i].position = .shelf
            } else if reference?.preference == .grouped && possiblePositions.contains(.tray)
                        && [.daily, .care].contains(stage.group) && !["背包", "手提包", "雨伞", "时钟", "吹风机"].contains(stage.title) {
                stages[i].position = .tray
            } else if let point = photoProposal(for: stage) {
                stages[i].destination = point
                stages[i].position = PhotoLayout.zone(point)
            }
        }
    }
}

/// Store only coarse texture scores. They help rank visually quiet areas, not measure physical clearance.
struct PhotoSurface: Codable, Equatable {
    static let columns: [CGFloat] = [0.14, 0.22, 0.30, 0.37, 0.63, 0.70, 0.78, 0.86]
    static let rows: [CGFloat] = [0.48, 0.55, 0.62, 0.70, 0.78, 0.86]
    private let costs: [UInt8]
    private let brightness: [UInt8]?

    init?(image: CGImage) {
        let side = 128
        guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8,
                                      bytesPerRow: side, space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: .init(x: 0, y: 0, width: side, height: side))
        guard let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        var result: [UInt8] = []
        var light: [UInt8] = []
        for y in Self.rows {
            for x in Self.columns {
                let cx = Int(x * CGFloat(side)), cy = Int(y * CGFloat(side))
                var sum = 0.0, square = 0.0, edges = 0.0
                for row in cy-6..<cy+6 {
                    for col in cx-7..<cx+7 {
                        let index = row * side + col
                        let intensity = Double(pixels[index])
                        sum += intensity
                        square += intensity * intensity
                        edges += abs(intensity - Double(pixels[index + 1])) + abs(intensity - Double(pixels[index + side]))
                    }
                }
                let mean = sum / 168
                light.append(UInt8(clamping: Int(mean)))
                let deviation = sqrt(max(0, square / 168 - mean * mean))
                let cost = edges / 336 + 0.24 * deviation
                result.append(UInt8(clamping: Int(cost.rounded())))
            }
        }
        costs = result
        brightness = light
    }

    func isInShadow(x: Int, y: Int) -> Bool {
        let index = y * Self.columns.count + x
        guard let brightness, brightness.indices.contains(index) else { return false }
        return brightness[index] < 35
    }

    // A single smooth patch surrounded by edges may be a container, not a flat area.
    func hasOpenNeighbour(x: Int, y: Int) -> Bool {
        let horizontal = [x - 1, x + 1].filter { Self.columns.indices.contains($0) && abs(Self.columns[$0] - Self.columns[x]) < 0.12 }
        let vertical = [y - 1, y + 1].filter { Self.rows.indices.contains($0) }
        return horizontal.contains { cost(x: $0, y: y) <= 16 } || vertical.contains { cost(x: x, y: $0) <= 16 }
    }

    func cost(x: Int, y: Int) -> Int {
        let index = y * Self.columns.count + x
        return costs.indices.contains(index) ? Int(costs[index]) : 255
    }
}
