import Foundation

enum FurnitureKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case wardrobe, cabinet, desk, table, shelf, bed, sofa, bedside, shoes

    var id: String { rawValue }

    var title: String {
        switch self {
        case .wardrobe: "衣柜"
        case .bedside: "床头柜"
        case .shoes: "鞋柜"
        case .cabinet: "收纳柜"
        case .desk: "书桌"
        case .table: "餐桌"
        case .shelf: "置物架"
        case .bed: "床"
        case .sofa: "沙发"
        }
    }

    var symbol: String {
        switch self {
        case .wardrobe: "cabinet.fill"
        case .bedside: "square.split.1x2"
        case .shoes: "shoe.2"
        case .cabinet: "cabinet"
        case .desk: "desktopcomputer"
        case .table: "table.furniture"
        case .shelf: "books.vertical"
        case .bed: "bed.double"
        case .sofa: "sofa"
        }
    }

    // Schematic floor units, not physical measurements.
    var width: Double {
        switch self {
        case .wardrobe, .desk, .table: 2
        case .cabinet, .shelf, .shoes: 1.5
        case .bedside: 1
        case .bed: 2
        case .sofa: 2.5
        }
    }

    var depth: Double {
        switch self {
        case .wardrobe: 0.9
        case .cabinet, .bedside: 0.8
        case .shoes: 0.66
        case .desk, .table: 1.2
        case .shelf: 0.65
        case .bed: 2.7
        case .sofa: 1.2
        }
    }
}

struct FurniturePlacement: Identifiable, Codable, Equatable, Sendable {
    var id: UUID
    var roomID: UUID
    var kind: FurnitureKind
    var name: String
    var x: Double
    var z: Double
    var rotation: Int
    var storageSections: [FurnitureSection]? = nil

    var sections: [FurnitureSection] {
        storageSections ?? StorageSlot.slots(for: kind).map { FurnitureSection(id: $0, name: $0.title) }
    }
    func title(for slot: StorageSlot) -> String {
        sections.first { $0.id == slot }?.name ?? slot.title
    }

    func drawerTitle(_ drawer: DeskDrawer) -> String {
        title(for: drawer == .upper ? .deskUpper : .deskLower)
    }

    var validSections: Bool {
        let entries = sections
        let keys = Set(entries.map(\.id))
        let standard = Set(StorageSlot.slots(for: kind))
        return Set(entries.map { InventoryRecord.normalized($0.name) }).count == entries.count &&
            keys.count == entries.count && keys.isSuperset(of: standard) &&
            entries.allSatisfy { ($0.id.isCustom || standard.contains($0.id)) && !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.name.count <= 40 }
    }

    init(id: UUID = UUID(), roomID: UUID, kind: FurnitureKind, name: String? = nil,
         x: Double, z: Double, rotation: Int = 0) {
        self.id = id
        self.roomID = roomID
        self.kind = kind
        self.name = name ?? kind.title
        self.x = x
        self.z = z
        self.rotation = rotation
    }

    var width: Double { rotation.isMultiple(of: 2) ? kind.width : kind.depth }
    var depth: Double { rotation.isMultiple(of: 2) ? kind.depth : kind.width }
}

enum FurnitureGeometry {
    private static let clearance = 0.04

    static func validate(_ placement: FurniturePlacement, room: RoomUnit, placements: [FurniturePlacement]) -> Bool {
        guard room.id == placement.roomID, room.width > 0, room.depth > 0,
              placement.x.isFinite, placement.z.isFinite,
              (0...3).contains(placement.rotation),
              placement.x - placement.width / 2 >= -0.00001,
              placement.z - placement.depth / 2 >= -0.00001,
              placement.x + placement.width / 2 <= Double(room.width) + 0.00001,
              placement.z + placement.depth / 2 <= Double(room.depth) + 0.00001 else { return false }
        return !placements.contains { other in
            guard other.roomID == placement.roomID, other.id != placement.id else { return false }
            return abs(other.x - placement.x) < (other.width + placement.width) / 2 + clearance
                && abs(other.z - placement.z) < (other.depth + placement.depth) / 2 + clearance
        }
    }

    static func firstAvailable(kind: FurnitureKind, room: RoomUnit, placements: [FurniturePlacement], facing: Int? = nil) -> FurniturePlacement? {
        guard room.width > 0, room.depth > 0 else { return nil }
        let existingNames = Set(placements.filter { $0.roomID == room.id }.map(\.name))
        var name = kind.title
        var suffix = 2
        while existingNames.contains(name) { name = "\(kind.title) \(suffix)"; suffix += 1 }
        var candidate = FurniturePlacement(roomID: room.id, kind: kind, name: name, x: 0, z: 0)
        // Try both footprints; narrow rooms can still accept a turned desk.
        for turn in (facing.map { [$0] } ?? [0, 1]) {
            candidate.rotation = turn
            guard candidate.width <= Double(room.width), candidate.depth <= Double(room.depth) else { continue }
            for z in stride(from: candidate.depth / 2, through: Double(room.depth) - candidate.depth / 2, by: 0.25) {
                for x in stride(from: candidate.width / 2, through: Double(room.width) - candidate.width / 2, by: 0.25) {
                    candidate.x = x; candidate.z = z
                    if validate(candidate, room: room, placements: placements) { return candidate }
                }
            }
        }
        return nil
    }

    static func moved(_ placement: FurniturePlacement, x: Double, z: Double, room: RoomUnit,
                      placements: [FurniturePlacement]) -> FurniturePlacement? {
        var candidate = placement
        candidate.x = x; candidate.z = z
        return validate(candidate, room: room, placements: placements) ? candidate : nil
    }

    static func rotated(_ placement: FurniturePlacement, room: RoomUnit,
                        placements: [FurniturePlacement]) -> FurniturePlacement? {
        var candidate = placement
        candidate.rotation = (placement.rotation + 1) % 4
        return validate(candidate, room: room, placements: placements) ? candidate : nil
    }
}

struct FurnitureSection: Identifiable, Codable, Equatable, Sendable {
    var id: StorageSlot
    var name: String
}
