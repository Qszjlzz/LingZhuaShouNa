import Foundation
import SwiftData

@Model
final class HabitatRecord {
    var id: UUID
    var name: String
    var kindRaw: String
    var styleRaw: String
    var templateID: String
    var layoutData: Data
    var createdAt: Date
    var archivedAt: Date? = nil
    var windowLevel: Int? = nil
    var growthSpent: Int? = nil
    var windowUpgradesData: Data? = nil
    var rewardedTaskIDsData: Data? = nil
    var deskMemoryData:Data? = nil
    var deskMemory:DeskMemory {
        get { deskMemoryData.flatMap { try? JSONDecoder().decode(DeskMemory.self,from:$0) } ?? DeskMemory() }
        set { deskMemoryData=try? JSONEncoder().encode(newValue) }
    }
    var updatedAt: Date

    var kind: HabitatKind { HabitatKind(rawValue: kindRaw) ?? .home }
    var homeStyle: HomeStyle { HomeStyle(rawValue: styleRaw) ?? .apartment }

    init(name: String, template: SpaceTemplate) {
        let now = Date()
        id = UUID()
        self.name = name
        kindRaw = template.kind.rawValue
        styleRaw = template.homeStyle?.rawValue ?? ""
        templateID = template.id
        createdAt = now
        updatedAt = now
        do {
            layoutData = try JSONEncoder().encode(template.layout.freshCopy())
        } catch {
            // The template contains only UUIDs, strings and integer coordinates.
            preconditionFailure("Unable to encode a habitat template: \(error)")
        }
    }

    /// Propagate corrupted data to the UI so the saved layout is never erased silently.
    func decodedLayout() throws -> HabitatLayout {
        try JSONDecoder().decode(HabitatLayout.self, from: layoutData)
    }

    func updateLayout(_ layout: HabitatLayout) throws {
        let encoded = try JSONEncoder().encode(layout)
        layoutData = encoded
        updatedAt = Date()
    }
}

/// Old stores only have the total. Record the owner and date for each new purchase
/// so a rename, space removal or restore cannot invent a different history.
struct WindowUpgrade: Codable, Identifiable, Equatable {
    var id = UUID()
    let habitatID: UUID
    let spaceName: String
    let level: Int
    let date: Date
    static let cost = 10
}

extension HabitatRecord {
    func windowUpgrades() throws -> [WindowUpgrade] {
        guard let windowUpgradesData else { return [] }
        return try JSONDecoder().decode([WindowUpgrade].self, from: windowUpgradesData)
    }

    var rewardedTaskIDs: Set<UUID> {
        get { rewardedTaskIDsData.flatMap { try? JSONDecoder().decode(Set<UUID>.self, from: $0) } ?? [] }
        set { rewardedTaskIDsData = try? JSONEncoder().encode(newValue) }
    }
}
