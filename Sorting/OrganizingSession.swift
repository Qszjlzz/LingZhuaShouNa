import Foundation
import CoreGraphics

enum OrganizingKind: String, Codable, CaseIterable, Identifiable {
    case desk = "桌面", drawer = "抽屉", wardrobe = "衣柜", shelf = "层架", corner = "一处空间"
    var id: Self { self }

    static func fromScene(_ scene: String) -> Self {
        switch scene {
        case "书桌": return .desk
        case "打开的抽屉": return .drawer
        case "衣柜": return .wardrobe
        case "开放架", "抽屉柜": return .shelf
        default: return .corner
        }
    }
}

struct OrganizingTarget: Codable, Equatable, Identifiable {
    let homeID: UUID
    let roomID: UUID
    let furnitureID: UUID?
    let title: String
    let kind: OrganizingKind
    var id: UUID { furnitureID ?? roomID }

    static func choices(in homes: [HabitatRecord]) -> [Self] {
        homes.flatMap { home -> [Self] in
            guard home.archivedAt == nil, let layout = try? home.decodedLayout() else { return [] }
            return layout.rooms.flatMap { room -> [Self] in
                let base = home.name + " · " + room.name
                let furniture = (layout.furniture ?? []).filter { $0.roomID == room.id }
                let roomTarget = Self(homeID: home.id, roomID: room.id, furnitureID: nil, title: base, kind: .corner)
                return [roomTarget] + furniture.map { place in
                    let kind: OrganizingKind = switch place.kind {
                    case .desk, .table: .desk
                    case .wardrobe: .wardrobe
                    case .shelf: .shelf
                    case .cabinet, .bedside, .shoes: .drawer
                    default: .corner
                    }
                    return Self(homeID: home.id, roomID: room.id, furnitureID: place.id, title: base + " · " + place.name, kind: kind)
                }
            }
        }
    }
}

enum OrganizingGroup: String, Codable, CaseIterable, Identifiable {
    case equipment = "数码设备"
    case drinks = "杯壶餐具"
    case study = "学习资料"
    case care = "护肤美妆"
    case daily = "日用小物"
    case storage = "收纳工具"
    case clothes = "衣物"
    case plants = "绿植"
    case sorting = "待筛选纸品"
    case bin = "废纸篓"
    case other = "其他物品"
    var id: Self { self }

    static func forDetection(_ name: String) -> Self? {
        switch name {
        case "显示屏", "笔记本电脑", "鼠标", "键盘", "手机", "平板电脑", "计算器", "线缆", "遥控器": .equipment
        case "杯子", "水瓶", "碗", "瓶子", "马克杯", "水杯", "调料瓶", "餐盘", "锅", "漱口杯": .drinks
        case "书本", "笔", "纸张", "课本", "笔记本": .study
        case "眼镜", "剪刀", "手提包", "背包", "玩具", "纸巾": .daily
        case "防晒霜", "护肤品", "化妆用品", "牙刷", "洗手液", "洗发水": .care
        case "洗洁精": .daily
        case "悬挂衣物", "衣服", "衣物": .clothes
        default: nil
        }
    }

    var symbol: String {
        switch self {
        case .study: "book.closed"
        case .care: "drop"
        case .daily: "handbag"
        case .equipment: "laptopcomputer"
        case .drinks: "cup.and.saucer"
        case .storage: "shippingbox"
        case .clothes: "tshirt"
        case .plants: "leaf"
        case .sorting: "doc.text.magnifyingglass"
        case .bin: "trash"
        case .other: "square.dashed"
        }
    }
}

enum OrganizingPosition: String, Codable, CaseIterable, Identifiable {
    case stay = "保留原位"
    case leftBack = "左后侧"
    case rightBack = "右后侧"
    case leftFront = "左前侧"
    case rightFront = "右前侧"
    case drawer = "已确认的抽屉"
    case shelf = "已确认的层位"
    case tray = "现有收纳盒"
    case hanging = "已确认的挂衣区"
    var id: Self { self }
    var shortName: String {
        switch self {
        case .drawer: "抽屉"
        case .shelf: "层位"
        case .tray: "收纳盒"
        case .hanging: "挂衣区"
        default: rawValue
        }
    }
    var needsConfirmation: Bool { [.drawer, .shelf, .tray, .hanging].contains(self) }
    static let visible: [Self] = [.leftBack, .rightBack, .leftFront, .rightFront]

    var serviceCode: String {
        switch self {
        case .stay: "stay"
        case .leftBack: "leftBack"
        case .rightBack: "rightBack"
        case .leftFront: "leftFront"
        case .rightFront: "rightFront"
        case .drawer: "drawer"
        case .shelf: "shelf"
        case .tray: "tray"
        case .hanging: "hanging"
        }
    }

    init?(serviceCode: String) {
        guard let position = Self.allCases.first(where: { $0.serviceCode == serviceCode }) else { return nil }
        self = position
    }

    var oppositeSide: Self {
        switch self {
        case .leftBack: .rightBack
        case .rightBack: .leftBack
        case .leftFront: .rightFront
        case .rightFront: .leftFront
        default: self
        }
    }
}

enum OrganizingPreference: String, Codable, CaseIterable, Identifiable {
    case clear = "中间留白", visible = "常用物朝外", grouped = "同类集中", shelf = "利用已有层架"
    var id: Self { self }
}

struct RoomStructureSummary: Codable, Equatable, Sendable {
    let walls, doors, windows, openings, tables, storage: Int

    var summary: String {
        "扫描到 \(walls) 面墙、\(doors) 扇门、\(windows) 扇窗、\(openings) 处开口、\(tables) 张桌子、\(storage) 件柜架"
    }
}

struct VerifiedShelf: Codable, Equatable, Sendable {
    let levels, columns, level, column: Int
    init?(levels: Int, columns: Int, level: Int, column: Int) {
        guard (1...20).contains(levels), (1...20).contains(columns),
              (1...levels).contains(level), (1...columns).contains(column) else { return nil }
        self.levels = levels
        self.columns = columns
        self.level = level
        self.column = column
    }

