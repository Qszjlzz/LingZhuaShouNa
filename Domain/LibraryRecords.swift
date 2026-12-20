import Foundation
import SwiftData
import ImageIO
import UIKit

@Model
final class InspirationRecord {
    var id: UUID
    var title: String
    var sourceURL: String
    var note: String
    @Attribute(.externalStorage) var imageData: Data?
    var createdAt: Date
    var author: String? = nil
    var originalText: String? = nil
    var tagsText: String? = nil
    var mediaRaw: String? = nil
    var reactionsText: String? = nil
    var previewStatus: String? = nil
    var resolvedURL: String? = nil
    var importToken: UUID? = nil
    var organizingTaskData: Data? = nil
    var organizingFurnitureID: UUID? = nil
    var organizingHabitatID: UUID? = nil
    var organizingAwardedAt: Date? = nil
    var arrangementData: Data? = nil

    var updatedAt: Date? = nil
    @Attribute(.externalStorage) var additionalImagesData: Data? = nil

    var images: [Data] {
        get { (imageData.map { [$0] } ?? []) + ((additionalImagesData.flatMap { try? JSONDecoder().decode([Data].self, from: $0) }) ?? []) }
        set {
            imageData = newValue.first
            additionalImagesData = newValue.count > 1 ? try? JSONEncoder().encode(Array(newValue.dropFirst().prefix(19))) : nil
        }
    }
    var tags: [String] { InspirationInput.tags(tagsText ?? "") }
    var savedArrangement: SavedArrangement? { arrangementData.flatMap(SavedArrangement.read) }
    var platform: String {
        if savedArrangement != nil { return "我的摆法" }
        let host = LibraryLink.normalizedURL(sourceURL)?.host?.lowercased() ?? ""
        if host == "xhslink.com" || host.hasSuffix(".xhslink.com") || host == "xiaohongshu.com" || host.hasSuffix(".xiaohongshu.com") { return "小红书" }
        return host.isEmpty ? "图文收藏" : host
    }

    init(title: String, sourceURL: String, note: String = "", imageData: Data? = nil) {
        id = UUID()
        self.title = title
        self.sourceURL = sourceURL
        self.note = note
        self.imageData = imageData
        createdAt = Date()
    }
}

@Model
final class InventoryRecord {
    var id: UUID
    var name: String
    var category: String
    var location: String
    var note: String
    @Attribute(.externalStorage) var imageData: Data?
    var createdAt: Date
    var updatedAt: Date
    var habitatID: UUID? = nil
    var roomID: UUID? = nil
    var furnitureID: UUID? = nil
    var deskDrawerRaw: String? = nil
    var storageSlotRaw: String? = nil
    var placementStatusRaw: String? = nil
    var plannedLocationData: Data? = nil
    var sourceCaptureID: UUID? = nil
    var stateRaw: String? = nil

    init(name: String, category: String = "未分类", location: String = "", note: String = "", imageData: Data? = nil,
         habitatID: UUID? = nil, roomID: UUID? = nil, furnitureID: UUID? = nil, deskDrawerRaw: String? = nil) {
        let now = Date()
        id = UUID()
        self.name = name
        self.category = category
        self.location = location
        self.note = note
        self.imageData = imageData
        createdAt = now
        updatedAt = now
        self.habitatID = habitatID
        self.roomID = roomID
        self.furnitureID = furnitureID
        self.deskDrawerRaw = furnitureID == nil ? nil : deskDrawerRaw
    }

