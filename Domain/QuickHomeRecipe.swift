import Foundation

/// The few choices needed to create a first, freely editable arrangement.
struct QuickHomeRecipe: Codable, Equatable, Sendable {
    var kind: HabitatKind = .home
    var style: HomeStyle = .apartment
    var bedrooms: Int = 2
    var livingRooms: Int = 1
    var bathrooms: Int = 1
    var dormCapacity: Int = 4
    var bedStyle: DormBedStyle = .loftDesk
    var selectedSpot: Int = 1
    var workspaceStyle: WorkspaceStyle = .islandFour
    var desktopShape: DesktopShape? = nil
    var desktopScreen: DesktopScreen? = nil
    var includesBalcony: Bool = false
    var includesDining: Bool = false
    var includesEntry: Bool = false
    private static let originInset = 6

    var sceneConfiguration: SceneConfiguration? {
        guard kind != .home else { return nil }
        return SceneConfiguration(
            kind: kind, dormCapacity: dormCapacity, bedStyle: bedStyle,
            selectedSpot: selectedSpot, workspaceStyle: workspaceStyle,
            desktopShape: desktopShape, desktopScreen: desktopScreen
        )
    }

    /// A recipe has a stable template ID; each generation owns fresh room/floor IDs.
    func makeTemplate() -> SpaceTemplate {
        let lower = FloorUnit(name: "一层")
        switch kind {
        case .dorm:
            let scene = SceneConfiguration(
                kind: .dorm, dormCapacity: dormCapacity, bedStyle: bedStyle, selectedSpot: selectedSpot
            )
            let deskName: String
            switch scene.bedStyle {
            case .loftDesk: deskName = "床下书桌"
            case .bunk: deskName = "书桌一角"
            case .single: deskName = "我的书桌"
            }
            return SpaceTemplate(
                id: "recipe.dorm.\(scene.dormCapacity).\(scene.bedStyle.rawValue).\(scene.selectedSpot)",
                title: scene.focusTitle, subtitle: scene.summary,
                kind: .dorm, homeStyle: nil,
                layout: HabitatLayout(
                    rooms: arranged([
                        RoomSeed(name: "我的床位", kind: .bedroom, width: 6, depth: 4),
                        RoomSeed(name: deskName, kind: .workspace, width: 6, depth: 4),
                        RoomSeed(name: "床边墙面", kind: .custom, width: 6, depth: 2),
                        RoomSeed(name: "衣柜一角", kind: .custom, width: 3, depth: 4)
                    ], on: lower.id),
                    floors: [lower], scene: scene
                )
            )
        case .workspace:
            let scene = SceneConfiguration(
                kind: .workspace, selectedSpot: selectedSpot, workspaceStyle: workspaceStyle,
                desktopShape: desktopShape, desktopScreen: desktopScreen
            )
            return SpaceTemplate(
                id: "recipe.workspace.\(scene.workspaceStyle.rawValue).\(scene.selectedSpot)",
                title: scene.focusTitle, subtitle: scene.summary,
                kind: .workspace, homeStyle: nil,
                layout: HabitatLayout(
                    rooms: arranged([
                        RoomSeed(name: "我的桌面", kind: .workspace, width: 7, depth: 4),
                        RoomSeed(name: "桌边收纳", kind: .custom, width: 3, depth: 4),
                        RoomSeed(name: "桌边墙面", kind: .custom, width: 7, depth: 2)
                    ], on: lower.id),
                    floors: [lower], scene: scene
                )
            )
        case .home:
            let bedroomCount = min(4, max(0, bedrooms))
            let livingCount = min(3, max(0, livingRooms))
            let bathroomCount = min(3, max(0, bathrooms))
            let upper = style == .loft ? FloorUnit(name: "二层") : nil
            var shared: [RoomSeed] = []
            var sleeping: [RoomSeed] = []

            for index in 0..<livingCount {
                shared.append(RoomSeed(name: ["客厅", "餐厅", "起居厅"][index], kind: .living, width: 8, depth: 7))
            }
            for index in 0..<bedroomCount {
                let name = bedroomCount == 1 ? "卧室" : (index == 0 ? "主卧" : "卧室 \(index + 1)")
                sleeping.append(RoomSeed(name: name, kind: .bedroom, width: 6, depth: 6))
            }
            if bedroomCount + livingCount > 0 {
                shared.append(RoomSeed(name: "厨房", kind: .kitchen, width: 4, depth: 4))
            }
            for index in 0..<bathroomCount {
                shared.append(RoomSeed(name: bathroomCount == 1 ? "卫生间" : "卫生间 \(index + 1)", kind: .bathroom, width: 3, depth: 3))
            }

            var rooms: [RoomUnit]
            if let upper {
                rooms = arranged(shared, on: lower.id) + arranged(sleeping, on: upper.id)
            } else {
                // Larger modules first leaves compact, usable gaps for the smaller ones.
                let living = shared.filter { $0.kind == .living }
                let utility = shared.filter { $0.kind != .living }
                rooms = arranged(living + sleeping + utility, on: lower.id)
            }
            // Keep the saved family-puzzle arrangement intact. Optional corners
            // fill a free position rather than changing the original modules.
            let extras: [(Bool, RoomSeed)] = [
                (includesBalcony, RoomSeed(name: "阳台", kind: .balcony, width: 5, depth: 2)),
                (includesDining, RoomSeed(name: "就餐茶桌", kind: .dining, width: 5, depth: 4)),
                (includesEntry, RoomSeed(name: "玄关鞋柜区", kind: .hall, width: 4, depth: 3))
            ]
            for (included, seed) in extras where included {
                if let room = optionalCorner(seed, on: lower.id, rooms: rooms) { rooms.append(room) }
            }
            let extraID = "\(includesBalcony ? 1 : 0)\(includesDining ? 1 : 0)\(includesEntry ? 1 : 0)"
            return SpaceTemplate(
                id: "recipe.home.\(style.rawValue).\(bedroomCount).\(livingCount).\(bathroomCount).\(extraID)",
                title: "\(bedroomCount)室\(livingCount)厅\(bathroomCount)卫",
                subtitle: "大小和位置，拖一拖就好",
                kind: .home, homeStyle: style,
                layout: HabitatLayout(rooms: rooms, floors: [lower] + (upper.map { [$0] } ?? []))
            )
        }
    }