    var summary: String {
        "共 \(levels) 层，选中层有 \(columns) 格。自上第 \(level) 层，左起第 \(column) 格"
    }
}

struct OrganizingSurfaceMeasurement: Codable, Equatable, Identifiable, Sendable {
    enum Category: String, Codable, Sendable {
        case table, storage

        var title: String { self == .table ? "桌子" : "收纳家具" }
    }

    let id: UUID
    let category: Category
    let width: Double
    let depth: Double

    let room: RoomStructureSummary?
    let height: Double?

    init?(id: UUID, category: Category, width: Double, depth: Double,
          height: Double? = nil, room: RoomStructureSummary? = nil) {
        self.height = height.flatMap { (0.05...10).contains($0) ? $0 : nil }
        self.room = room
        guard width.isFinite, depth.isFinite, (0.15...10).contains(width), (0.15...10).contains(depth) else { return nil }
        self.id = id
        self.category = category
        self.width = width
        self.depth = depth
    }

    var area: Double { width * depth }
    var formatted: String {
        let number = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0)).grouping(.never)
        return "约 \((width * 100).formatted(number)) × \((depth * 100).formatted(number)) cm"
    }

    func supports(_ kind: OrganizingKind) -> Bool {
        switch kind {
        case .desk: category == .table
        case .shelf, .wardrobe: category == .storage
        case .drawer: false
        case .corner: true
        }
    }

    func isSmaller(than previous: Self) -> Bool {
        category == previous.category && (width < previous.width * 0.85 || depth < previous.depth * 0.85)
    }
}

struct SavedArrangement: Codable, Equatable {
    var kind: OrganizingKind
    var placements: [Placement]
    var preference: OrganizingPreference?
    var shelfSlot: VerifiedShelf? = nil
    var surface: OrganizingSurfaceMeasurement? = nil
    struct Placement: Codable, Equatable {
        var group: OrganizingGroup
        var position: OrganizingPosition
        var alias: String? = nil
        var title: String { alias ?? group.rawValue }
    }

    static func read(_ data: Data) -> Self? { try? JSONDecoder().decode(Self.self, from: data) }
}

struct OrganizingReference: Codable, Equatable {
    var collectionID: UUID?
    var imageIndex = 0
    var title: String
    var image: Data?
    var preference: OrganizingPreference?
    var personalLayout: SavedArrangement?
    var explicitlyChosen = false

    init(image: Data) {
        title = "我的参考图"
        self.image = image
    }

    init(collection: InspirationRecord, imageIndex: Int = 0) {
        collectionID = collection.id
        title = collection.title
        self.imageIndex = imageIndex
        let images = collection.images
        image = images.indices.contains(imageIndex) ? images[imageIndex] : nil
        personalLayout = collection.savedArrangement
        preference = personalLayout?.preference
        if preference == nil {
            let text = collection.title + " " + collection.note
            if text.contains("留白") { preference = .clear }
            else if ["层架", "置物架", "分层"].contains(where: text.contains) { preference = .shelf }
            else if ["朝外", "顺手", "看得见"].contains(where: text.contains) { preference = .visible }
            else if ["同类", "分组", "分类"].contains(where: text.contains) { preference = .grouped }
        }
    }
}

enum OrganizingPhoto: String, Codable { case original, supplement, manual }
enum OrganizingSource: String, Codable { case device, localService, service, manual, unavailable }

struct OrganizingObservation: Codable, Identifiable, Equatable {
    var id = UUID()
    var group: OrganizingGroup
    var name: String?
    var box: CGRect?
    var photo: OrganizingPhoto = .original
    var uncertain = false
    var keepsInPlace = false
    var localized: Bool? = nil
}

struct OrganizingScan: Codable {
    var kind: OrganizingKind
    var observations: [OrganizingObservation]
    var source: OrganizingSource
    var elapsedMS: Int
    var suggestedFurniture: FurnitureKind? = nil
    var surfaceMap: PhotoSurface? = nil
    var sceneHint: String? = nil

    /// Merge detection results and broad region guesses without presenting guesses as identified objects.
    static func reviewable(_ observations: [OrganizingObservation]) -> [OrganizingObservation] {
        OrganizingGroup.allCases.flatMap { group -> [OrganizingObservation] in
            let candidates = observations.filter { $0.group == group }
            let identified = candidates.filter { !$0.uncertain }
            let ambiguousDrinks = group == .drinks && (candidates.count > 1 || identified.isEmpty)
            if ambiguousDrinks {
                return candidates.prefix(3).map {
                    var candidate = $0
                    candidate.uncertain = true
                    candidate.name = nil
                    return candidate
                }
            }
            return identified.isEmpty ? Array(candidates.prefix(1)) : Array(identified.prefix(4))
        }
    }
}

struct OrganizingServiceAdvice: Codable, Equatable {
    struct Step: Codable, Equatable {
        let group: OrganizingGroup
        let position: OrganizingPosition
        let action: String?
        let check: String?
        let reason: String?
    }

    enum ReferenceSource: String, Codable { case cloud, local, unreadable }
    let steps: [Step]
    let reference: String?
    let referenceSource: ReferenceSource?
}

struct OrganizingStage: Codable, Identifiable, Equatable {
    var id = UUID()
    var group: OrganizingGroup
    var alias: String?
    var observations: [OrganizingObservation]
    var position: OrganizingPosition
    var status: Status = .pending
    var manualPosition = false
    var userConfirmed: Bool? = nil
    var destination: CGPoint? = nil
    enum Status: String, Codable { case pending, later, done }
    var title: String { alias ?? group.rawValue }
    var needsReview: Bool { userConfirmed != true && !observations.isEmpty && observations.allSatisfy(\.uncertain) }

