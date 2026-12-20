import Foundation

enum HabitatKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case dorm, workspace, home

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dorm: "宿舍"
        case .workspace: "工位"
        case .home: "家庭房间"
        }
    }

    var subtitle: String {
        switch self {
        case .dorm: "从自己生活的一角开始"
        case .workspace: "为工作和日常留出位置"
        case .home: "慢慢搭出熟悉的家"
        }
    }

    var symbol: String {
        switch self {
        case .dorm: "bed.double"
        case .workspace: "desktopcomputer"
        case .home: "house"
        }
    }
}

enum HomeStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case apartment, flat, loft

    var id: String { rawValue }

    var title: String {
        switch self {
        case .apartment: "公寓"
        case .flat: "大平层"
        case .loft: "Loft"
        }
    }
}

enum RoomKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case bedroom, living, kitchen, bathroom, balcony, dining, hall, workspace, custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .bedroom: "卧室"
        case .living: "客厅"
        case .kitchen: "厨房"
        case .bathroom: "卫生间"
        case .balcony: "阳台"
        case .dining: "就餐茶桌"
        case .hall: "玄关"
        case .workspace: "工作区"
        case .custom: "自定义空间"
        }
    }

    var symbol: String {
        switch self {
        case .bedroom: "bed.double"
        case .living: "sofa"
        case .kitchen: "fork.knife"
        case .bathroom: "shower"
        case .balcony: "sun.max"
        case .dining: "table.furniture"
        case .hall: "door.left.hand.open"
        case .workspace: "desktopcomputer"
        case .custom: "square.dashed"
        }
    }
}

/// Coordinates describe a schematic grid, never a measurement in metres.
struct RoomUnit: Identifiable, Codable, Equatable, Sendable {
    var id: UUID
    var name: String
    var kind: RoomKind
    var floorID: UUID
    var x: Int
    var y: Int
    var width: Int
    var depth: Int

    init(
        id: UUID = UUID(),
        name: String,
        kind: RoomKind,
        floorID: UUID,
        x: Int,
        y: Int,
        width: Int,
        depth: Int
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.floorID = floorID
        self.x = x
        self.y = y
        self.width = width
        self.depth = depth
    }
}

struct FloorUnit: Identifiable, Codable, Equatable, Sendable {
    var id: UUID
    var name: String

    init(id: UUID = UUID(), name: String) {
        self.id = id
        self.name = name
    }
}

struct HabitatLayout: Codable, Equatable, Sendable {
    var rooms: [RoomUnit]
    var floors: [FloorUnit]
    var scene: SceneConfiguration? = nil
    var furniture: [FurniturePlacement]? = nil

    /// Empty and partially built floors are valid; malformed references and geometry are not.
    var isValid: Bool {
        let floorIDs = Set(floors.map(\.id))
        guard scene?.isValid ?? true,
              !floors.isEmpty,
              floorIDs.count == floors.count,
              Set(rooms.map(\.id)).count == rooms.count else { return false }
        // Check every rectangle before overlap checks inspect any neighbour's extents.
        guard rooms.allSatisfy({ room in
            floorIDs.contains(room.floorID) && RoomGeometry.validate(room, rooms: [])
        }) else { return false }
        guard rooms.allSatisfy({ RoomGeometry.validate($0, rooms: rooms) }) else { return false }
        let placements = furniture ?? []
        guard Set(placements.map(\.id)).count == placements.count else { return false }
        return placements.allSatisfy { placement in
            guard placement.validSections, let room = rooms.first(where: { $0.id == placement.roomID }) else { return false }
            return FurnitureGeometry.validate(placement, room: room, placements: placements)
        }
    }

    /// Each saved habitat owns its identities, including every floor reference.
    func freshCopy() -> HabitatLayout {
        var floorIDs: [UUID: UUID] = [:]
        let copiedFloors = floors.map { floor in
            let newID = UUID()
            floorIDs[floor.id] = newID
            return FloorUnit(id: newID, name: floor.name)
        }
        var roomIDs: [UUID: UUID] = [:]
        let copiedRooms = rooms.map { room in
            var copy = room
            copy.id = UUID()
            roomIDs[room.id] = copy.id
            // Preserve a dangling reference as dangling instead of inventing a floor.
            copy.floorID = floorIDs[room.floorID] ?? room.floorID
            return copy
        }
        let copiedFurniture = furniture.map { placements in
            placements.map { placement in
                var copy = placement
                copy.id = UUID()
                copy.roomID = roomIDs[placement.roomID] ?? placement.roomID
                return copy
            }
        }
        return HabitatLayout(rooms: copiedRooms, floors: copiedFloors, scene: scene, furniture: copiedFurniture)
    }
}

enum RoomGeometry {
    static let gridLimit = 40
    static let minimumDimension = 2
    static let maximumDimension = 12

    static func overlaps(_ room: RoomUnit, rooms: [RoomUnit]) -> Bool {
        guard room.width > 0, room.depth > 0 else { return false }
        return rooms.contains { other in
            guard other.id != room.id, other.floorID == room.floorID,
                  other.width > 0, other.depth > 0 else { return false }
            return room.x < upperEdge(other.x, length: other.width)
                && upperEdge(room.x, length: room.width) > other.x
                && room.y < upperEdge(other.y, length: other.depth)
                && upperEdge(room.y, length: room.depth) > other.y
        }
    }

    static func validate(_ room: RoomUnit, rooms: [RoomUnit]) -> Bool {
        guard (minimumDimension...maximumDimension).contains(room.width),
              (minimumDimension...maximumDimension).contains(room.depth),
              room.x >= 0, room.y >= 0,
              room.x <= gridLimit - room.width,
              room.y <= gridLimit - room.depth else { return false }
        return !overlaps(room, rooms: rooms)
    }

    static func firstAvailable(kind: RoomKind, floorID: UUID, rooms: [RoomUnit]) -> RoomUnit? {
        let size: (width: Int, depth: Int)
        switch kind {
        case .bedroom: size = (7, 6)
        case .living: size = (8, 7)
        case .kitchen: size = (5, 4)
        case .bathroom: size = (3, 3)
        case .balcony: size = (5, 2)
        case .dining: size = (5, 4)
        case .hall: size = (4, 3)
        case .workspace: size = (6, 4)
        case .custom: size = (5, 5)
        }
        let names = Set(rooms.filter { $0.floorID == floorID }.map(\.name))
        var name = kind.title
        var suffix = 2
        while names.contains(name) {
            name = "\(kind.title) \(suffix)"
            suffix += 1
        }
        var candidate = RoomUnit(
            name: name, kind: kind, floorID: floorID,
            x: 0, y: 0, width: size.width, depth: size.depth
        )
        for y in 0...(gridLimit - size.depth) {
            for x in 0...(gridLimit - size.width) {
                candidate.x = x
                candidate.y = y
                if validate(candidate, rooms: rooms) { return candidate }
            }
        }
        return nil
    }

    private static func upperEdge(_ coordinate: Int, length: Int) -> Int {
        let result = coordinate.addingReportingOverflow(length)
        return result.overflow ? Int.max : result.partialValue
    }
}

extension HabitatLayout {
    func placements(in rooms: [RoomUnit]) -> [FurniturePlacement] {
        let visible = Set(rooms.map(\.id))
        return (furniture ?? []).filter { visible.contains($0.roomID) }
    }
}