    var isPendingPlacement: Bool { placementStatusRaw == "pending" || (placementStatusRaw == nil && furnitureID == nil && location.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
    var storageSlot: StorageSlot? {
        get { storageSlotRaw.flatMap(StorageSlot.init(rawValue:)) ?? deskDrawerRaw.flatMap { StorageSlot(rawValue: "desk-" + $0) } }
        set { storageSlotRaw = newValue?.rawValue; deskDrawerRaw = newValue?.deskDrawer?.rawValue }
    }
    var deskDrawer: DeskDrawer? { storageSlot?.deskDrawer }

}

enum LibraryItemLocation {
    static func displayName(for item: InventoryRecord, in habitats: [HabitatRecord]) -> String {
        if item.placementStatusRaw == "pending" && item.furnitureID == nil { return item.location }
        if let target = item.placement.resolved(in: habitats), !target.location.isEmpty { return target.location }
        guard let habitatID = item.habitatID, let roomID = item.roomID, let furnitureID = item.furnitureID,
              let habitat = habitats.first(where: { $0.id == habitatID }),
              let layout = try? habitat.decodedLayout(),
              let room = layout.rooms.first(where: { $0.id == roomID }),
              let furniture = layout.furniture?.first(where: { $0.id == furnitureID && $0.roomID == roomID })
        else { return item.location }
        let furnitureLocation = "\(habitat.name) · \(room.name) · \(furniture.name)"
        guard let slot = item.storageSlot, StorageSlot.slots(for: furniture.kind).contains(slot) else { return furnitureLocation }
        return "\(furnitureLocation) · \(slot.title)"
    }
}

enum LibraryLink {
    /// Validate web links before explicit preview requests or opening the source.
    static func normalizedURL(_ input: String) -> URL? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(where: \.isWhitespace),
              let components = URLComponents(string: text),
              let scheme = components.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = components.host, !host.isEmpty,
              components.user == nil, components.password == nil,
              let url = components.url else { return nil }
        return url
    }

    static func displayTitle(_ title: String, url: URL) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? (url.host ?? "收藏的灵感") : String(trimmed.prefix(100))
    }
}

enum LibraryImageData {
    static func readFile(_ url: URL) async -> Data? {
        guard url.isFileURL else { return nil }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let info = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
              info.isRegularFile == true, let size = info.fileSize, size > 0, size <= 64 * 1024 * 1024,
              let bytes = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
        return downsample(bytes)
    }

    static func downsample(_ data: Data) -> Data? {
        thumbnail(data, maxPixel: 1600)?.jpegData(compressionQuality: 0.82)
    }

    static func thumbnail(_ data: Data, maxPixel: Int) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixel,
                kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary) else { return nil }
        return UIImage(cgImage: image)
    }
}

// Parsing shared text does not access the clipboard or network.
enum InspirationInput {
    /// Only decode a known share envelope; keep the complete source text separately.
    static func sharedNote(in text: String) -> (title: String, author: String)? {
        guard let start = text.range(of: "【"), let end = text.range(of: " | 小红书", range: start.upperBound..<text.endIndex) else { return nil }
        let heading = String(text[start.upperBound..<end.lowerBound])
        guard let separator = heading.range(of: " - ", options: .backwards) else { return nil }
        return (String(heading[..<separator.lowerBound]), String(heading[separator.upperBound...]))
    }
    static func firstURL(in text: String) -> URL? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        return detector.matches(in: text, range: NSRange(text.startIndex..., in: text))
            .compactMap { $0.url }.first { LibraryLink.normalizedURL($0.absoluteString) != nil }
    }
    static func tags(_ text: String) -> [String] {
        var seen = Set<String>()
        return text.components(separatedBy: CharacterSet(charactersIn: ",，#\n"))
            .map { String($0.trimmingCharacters(in: .whitespacesAndNewlines).prefix(30)) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }.prefix(20).map { $0 }
    }
    static func canSave(title: String, source: String, body: String, images: [Data]) -> Bool {
        let link = source.trimmingCharacters(in: .whitespacesAndNewlines)
        return (link.isEmpty || LibraryLink.normalizedURL(link) != nil)
            && (!title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !images.isEmpty || !link.isEmpty)
    }
}