    func instruction(in kind: OrganizingKind) -> String {
        let names = observations.compactMap(\.name).reduce(into: [String]()) { names, name in
            if !names.contains(name) { names.append(name) }
        }
        let identified = names.isEmpty ? "" : "图中可辨认的有\(names.prefix(3).joined(separator: "、"))。"
        if position == .stay {
            if group == .plants { return "先看这里的光照是否合适，浇水时避开电脑和插座。" }
            if group == .bin { return "检查纸篓是否挡脚，和桌上的文具分开放。" }
            if group == .sorting { return "逐张确认纸品。票据、笔记和不确定的先留着。" }
            if group == .drinks { return "检查杯子和电线的距离。没有安全位置时，先把杯子移出桌面。" }
            return group == .equipment
                ? "保留设备的位置和散热空间。把多余的线理到后侧，留出开合和插拔的距离。"
                : "保留这组现在的位置，把同类集中在一起。把常用的放在最容易拿到的地方。"
        }
        let destination = position.needsConfirmation || kind == .corner ? position.rawValue : kind.rawValue + position.rawValue
        let action: String
        switch group {
        case .equipment: action = "把能移动的小设备集中到\(destination)。原位使用的大设备留在原处，电线从后面走。"
        case .drinks: action = "只移动你确认是杯壶的物品。把它们放到\(destination)的平稳处，远离电源、纸张和边缘。"
        case .study: action = "把本周要用的资料叠在\(destination)，讲义和对应的书放在一起，备用的靠后。"
        case .care: action = "把常用瓶罐立放在\(destination)靠外，备用装放在它们后面，与纸张和电源隔开。"
        case .daily: action = "把这一组归到\(destination)。常用的放在靠手的一边，其余的往后摆。"
        case .storage: action = "把能用的盒子或托盘集中到\(destination)，开口朝自己。先留出拿取的空隙。"
        case .clothes: action = position == .hanging
            ? "把常穿的衣服挂在最容易取的一侧，长短分开，让衣架还能移动。"
            : "把常穿的衣物叠好放到\(destination)靠外，换季衣物靠后。"
        case .plants: action = "将绿植放在\(destination)，注意光照和排水。"
        case .sorting: action = "先核对票据和笔记，只把需要保留的放到\(destination)。"
        case .bin: action = "将纸篓放在\(destination)，别挡住走动和拉椅子的路线。"
        case .other: action = "把这一组放在\(destination)，沿用现有容器，给常用的留出一条拿取路径。"
        }
        return identified + action
    }

    var check: String {
        switch group {
        case .equipment: "试着开合电脑或插拔一次充电线，确认不会碰到旁边的东西。"
        case .drinks: "拿起杯子时，手不必越过电器。"
        case .study: "试着抽出一本书，旁边的瓶罐不用挪开。"
        case .care: "拿最常用的一瓶再放回，其他瓶子仍站得稳。"
        case .daily: "拿一件每天用的东西，放回去时能看到它的位置。"
        case .storage: "拉出或拿起其中一盒时，周围的盒子仍在原位。"
        case .clothes: "从这一组取出一件常穿的衣服，再放回原处。"
        case .plants: "浇水不会溅到电器，托盘没有积水。"
        case .sorting: "不确定的纸张和重要资料都留好了。"
        case .bin: "坐下和起身时都不会踢到纸篓。"
        case .other: "拿出一件再放回，确认这里够放也方便取用。"
        }
    }
}

struct OrganizingSession: Codable, Equatable {
    var version = 1
    var target: OrganizingTarget?
    var kind = OrganizingKind.corner
    var kindConfirmed = false
    var suggestedFurniture: FurnitureKind? = nil
    var clearArea: CGRect? = nil
    var sceneHint: String? = nil
    var originalSurface: PhotoSurface?
    var supplementalSurface: PhotoSurface?
    var phase = Phase.preview
    var source = OrganizingSource.unavailable
    var elapsedMS: Int?
    var analyzed = false
    var stages: [OrganizingStage] = []
    /// Jumping to a numbered circle never reorders the plan or checks off intervening steps.
    var focusedStageID: UUID? = nil
    var confirmed: Set<OrganizingPosition> = []
    var blocked: Set<OrganizingPosition>? = nil
    var ignoredGroups: Set<OrganizingGroup> = []
    var reference: OrganizingReference?
    var serviceAdvice: OrganizingServiceAdvice?
    var supplement: Data?
    var after: Data?
    var savedCollectionID: UUID?
    var updatedAt = Date()
    var conditions: OrganizingConditions?
    var reservedByConditions: Set<OrganizingPosition>?
    var pausedAt: Date?
    var resumeNote: String?
    var baselineID: UUID?
    var shelfSlot: VerifiedShelf? = nil
    var surface: OrganizingSurfaceMeasurement?

    enum Phase: String, Codable { case preview, working, review }

    static func read(_ data: Data?) -> Self? {
        guard let data, let value = try? JSONDecoder().decode(Self.self, from: data), value.version == 1 else { return nil }
        return value
    }

    var completed: Int { stages.filter { $0.status == .done }.count }
    var deferred: Int { stages.filter { $0.status == .later }.count }
    var pending: OrganizingStage? {
        if let focusedStageID, let stage = stages.first(where: { $0.id == focusedStageID && $0.status == .pending }) {
            return stage
        }
        return stages.first { $0.status == .pending }
    }

    @discardableResult
    mutating func followMark(_ id: UUID) -> Bool {
        guard let index = stages.firstIndex(where: { $0.id == id }),
              stages[index].photograph != nil, stages[index].status != .done else { return false }
        stages[index].status = .pending
        focusedStageID = id
        phase = .working
        return true
    }
    var isFinished: Bool { !stages.isEmpty && completed == stages.count }
    var isActive: Bool { !isFinished }
    var spaceName: String { target?.title ?? (kind == .corner ? "这处空间" : "我的" + kind.rawValue) }

    mutating func confirmSlot(_ slot: VerifiedShelf) {
        guard storageOptions.contains(.shelf) else { return }
        shelfSlot = slot
        setAvailable(.shelf, true)
    }