    private struct RoomSeed {
        let name: String
        let kind: RoomKind
        let width: Int
        let depth: Int
    }

    private func optionalCorner(_ seed: RoomSeed, on floorID: UUID, rooms: [RoomUnit]) -> RoomUnit? {
        var candidate = RoomUnit(
            name: seed.name, kind: seed.kind, floorID: floorID,
            x: Self.originInset, y: Self.originInset, width: seed.width, depth: seed.depth
        )
        for y in Self.originInset...(RoomGeometry.gridLimit - seed.depth - Self.originInset) {
            for x in Self.originInset...(RoomGeometry.gridLimit - seed.width - Self.originInset) {
                candidate.x = x
                candidate.y = y
                let breathingSpace = rooms.filter { $0.floorID == floorID }.allSatisfy { other in
                    candidate.x + candidate.width < other.x || other.x + other.width < candidate.x ||
                    candidate.y + candidate.depth < other.y || other.y + other.depth < candidate.y
                }
                if breathingSpace && RoomGeometry.validate(candidate, rooms: rooms) { return candidate }
            }
        }
        // The bounded recipes leave ample room; retain a safe fallback for future templates.
        guard var fallback = RoomGeometry.firstAvailable(kind: seed.kind, floorID: floorID, rooms: rooms) else { return nil }
        fallback.name = seed.name
        return fallback
    }

    private func arranged(_ seeds: [RoomSeed], on floorID: UUID) -> [RoomUnit] {
        var rooms: [RoomUnit] = []
        for seed in seeds {
            var room = RoomUnit(
                name: seed.name, kind: seed.kind, floorID: floorID,
                x: 0, y: 0, width: seed.width, depth: seed.depth
            )
            // A narrow, deterministic pack keeps the miniature readable on a phone.
            // The single-cell breathing space also makes each module easy to grab.
            placement: for y in 0...(RoomGeometry.gridLimit - room.depth) {
                for x in 0...(17 - room.width) {
                    room.x = x
                    room.y = y
                    let hasBreathingSpace = rooms.allSatisfy { other in
                        room.x + room.width < other.x || other.x + other.width < room.x ||
                        room.y + room.depth < other.y || other.y + other.depth < room.y
                    }
                    if hasBreathingSpace {
                        rooms.append(room)
                        break placement
                    }
                }
            }
        }
        // Start away from the logical boundary so the first gesture can move
        // towards any side of the miniature without immediately being rejected.
        return rooms.map { room in
            var inset = room
            inset.x += Self.originInset
            inset.y += Self.originInset
            return inset
        }
    }
}