/// Stable slot keys are scoped by furniture UUID, never by a display name.
struct StorageSlot: RawRepresentable, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    let rawValue: String
    static let deskTop = Self("desk-surface")
    static let deskUpper = Self("desk-upper")
    static let deskLower = Self("desk-lower")
    static let wardrobeTop = Self("wardrobe-top")
    static let wardrobeHanging = Self("wardrobe-hanging")
    static let wardrobeShelf1 = Self("wardrobe-shelf1")
    static let wardrobeShelf2 = Self("wardrobe-shelf2")
    static let wardrobeShelf3 = Self("wardrobe-shelf3")
    static let allCases: [Self] = [.deskTop, .deskUpper, .deskLower, .wardrobeTop, .wardrobeHanging, .wardrobeShelf1, .wardrobeShelf2, .wardrobeShelf3]
    private init(_ key: String) { rawValue = key }
    // Match the original string-backed enum when reading old backups and moves.
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        guard let slot = Self(rawValue: raw) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unknown storage slot")
        }
        self = slot
    }
    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
    static func custom() -> Self { Self("section-" + UUID().uuidString) }
    var isCustom: Bool { rawValue.hasPrefix("section-") }
    init?(rawValue: String) {
        guard Self.allCases.contains(where: { $0.rawValue == rawValue }) ||
            (rawValue.hasPrefix("section-") && UUID(uuidString: String(rawValue.dropFirst(8))) != nil)
        else { return nil }
        self.rawValue = rawValue
    }
    var id: String { rawValue }
    var title: String {
        switch self {
        case .deskTop: "桌面"
        case .deskUpper: "上抽屉"
        case .deskLower: "下抽屉"
        case .wardrobeTop: "顶部格"
        case .wardrobeHanging: "挂衣区"
        case .wardrobeShelf1: "第一层"
        case .wardrobeShelf2: "第二层"
        case .wardrobeShelf3: "第三层"
        default: "自定义格位"
        }
    }
    var deskDrawer: DeskDrawer? {
        switch self { case .deskUpper: .upper; case .deskLower: .lower; default: nil }
    }
    static func slots(for kind: FurnitureKind) -> [Self] {
        switch kind { case .desk: [.deskTop, .deskUpper, .deskLower]
        case .wardrobe: [.wardrobeTop, .wardrobeHanging, .wardrobeShelf1, .wardrobeShelf2, .wardrobeShelf3]
        default: [] }
    }
    init(wardrobe: BedroomWardrobeSlot) { self = StorageSlot(rawValue: "wardrobe-" + wardrobe.rawValue)! }
}

struct OrganizingStep: Codable, Identifiable {
    var id = UUID()
    var title: String
    var completed = false
}
extension InspirationRecord {
    var organizingSteps: [OrganizingStep] {
        get { organizingTaskData.flatMap { try? JSONDecoder().decode([OrganizingStep].self, from: $0) } ?? [] }
        set { organizingTaskData = try? JSONEncoder().encode(newValue) }
    }
    var organizingComplete: Bool { !organizingSteps.isEmpty && organizingSteps.allSatisfy(\.completed) }
}

/// Portable, versioned backup. Images are contained in the archive, not file paths.
struct NestBackup: Codable {
    var version = 1
    var createdAt = Date()
    var habitats: [Habitat]
    var items: [Item]
    var inspirations: [Inspiration]
    var captures: [Capture]
    var nickname: String? = nil
    var avatar: String? = nil
    var categories: String? = nil
    struct Habitat: Codable {
        var id: UUID; var name: String; var kind: String; var style: String; var template: String
        var layout: Data; var created: Date; var updated: Date
        var windowLevel: Int?; var growthSpent: Int?; var rewards: Data?; var habits: Data? = nil; var archived: Date? = nil
        var purchases: Data? = nil
    }
    struct Item: Codable {
        var id: UUID; var name: String; var category: String; var location: String; var note: String
        var image: Data?; var created: Date; var updated: Date
        var habitat: UUID?; var room: UUID?; var furniture: UUID?; var slot: String?; var legacyDrawer: String?; var placementStatus: String?
        var plan: Data? = nil; var captureID: UUID? = nil; var state: String? = nil
    }
    struct Inspiration: Codable {
        var id: UUID; var title: String; var source: String; var note: String; var images: [Data]
        var created: Date; var updated: Date?; var author: String?; var body: String?; var tags: String?
        var reactions: String?; var preview: String?; var resolved: String?; var importToken: UUID?
        var task: Data?; var habitat: UUID?; var furniture: UUID?; var awarded: Date?
        var arrangement: Data? = nil
        var media: String? = nil
    }
    struct Capture: Codable { var id: UUID; var image: Data; var created: Date; var sorting: Data? = nil }