    private mutating func resetSlot() {
        if shelfSlot != nil { setAvailable(.shelf, false) }
    }

    mutating func setSurface(_ measurement: OrganizingSurfaceMeasurement?) {
        guard measurement?.supports(kind) != false else { return }
        if surface?.id != measurement?.id { resetSlot() }
        surface = measurement
    }

    mutating func confirmKind(_ value: OrganizingKind) {
        if value != kind { resetSlot(); serviceAdvice = nil }
        kind = value
        kindConfirmed = true
        if value != .desk || suggestedFurniture != .table { suggestedFurniture = nil }
        sceneHint = nil
        if surface?.supports(value) == false { surface = nil }
        arrange()
    }

    mutating func assignTarget(_ value: OrganizingTarget?) {
        guard target != value else { return }
        if target?.id != value?.id { resetSlot() }
        if target?.id != value?.id, target != nil {
            confirmed.removeAll()
            blocked = reservedByConditions
            surface = nil
            serviceAdvice = nil
        }
        target = value
        if value?.kind != .corner, let kind = value?.kind {
            confirmKind(kind)
        }
        // Association labels this same physical scene. Changing its recorded home must
        // never rewrite a completed position. Space-specific availability is checked anew.
        arrange()
    }

    mutating func apply(_ scan: OrganizingScan, photo: OrganizingPhoto) {
        if photo == .original {
            source = scan.source
            elapsedMS = scan.elapsedMS
            analyzed = true
            if !kindConfirmed && target?.furnitureID == nil {
                kind = scan.kind
                suggestedFurniture = scan.suggestedFurniture
                sceneHint = scan.sceneHint
                if surface?.supports(kind) == false { surface = nil }
            }
        }
        if let map = scan.surfaceMap {
            if photo == .original { originalSurface = map }
            else if photo == .supplement { supplementalSurface = map }
        }
        let located = scan.observations.filter { $0.localized == true && $0.box != nil }
        if !located.isEmpty {
            applyLocated(located, photo: photo)
            if located.count == scan.observations.count { return }
        }
        var grouped = Dictionary(grouping: scan.observations.filter { $0.localized != true }, by: \.group)
        for index in stages.indices where stages[index].status != .done {
            let group = stages[index].group
            guard stages[index].photograph == nil, !ignoredGroups.contains(group), stages[index].userConfirmed != true else { continue }
            if let observed = grouped.removeValue(forKey: group) {
                let retained = stages[index].observations.filter { $0.photo != photo && $0.photo != .manual }
                stages[index].observations = retained + observed
            } else if photo == .supplement {
                stages[index].observations.removeAll { $0.photo == .supplement }
            }
        }
        stages.removeAll { $0.status != .done && !$0.manualPosition && $0.userConfirmed != true && $0.observations.isEmpty }
        for group in OrganizingGroup.allCases where !ignoredGroups.contains(group) && !stages.contains(where: { $0.group == group }) {
            if let observed = grouped[group], !observed.isEmpty {
                stages.append(OrganizingStage(group: group, observations: observed, position: .stay))
            }
        }
        if phase == .review && !isFinished { phase = .working }
        arrange()
    }

    mutating func setReference(_ value: OrganizingReference?) {
        guard reference != value else { return }
        reference = value
        serviceAdvice = nil
        arrange()
    }

    var quickAddGroups: [OrganizingGroup] {
        let options: [OrganizingGroup]
        switch kind {
        case .desk: options = [.study, .equipment, .daily, .drinks, .care, .storage]
        case .wardrobe: options = [.clothes, .storage, .daily, .care, .study, .equipment]
        case .drawer: options = [.daily, .care, .study, .equipment, .clothes, .storage]
        case .shelf, .corner: options = [.study, .daily, .clothes, .care, .equipment, .storage]
        }
        return options.filter { group in !stages.contains { $0.group == group } }
    }

    var isBuildingManually: Bool {
        stages.isEmpty || (completed == 0 && stages.allSatisfy {
            $0.observations.allSatisfy { $0.photo == .manual }
        })
    }

    mutating func applyService(_ scan: OrganizingScan, advice: OrganizingServiceAdvice?) {
        guard !scan.observations.isEmpty else { return }
        var updatedScan = scan
        if hasPhotoGuide {
            // Preserve local individual boxes. A service can add distinct objects
            // without collapsing multiple items into one category-wide suggestion.
            updatedScan.observations = scan.observations.map { item in
                var value = item
                if item.box != nil && item.name != nil { value.localized = true }
                return value
            }
            if scan.kind == kind {
                updatedScan.suggestedFurniture = scan.suggestedFurniture ?? suggestedFurniture
                updatedScan.sceneHint = scan.sceneHint ?? sceneHint
            }
        }
        for index in stages.indices where stages[index].status == .pending
            && stages[index].photograph == nil && !stages[index].manualPosition && stages[index].userConfirmed != true {
            stages[index].observations.removeAll { $0.photo == .original }
        }
        apply(updatedScan, photo: .original)
        serviceAdvice = advice
        arrange()
    }

    func serviceStep(for stage: OrganizingStage) -> OrganizingServiceAdvice.Step? {
        guard !stage.needsReview, !stage.manualPosition, stage.userConfirmed != true,
              stage.observations.allSatisfy({ $0.photo == .original }) else { return nil }
        return serviceAdvice?.steps.first { $0.group == stage.group && $0.position == stage.position }
    }

    var serviceDescription: String? {
        guard source == .service || source == .localService else { return nil }
        let online = source == .service
        switch serviceAdvice?.referenceSource {
        case .cloud:
            return online ? "在线服务已对照两张图" : "原照由本地识别服务分析，参考图由在线服务分析"
        case .local:
            return online ? "原照由在线服务分析，参考图由本地识别服务分析" : "本地识别服务已对照两张图"
        case .unreadable:
            return online ? "在线服务只识别了原照，参考图未读清" : "本地识别服务只识别了原照，参考图未读清"
        case nil:
            return online ? "用在线服务分析过原照" : "使用了已配置的本地识别服务"
        }
    }

