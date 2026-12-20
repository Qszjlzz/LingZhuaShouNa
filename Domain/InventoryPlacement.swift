import Foundation
import SwiftData

/// Test and demo sessions must not change the primary account's settings or drafts.
enum NestLocal {
    // A room preview may exercise settings, backups and drafts as well as SwiftData.
    // Keep its data outside both the app account and the persistent UI test account.
    static let roomPreview: Bool = {
        #if DEBUG && targetEnvironment(simulator)
        let process = ProcessInfo.processInfo
        return (process.arguments.contains("--ui-testing") && process.arguments.contains("--preview-room-directory"))
            || process.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
        #else
        return false
        #endif
    }()
    private static let previewDirectory = URL.temporaryDirectory
        .appending(path: "RoomPreview-" + UUID().uuidString, directoryHint: .isDirectory)

    static var testing: Bool {
        #if DEBUG
        let process = ProcessInfo.processInfo
        return roomPreview || process.arguments.contains("--ui-testing") || process.environment["XCTestConfigurationFilePath"] != nil
        #else
        return false
        #endif
    }
    static func key(_ name: String) -> String {
        if roomPreview { return name + ".roomPreview" }
        return testing ? name + ".test" : name
    }
    static var directory: URL {
        if roomPreview { return previewDirectory }
        return testing ? URL.applicationSupportDirectory.appending(path: "UITesting", directoryHint: .isDirectory) : .applicationSupportDirectory
    }
    static var recovery: URL { directory.appending(path: "Recovery", directoryHint: .isDirectory) }
    static var nickname: String { key("nest.profile.name") }
    static var avatar: String { key("nest.profile.avatar") }
    static var theme: String { key("nest.appearance") }
    static var categories: String { key("nest.categories") }
}

/// A target remains separate from the observed position until the user confirms the move.
struct InventoryPlacement: Codable, Equatable, Identifiable {
    var habitat: UUID?
    var room: UUID?
    var furniture: UUID?
    var slot: StorageSlot?
    var location = ""
    var id: String { [habitat?.uuidString, room?.uuidString, furniture?.uuidString, slot?.rawValue, location].compactMap { $0 }.joined(separator: "/") }
    var isEmpty: Bool { habitat == nil && location.isEmpty }

    /// Linked labels are derived and can be refreshed independently of an actual move.
    func isSamePlace(as other: InventoryPlacement) -> Bool {
        guard habitat == other.habitat, room == other.room, furniture == other.furniture, slot == other.slot else { return false }
        return habitat != nil || location.trimmingCharacters(in: .whitespacesAndNewlines) ==
            other.location.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func resolved(in homes: [HabitatRecord]) -> InventoryPlacement? {
        guard let habitat else { return room == nil && furniture == nil && slot == nil ? self : nil }
        guard let home = homes.first(where: { $0.id == habitat }),
              let layout = try? home.decodedLayout(),
              let area = layout.rooms.first(where: { $0.id == room }) else { return nil }
        var value = self
        value.location = home.name + " · " + area.name
        if let furniture {
            guard let unit = layout.furniture?.first(where: { $0.id == furniture && $0.roomID == area.id }) else { return nil }
            value.location += " · " + unit.name
            if let slot {
                guard let section = unit.sections.first(where: { $0.id == slot }) else { return nil }
                value.location += " · " + section.name
            }
        } else if slot != nil { return nil }
        return value
    }

    func commit(to item: InventoryRecord, planOnly: Bool = false) throws {
        if planOnly {
            item.plannedLocationData = isEmpty ? nil : try JSONEncoder().encode(self)
        } else {
            item.habitatID = habitat
            item.roomID = room
            item.furnitureID = furniture
            item.storageSlot = slot
            item.location = location
            item.placementStatusRaw = isEmpty ? "pending" : "stored"
            item.plannedLocationData = nil
        }
        item.updatedAt = Date()
    }
}

extension InventoryRecord {
    var placement: InventoryPlacement {
        InventoryPlacement(habitat: habitatID, room: roomID, furniture: furnitureID,
                           slot: storageSlot, location: location)
    }
    var plannedLocation: InventoryPlacement? {
        plannedLocationData.flatMap { try? JSONDecoder().decode(InventoryPlacement.self, from: $0) }
    }
    static func normalized(_ name: String) -> String {
        name.folding(options: [.caseInsensitive, .widthInsensitive, .diacriticInsensitive], locale: Locale(identifier: "zh-Hans"))
            .filter { !$0.isWhitespace }
    }
    func matches(_ name: String) -> Bool {
        Self.normalized(self.name) == Self.normalized(name)
    }
}

enum ItemState: String, CaseIterable {
    case inUse = "在用", lent = "借出", repair = "待修", idle = "闲置", archived = "已归档"
}

struct ItemDraft: Codable, Identifiable, Equatable {
    var id = UUID()
    var name = ""
    var category = ""
    var note = ""
    var image: Data?
    var placement = InventoryPlacement()
    var capture: UUID?
    var originalPhoto: Data?
    var edited: UUID?
    var created = Date()
}

/// Local, user-requested drafts are written atomically. A failed save never clears the draft.
enum NestDrafts {
    static func folder(_ kind: String) -> URL {
        NestLocal.directory.appending(path: "Drafts", directoryHint: .isDirectory)
            .appending(path: kind, directoryHint: .isDirectory)
    }
    static func save<T: Encodable>(_ draft: T, id: UUID, kind: String) throws {
        let url = folder(kind)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try JSONEncoder().encode(draft).write(to: url.appending(path: id.uuidString + ".json"), options: [.atomic, .completeFileProtection])
    }
    static func read<T: Decodable>(_ type: T.Type, kind: String) -> [T] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder(kind), includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.compactMap { url in
            try? JSONDecoder().decode(type, from: Data(contentsOf: url))
        }
    }
    static func remove(_ id: UUID, kind: String) throws {
        let url = folder(kind).appending(path: id.uuidString + ".json")
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }
}