    @MainActor static func export(from context: ModelContext) throws -> Data {
        let snapshot = NestBackup(
            habitats: try context.fetch(FetchDescriptor<HabitatRecord>()).map {
                Habitat(id: $0.id, name: $0.name, kind: $0.kindRaw, style: $0.styleRaw, template: $0.templateID, layout: $0.layoutData, created: $0.createdAt, updated: $0.updatedAt, windowLevel: $0.windowLevel, growthSpent: $0.growthSpent, rewards: $0.rewardedTaskIDsData, habits:$0.deskMemoryData, archived: $0.archivedAt, purchases: $0.windowUpgradesData)
            }, items: try context.fetch(FetchDescriptor<InventoryRecord>()).map {
                Item(id: $0.id, name: $0.name, category: $0.category, location: $0.location, note: $0.note, image: $0.imageData, created: $0.createdAt, updated: $0.updatedAt, habitat: $0.habitatID, room: $0.roomID, furniture: $0.furnitureID, slot: $0.storageSlotRaw, legacyDrawer: $0.deskDrawerRaw, placementStatus: $0.placementStatusRaw, plan: $0.plannedLocationData, captureID: $0.sourceCaptureID, state: $0.stateRaw)
            }, inspirations: try context.fetch(FetchDescriptor<InspirationRecord>()).map {
                Inspiration(id: $0.id, title: $0.title, source: $0.sourceURL, note: $0.note, images: $0.images, created: $0.createdAt, updated: $0.updatedAt, author: $0.author, body: $0.originalText, tags: $0.tagsText, reactions: $0.reactionsText, preview: $0.previewStatus, resolved: $0.resolvedURL, importToken: $0.importToken, task: $0.organizingTaskData, habitat: $0.organizingHabitatID, furniture: $0.organizingFurnitureID, awarded: $0.organizingAwardedAt, arrangement: $0.arrangementData, media: $0.mediaRaw)
            }, captures: try context.fetch(FetchDescriptor<CaptureRecord>()).map { Capture(id: $0.id, image: $0.imageData, created: $0.createdAt, sorting: $0.sortingData) })
        var final = snapshot
        final.nickname = UserDefaults.standard.string(forKey: NestLocal.nickname)
        final.avatar = UserDefaults.standard.string(forKey: NestLocal.avatar)
        final.categories = UserDefaults.standard.string(forKey: NestLocal.categories)
        return try JSONEncoder().encode(final)
    }
    func validate() throws {
        guard version == 1, Set(habitats.map(\.id)).count == habitats.count,
              Set(items.map(\.id)).count == items.count, Set(inspirations.map(\.id)).count == inspirations.count,
              Set(captures.map(\.id)).count == captures.count else { throw BackupError.invalid }
        for h in habitats {
            guard HabitatKind(rawValue: h.kind) != nil,
                  let layout = try? JSONDecoder().decode(HabitatLayout.self, from: h.layout), layout.isValid else { throw BackupError.invalid }
        }
        var purchaseIDs = Set<UUID>()
        for h in habitats {
            guard (1...3).contains(h.windowLevel ?? 1), (h.growthSpent ?? 0) >= 0 else { throw BackupError.invalid }
            if let rewards = h.rewards, (try? JSONDecoder().decode(Set<UUID>.self, from: rewards)) == nil {
                throw BackupError.invalid
            }
            if let data = h.purchases {
                guard let purchases = try? JSONDecoder().decode([WindowUpgrade].self, from: data),
                      purchases.count <= (h.growthSpent ?? 0) / WindowUpgrade.cost else { throw BackupError.invalid }
                for purchase in purchases {
                    guard purchaseIDs.insert(purchase.id).inserted, (2...3).contains(purchase.level),
                          !purchase.spaceName.isEmpty else { throw BackupError.invalid }
                }
            }
        }
        for i in items {
            if let raw = i.slot, StorageSlot(rawValue: raw) == nil { throw BackupError.invalid }
            if let data = i.plan, (try? JSONDecoder().decode(InventoryPlacement.self, from: data)) == nil { throw BackupError.invalid }
        }
        for i in inspirations {
            if let task = i.task, (try? JSONDecoder().decode([OrganizingStep].self, from: task)) == nil { throw BackupError.invalid }
            guard i.images.count <= 20 else { throw BackupError.invalid }
        }
    }
    static func writeSnapshot(_ data: Data, prefix: String) throws {
        let directory = NestLocal.recovery
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: directory.appending(path: "\(prefix)-\(UUID()).json"), options: [.atomic, .completeFileProtection])
    }
    @MainActor static func restore(_ data: Data, in context: ModelContext) throws {
        let archive = try JSONDecoder().decode(Self.self, from: data)
        try archive.validate()
        // Keep a recoverable copy before replacing any records; invalid archives never mutate the store.
        let current = try export(from: context)
        try writeSnapshot(current, prefix: "before-restore")
        do {
            for value in try context.fetch(FetchDescriptor<InventoryRecord>()) { context.delete(value) }
            for value in try context.fetch(FetchDescriptor<HabitatRecord>()) { context.delete(value) }
            for value in try context.fetch(FetchDescriptor<InspirationRecord>()) { context.delete(value) }
            for value in try context.fetch(FetchDescriptor<CaptureRecord>()) { context.delete(value) }
            for h in archive.habitats {
                let value = HabitatRecord(name: h.name, template: QuickHomeRecipe().makeTemplate())
                value.id = h.id; value.kindRaw = h.kind; value.styleRaw = h.style; value.templateID = h.template
                value.layoutData = h.layout; value.createdAt = h.created; value.updatedAt = h.updated
                value.windowUpgradesData = h.purchases
                value.windowLevel = h.windowLevel; value.growthSpent = h.growthSpent; value.rewardedTaskIDsData = h.rewards; value.deskMemoryData=h.habits; value.archivedAt = h.archived; context.insert(value)
            }
            for i in archive.items {
                let value = InventoryRecord(name: i.name, category: i.category, location: i.location, note: i.note, imageData: i.image,
                    habitatID: i.habitat, roomID: i.room, furnitureID: i.furniture, deskDrawerRaw: i.legacyDrawer)
                value.id = i.id; value.createdAt = i.created; value.updatedAt = i.updated; value.storageSlotRaw = i.slot; value.placementStatusRaw = i.placementStatus
                value.plannedLocationData = i.plan; value.sourceCaptureID = i.captureID; value.stateRaw = i.state
                context.insert(value)
            }
            for i in archive.inspirations {
                let value = InspirationRecord(title: i.title, sourceURL: i.source, note: i.note)
                value.id = i.id; value.images = i.images; value.createdAt = i.created; value.updatedAt = i.updated
                value.author = i.author; value.originalText = i.body; value.tagsText = i.tags; value.reactionsText = i.reactions
                value.previewStatus = i.preview; value.resolvedURL = i.resolved; value.importToken = i.importToken
                value.organizingTaskData = i.task; value.organizingHabitatID = i.habitat
                value.organizingFurnitureID = i.furniture; value.organizingAwardedAt = i.awarded
                value.mediaRaw = i.media
                value.arrangementData = i.arrangement; context.insert(value)
            }
            for c in archive.captures {
                let value = CaptureRecord(imageData: c.image); value.id = c.id; value.createdAt = c.created; value.sortingData = c.sorting; context.insert(value)
            }
            try context.save()
            if let nickname = archive.nickname { UserDefaults.standard.set(nickname, forKey: NestLocal.nickname) }
            if let avatar = archive.avatar { UserDefaults.standard.set(avatar, forKey: NestLocal.avatar) }
            if let categories = archive.categories { UserDefaults.standard.set(categories, forKey: NestLocal.categories) }
        } catch { context.rollback(); throw error }
    }
    enum BackupError: LocalizedError {
        case invalid
        var errorDescription: String? { "备份格式、版本或布局不正确，现有数据未修改。" }
    }
}