    var usedImageReference: Bool {
        serviceAdvice?.referenceSource == .cloud || serviceAdvice?.referenceSource == .local
    }

    mutating func add(group: OrganizingGroup, title: String? = nil) {
        let name = title?.trimmingCharacters(in: .whitespacesAndNewlines)
        let nameOrNil = name?.isEmpty == false ? name : nil
        if let index = stages.firstIndex(where: { $0.group == group && $0.photograph == nil }) {
            guard stages[index].status != .done else { return }
            if let nameOrNil { stages[index].alias = nameOrNil }
            stages[index].userConfirmed = true
            if stages[index].observations.contains(where: \.uncertain) {
                for item in stages[index].observations.indices { stages[index].observations[item].uncertain = false }
            }
        } else {
            ignoredGroups.remove(group)
            stages.append(.init(group: group, alias: nameOrNil,
                                observations: [.init(group: group, name: nil, box: nil, photo: .manual)],
                                position: .stay, userConfirmed: true))
        }
        if phasesNeedingWork { phase = .working }
        if source == .unavailable { source = .manual }
        arrange()
    }

    mutating func replaceGroup(for id: UUID, with group: OrganizingGroup, title: String) {
        guard let index = stages.firstIndex(where: { $0.id == id && $0.status != .done }) else { return }
        let old = stages[index].group
        guard stages[index].photograph == nil,
              !stages.contains(where: { $0.group == group && $0.photograph == nil && $0.status == .done }) else { return }
        guard old != group else {
            add(group: group, title: title)
            return
        }
        var stage = stages.remove(at: index)
        ignoredGroups.insert(old)
        ignoredGroups.remove(group)
        stage.group = group
        stage.alias = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : title
        stage.observations = stage.observations.map {
            var corrected = $0
            corrected.group = group
            corrected.name = nil
            corrected.uncertain = false
            corrected.keepsInPlace = false
            return corrected
        }
        stage.manualPosition = false
        stage.userConfirmed = true
        if let matched = stages.firstIndex(where: { $0.group == group && $0.photograph == nil }) {
            if stages[matched].status != .done {
                stages[matched].observations += stage.observations
                stages[matched].userConfirmed = true
                if let alias = stage.alias { stages[matched].alias = alias }
                if stages[matched].status == .later && stage.status == .pending { stages[matched].status = .pending }
            }
        } else { stages.insert(stage, at: index) }
        if phase == .working && pending == nil { phase = .review }
        arrange()
    }

    mutating func remove(_ id: UUID) {
        guard let index = stages.firstIndex(where: { $0.id == id && $0.status != .done }) else { return }
        let removed = stages.remove(at: index)
        if focusedStageID == id { focusedStageID = nil }
        if removed.photograph == nil { ignoredGroups.insert(removed.group) }
        if stages.isEmpty { phase = .preview }
        else if phase == .working && pending == nil { phase = .review }
        arrange()
    }

    mutating func setStatus(_ status: OrganizingStage.Status, for id: UUID) {
        guard let index = stages.firstIndex(where: { $0.id == id }) else { return }
        // Existing group-only records can be reconciled explicitly. A localized
        // object must first be checked individually, even via non-view callers.
        guard status != .done || stages[index].photograph == nil || !stages[index].needsReview else { return }
        stages[index].status = status
        if focusedStageID == id, status != .pending { focusedStageID = nil }
        phase = pending == nil ? .review : .working
        arrange()
    }

    mutating func resumeDeferred() {
        for index in stages.indices where stages[index].status == .later { stages[index].status = .pending }
        phase = .working
    }

    var isPaused: Bool { isActive && pausedAt != nil }

    var possiblePositions: [OrganizingPosition] {
        [.stay] + OrganizingPosition.visible.filter { blocked?.contains($0) != true }
            + storageOptions.filter { confirmed.contains($0) && ($0 != .tray || conditions?.avoidBox != true) }
    }

    var storageOptions: [OrganizingPosition] {
        switch kind {
        case .desk: [.drawer, .shelf, .tray]
        case .drawer: [.tray]
        case .wardrobe: [.hanging, .shelf, .drawer, .tray]
        case .shelf, .corner: [.shelf, .drawer, .tray]
        }
    }

    mutating func setAvailable(_ position: OrganizingPosition, _ available: Bool) {
        guard position != .stay else { return }
        if available {
            if position.needsConfirmation {
                guard storageOptions.contains(position), !(position == .tray && conditions?.avoidBox == true) else { return }
                confirmed.insert(position)
            }
            else if reservedByConditions?.contains(position) != true { blocked?.remove(position) }
        } else {
            if position == .shelf { shelfSlot = nil }
            if position.needsConfirmation { confirmed.remove(position) }
            else { blocked = (blocked ?? []).union([position]) }
        }
        arrange()
    }

    mutating func setReserved(_ positions: [OrganizingPosition], _ reserved: Bool) {
        let visible = Set(positions).intersection(OrganizingPosition.visible)
        let current = blocked ?? []
        blocked = reserved ? current.union(visible) : current.subtracting(visible).union(reservedByConditions ?? [])
        arrange()
    }

    func canAssign(_ position: OrganizingPosition, to stage: OrganizingStage) -> Bool {
        let locked = stages.filter { $0.id != stage.id && ($0.status == .done || $0.manualPosition) }
        return fits(position, stage: stage, occupied: fixedZones.union(locked.map(\.position)))
    }

    mutating func setPosition(_ position: OrganizingPosition, for id: UUID) {
        guard let index = stages.firstIndex(where: { $0.id == id && $0.status != .done }),
              canAssign(position, to: stages[index]) else { return }
        if stages[index].photograph != nil {
            if OrganizingPosition.visible.contains(position) {
                let x: CGFloat = [.leftBack, .leftFront].contains(position) ? 0.2 : 0.8
                let y: CGFloat = [.leftBack, .rightBack].contains(position) ? 0.58 : 0.8
                let point = CGPoint(x: x, y: y)
                guard validPhotoPoint(point, for: stages[index], pinnedOnly: true) else { return }
                stages[index].destination = point
            } else { stages[index].destination = nil }
        }
        stages[index].position = position
        stages[index].manualPosition = true
        arrange()
    }

    mutating func useSuggestedPosition(for id: UUID) {
        guard let index = stages.firstIndex(where: { $0.id == id && $0.status != .done }) else { return }
        stages[index].manualPosition = false
        arrange()
    }

    private var phasesNeedingWork: Bool { phase == .review && !isFinished }

    // Local, explicit phrases only. Never interpret unknown text as permission to move an item.
    mutating func revisePlan(_ text: String) -> String {
        let parts = text.components(separatedBy: CharacterSet(charactersIn: "，,。；;、\n"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        var notes: [String] = []
        guard !parts.isEmpty else { return "请写下想调整的位置。" }
        let oneGroup = ["今天只整理一组", "只整理一组", "先整理一组", "今天只做一组"]
        let requests = parts.filter { !oneGroup.contains($0) }
        let ordered = requests.filter { !$0.contains("书") } + requests.filter { $0.contains("书") }
        for part in ordered {
            let sides: [OrganizingPosition]
            switch part {
            case "左边不方便拿", "左侧不方便拿", "左边靠窗不方便拿", "左边留空", "左侧留空":
                sides = [.leftFront, .leftBack]
            case "右边不方便拿", "右侧不方便拿", "右边留空", "右侧留空":
                sides = [.rightFront, .rightBack]
            case "没有收纳盒", "不用收纳盒", "没盒子", "收纳盒不能用":
                if stages.contains(where: { $0.position == .tray && $0.manualPosition && $0.status != .done }) {
                    notes.append("有一组手动指定了收纳盒，请先修改这组的位置。")
                    continue
                }
                if confirmed.contains(.tray) { setAvailable(.tray, false) }
                notes.append("接下来的步骤不用收纳盒，已完成的保持不变。")
                continue
            case "不买收纳盒", "不买盒子", "不买新东西":
                notes.append(confirmed.contains(.tray) ? "只用已确认的现有收纳盒，无需购买。" : "不用买收纳盒，按现有位置整理。")
                continue
            case "电脑不要动", "电脑别动", "电脑不动", "电脑和显示器不要移动", "电脑不要移动":
                guard let item = stages.first(where: { $0.group == .equipment && $0.status != .done && !$0.needsReview }) else {
                    notes.append("没有可调整的数码设备组。")
                    continue
                }
                guard !item.manualPosition else {
                    notes.append(item.title + "已手动指定位置，先保留。可在该组恢复建议位置后再调整。")
                    continue
                }
                setPosition(.stay, for: item.id)
                notes.append("数码设备整组留在原位。")
                continue
            case "书每天都用", "书每天都要用", "这些书每天都要用", "书放顺手的位置", "书放近一点":
                guard let books = stages.first(where: { $0.group == .study && $0.status != .done && !$0.needsReview }) else {
                    notes.append("没有可调整的学习资料组。")
                    continue
                }
                guard !books.manualPosition else {
                    notes.append(books.title + "已手动指定位置，先保留。可在该组恢复建议位置后再调整。")
                    continue
                }
                let front: [OrganizingPosition] = books.position == .leftFront ? [.leftFront, .rightFront] : [.rightFront, .leftFront]
                guard let pos = front.first(where: { canAssign($0, to: books) }) else {
                    notes.append("前侧没有可用位置，学习资料保留原方案。")
                    continue
                }
                setPosition(pos, for: books.id)
                notes.append("学习资料放到" + pos.shortName + "。")
                continue
            default:
                notes.append("没能识别「" + part + "」。")
                continue
            }
            if stages.contains(where: { ($0.status == .done || $0.manualPosition) && sides.contains($0.position) }) {
                notes.append("这一侧有已完成或手动指定的摆法，先保留它们。")
            }
            let protected = stages.filter { $0.manualPosition && sides.contains($0.position) }.map(\.position)
            setReserved(sides.filter { !protected.contains($0) }, true)
            notes.append(sides.first == .leftFront ? "新建议避开左侧。" : "新建议避开右侧。")
        }
        if parts.contains(where: { oneGroup.contains($0) }) {
            if let first = pending {
                for i in stages.indices where stages[i].status == .pending && stages[i].id != first.id {
                    stages[i].status = .later
                }
                notes.append("先整理「" + first.title + "」。" + (deferred > 0 ? "其余放到稍后，进度会保存。" : ""))
            } else {
                notes.append("当前没有待整理的组。")
            }
        }
        return notes.joined(separator: "\n")
    }

    mutating func arrange() {
        // Protect actual placements, then explicit edits, then the compatible parts
        // of the saved arrangement. Only the remaining groups get generic suggestions.
        if hasPhotoGuide { arrangePhotoMarks() }
        var placed = Set(stages.filter { $0.status == .done || $0.photograph != nil }.map(\.id))
        var occupied = Set(stages.filter { $0.status == .done || $0.photograph != nil }.map(\.position)).union(fixedZones)
        for index in stages.indices where stages[index].status != .done && stages[index].needsReview && !stages[index].manualPosition {
            stages[index].position = .stay
            placed.insert(stages[index].id)
        }
        for index in stages.indices where !placed.contains(stages[index].id) && stages[index].manualPosition {
            let stage = stages[index]
            if fits(stage.position, stage: stage, occupied: occupied) {
                placed.insert(stage.id)
                occupied.insert(stage.position)
            } else { stages[index].manualPosition = false }
        }
        if let layout = reference?.personalLayout, layout.kind == kind {
            for placement in layout.placements {
                guard let index = stages.firstIndex(where: { $0.group == placement.group }),
                      !placed.contains(stages[index].id),
                      fits(placement.position, stage: stages[index], occupied: occupied) else { continue }
                stages[index].position = placement.position
                placed.insert(stages[index].id)
                occupied.insert(placement.position)
            }
        }
        for step in serviceAdvice?.steps ?? [] {
            guard let index = stages.firstIndex(where: { $0.group == step.group }),
                  !placed.contains(stages[index].id), stages[index].userConfirmed != true,
                  stages[index].observations.allSatisfy({ $0.photo == .original }),
                  fits(step.position, stage: stages[index], occupied: occupied) else { continue }
            stages[index].position = step.position
            placed.insert(stages[index].id)
            occupied.insert(step.position)
        }
        for group in OrganizingGroup.allCases {
            guard let index = stages.firstIndex(where: { $0.group == group && !placed.contains($0.id) }) else { continue }
            let position = proposal(for: stages[index], occupied: occupied)
            stages[index].position = position
            occupied.insert(position)
        }
        let order = (serviceAdvice?.steps ?? []).compactMap { step in
            stages.first { $0.group == step.group && serviceStep(for: $0) != nil }?.id
        }
        // Work on a confirmed move first, then clarify uncertain groups before
        // asking the user to check equipment that can stay where it is.
        func priority(_ stage: OrganizingStage) -> Int {
            if stage.needsReview { return 1 }
            return stage.position == .stay ? 2 : 0
        }
        // A numbered photo guide is stable while following it, including after a pause.
        if hasPhotoGuide && (phase != .preview || focusedStageID != nil || completed > 0 || deferred > 0) { return }
        let freeArea = clearArea
        stages.sort { lhs, rhs in
            if priority(lhs) != priority(rhs) { return priority(lhs) < priority(rhs) }
            if let freeArea, let left = lhs.photograph, let right = rhs.photograph {
                let l = left.photo == .original && left.box.map(freeArea.intersects) == true
                let r = right.photo == .original && right.box.map(freeArea.intersects) == true
                if l != r { return l }
            }
            let lhsOrder = order.firstIndex(of: lhs.id)
            let rhsOrder = order.firstIndex(of: rhs.id)
            if lhsOrder != rhsOrder { return (lhsOrder ?? Int.max) < (rhsOrder ?? Int.max) }
            return (OrganizingGroup.allCases.firstIndex(of: lhs.group) ?? 99) < (OrganizingGroup.allCases.firstIndex(of: rhs.group) ?? 99)
        }
    }

    private func fits(_ position: OrganizingPosition, stage: OrganizingStage, occupied: Set<OrganizingPosition>) -> Bool {
        position == .stay || (possiblePositions.contains(position) && !occupied.contains(position)
            && (position != .hanging || stage.group == .clothes)
            && !stage.observations.contains(where: \.keepsInPlace) && (stage.group != .drinks || safeDrink(position)))
    }

    private var fixedZones: Set<OrganizingPosition> {
        let anchors = stages.flatMap(\.observations).filter { $0.keepsInPlace && $0.photo == .original }.compactMap(\.box)
        let centers: [(OrganizingPosition, CGPoint)] = [
            (.leftBack, CGPoint(x: 0.22, y: 0.26)), (.rightBack, CGPoint(x: 0.78, y: 0.26)),
            (.leftFront, CGPoint(x: 0.22, y: 0.72)), (.rightFront, CGPoint(x: 0.78, y: 0.72))
        ]
        return Set(centers.compactMap { position, point in anchors.contains { $0.contains(point) } ? position : nil })
    }

    private func proposal(for stage: OrganizingStage, occupied: Set<OrganizingPosition>) -> OrganizingPosition {
        if stage.observations.contains(where: \.keepsInPlace) { return .stay }
        let group = stage.group
        if [.plants, .sorting, .bin].contains(group) { return .stay }
        let preference = reference?.preference
        if group == .drinks {
            // A bottle can stay where it is while the user checks its distance from electronics.
            let safe = OrganizingPosition.visible.filter { possiblePositions.contains($0) && safeDrink($0) && !occupied.contains($0) }
            return safe.first ?? .stay
        }
        var preferred: [OrganizingPosition] = []
        if group == .clothes && kind == .wardrobe { preferred.append(.hanging) }
        if preference == .shelf && [.study, .care, .daily, .storage].contains(group) { preferred.append(.shelf) }
        if preference == .grouped && [.daily, .storage].contains(group) { preferred.append(.tray) }
        if [.daily, .storage, .clothes].contains(group) { preferred += [.tray, .drawer] }
        let usual: OrganizingPosition = switch group {
        case .study, .clothes: .leftBack
        case .care, .storage, .equipment: .rightBack
        case .daily: .leftFront
        case .plants, .sorting, .bin: .stay
        case .drinks, .other: .rightFront
        }
        if preference == .visible && [.care, .daily, .clothes].contains(group) {
            preferred += [.rightFront, .leftFront]
        }
        preferred += [usual, usual.oppositeSide]
        preferred += OrganizingPosition.visible
        return preferred.first { possiblePositions.contains($0) && !occupied.contains($0) } ?? .stay
    }

    private func safeDrink(_ position: OrganizingPosition) -> Bool {
        if position == .stay { return true }
        guard OrganizingPosition.visible.contains(position) else { return false }
        let devices = stages.filter { $0.group == .equipment }.flatMap(\.observations).compactMap(\.box)
        if devices.isEmpty { return position == .rightBack || position == .leftBack }
        // A very wide or central device leaves no confidently usable side.
        let leftClear = devices.allSatisfy { $0.minX >= 0.38 }
        let rightClear = devices.allSatisfy { $0.maxX <= 0.62 }
        return position == .leftBack ? leftClear : position == .rightBack && rightClear
    }

    struct PlacementAdaptation: Identifiable, Equatable {
        var group: OrganizingGroup
        var title: String
        var previous: OrganizingPosition
        var current: OrganizingPosition?
        var reason: Reason
        var id: OrganizingGroup { group }
        enum Reason: Equatable { case reused, differentKind, unavailable, constrained, missing, changed }
    }

    var placementAdaptations: [PlacementAdaptation] {
        guard let layout = reference?.personalLayout else { return [] }
        return layout.placements.map { placement in
            let stage = stages.first { $0.group == placement.group && !$0.needsReview }
            let previous = placement.position
            let reason: PlacementAdaptation.Reason
            if stage == nil { reason = .missing }
            else if layout.kind != kind { reason = .differentKind }
            else if stage?.position == previous { reason = .reused }
            else if !possiblePositions.contains(previous) { reason = .unavailable }
            else if let stage, !fits(previous, stage: stage, occupied: fixedZones),
                        !stage.manualPosition, stage.status != .done { reason = .constrained }
            else { reason = .changed }
            return .init(group: placement.group, title: stage?.title ?? placement.title,
                         previous: previous, current: stage?.position, reason: reason)
        }
    }

    var adaptation: String? {
        guard let reference else { return nil }
        if let personal = reference.personalLayout {
            if personal.kind != kind {
                return "收藏来自\(personal.kind.rawValue)，这次整理的是\(kind.rawValue)。先沿用摆放偏好，再按这次的空间安排。"
            }
            let comparisons = placementAdaptations
            let priorities: [PlacementAdaptation.Reason] = [.unavailable, .constrained, .changed, .reused]
            var lines: [String] = []
            for reason in priorities {
                guard let example = comparisons.first(where: {
                    $0.reason == reason && !(reason == .reused && $0.current == .stay)
                }) else { continue }
                if let current = example.current {
                    switch reason {
                    case .reused:
                        lines.append("沿用你的摆法：\(example.title)继续\(current == .stay ? "留在原位" : "放在\(current.shortName)")。")
                    case .unavailable:
                        let location = example.previous.shortName
                        let why = example.previous.needsConfirmation ? "\(location)还没确认有空位" : "\(location)在这处没有空位"
                        lines.append("\(example.title)：这次\(why)，先\(current == .stay ? "留在原位" : "放\(current.shortName)")。")
                    case .constrained, .changed:
                        lines.append("\(example.title)：从\(example.previous.shortName)调整为\(current.shortName)，以这处的实际摆放为准。")
                    default: break
                    }
                }
                if lines.count >= 2 { break }
            }
            if lines.isEmpty, let candidate = stages.first(where: { stage in
                stage.needsReview && personal.placements.contains { $0.group == stage.group && $0.position != .stay }
            }), let old = personal.placements.first(where: { $0.group == candidate.group }) {
                return "上次把\(old.title)放在\(old.position.shortName)。这张照片里还看不准，确认是同一组再安排。"
            }
            if lines.isEmpty, let group = comparisons.first(where: { $0.reason == .reused }) {
                return "\(group.title)保留原位。其他组还没有能直接沿用的位置，可以调整摆放偏好。"
            }
            return lines.isEmpty ? "暂时没有确认到对应的物品组。可以先整理已看清的物品，再决定借鉴哪些摆法。" : lines.joined(separator: "\n")
        }
        if usedImageReference, let advice = serviceAdvice, !advice.steps.isEmpty {
            // A reference summary may describe multiple groups, including removed ones.
            let unchanged = advice.steps.allSatisfy { step in
                stages.contains { stage in
                    guard stage.group == step.group, stage.position == step.position else { return false }
                    // A review prompt may describe an untouched, uncertain group. Keep
                    // its placement action disabled until the user confirms the group.
                    if stage.needsReview {
                        return step.position == .stay && stage.status == .pending && !stage.manualPosition
                            && stage.observations.allSatisfy { $0.photo == .original }
                    }
                    return serviceStep(for: stage) != nil
                }
            }
            if unchanged, let detail = advice.reference, !detail.isEmpty { return detail }
            let current = stages.filter { !$0.needsReview && serviceStep(for: $0) == nil }
            let examples = current.isEmpty ? stages.filter { !$0.needsReview } : current
            let lines = examples.prefix(2).map { stage in
                stage.title + (stage.position == .stay ? "留在原位" : "放在" + stage.position.shortName)
            }
            if lines.isEmpty { return "先核对照片里的物品，再按参考图安排位置。" }
            return "按当前空间调整后，" + lines.joined(separator: "，") + "。"
        }
        if serviceAdvice?.referenceSource == .unreadable && reference.preference == nil {
            return "参考图里的摆法还看不清。可以换一张图，或选择想借鉴的摆法。"
        }
        switch reference.preference {
        case .shelf:
            if let stage = stages.first(where: { $0.position == .shelf }) {
                return "让\(stage.title)集中在已确认的层位，前排留给常用物。"
            }
            return "参考里的层位还没确认。先把同类靠边集中，保留中间操作区。"
        case .clear: return "借用中间留白的摆法，把可移动的小组靠边放，中间留给操作。"
        case .visible: return "借用常用物朝外的摆法，让每天用的东西看得见、放得回。"
        case .grouped: return "借用同类集中摆法，把小物归组，已有收纳盒能用时再放进去。"
        case nil: return "参考已保存。可以点开选择想借鉴的摆法，当前方案先按实拍安排。"
        }
    }

    var reusableLayout: SavedArrangement {
        // Reusable templates describe categories, never pixel coordinates from another photo.
        var seen = Set<OrganizingGroup>()
        return .init(kind: kind, placements: stages.filter { $0.status == .done && seen.insert($0.group).inserted }.map {
            .init(group: $0.group, position: $0.position, alias: $0.alias)
        }, preference: reference?.preference ?? .grouped, shelfSlot: shelfSlot, surface: surface)
    }
}

struct PlanRevisionUndo {
    private let before: OrganizingSession
    private let applied: OrganizingSession

    init(before: OrganizingSession, applied: OrganizingSession) {
        self.before = before
        self.applied = applied
    }

    func previous(ifUnchanged current: OrganizingSession) -> OrganizingSession? {
        current == applied && before != applied ? before : nil
    }
}
