import Foundation
import SwiftData

/// Reads the current layout again at confirmation. A stale selection never redirects an item.
@MainActor enum LocationChanges {
    enum Failure: LocalizedError {
        case unavailable, occupied, invalidSections, invalidDestination
        var errorDescription: String? {
            switch self {
            case .unavailable: "这处位置已经变化，请重新打开。"
            case .occupied: "还有物品或移位计划使用这个格位，请先转移。"
            case .invalidSections: "格位名称不能留空、重复或超过 40 个字。"
            case .invalidDestination: "请选择仍可使用的其他位置。"
            }
        }
    }

    static func hasPlan(for room: UUID, in home: UUID, items: [InventoryRecord]) -> Bool {
        items.contains { item in
            guard let plan = item.plannedLocation else { return false }
            return plan.habitat == home && plan.room == room
        }
    }

    static func usedSlots(habitat: UUID, furniture: UUID, items: [InventoryRecord]) -> Set<StorageSlot> {
        var slots = Set<StorageSlot>()
        for item in items {
            if item.habitatID == habitat, item.furnitureID == furniture, let key = item.storageSlot { slots.insert(key) }
            if let plan = item.plannedLocation, plan.habitat == habitat, plan.furniture == furniture,
               let key = plan.slot { slots.insert(key) }
        }
        return slots
    }

    static func edit(_ source: FurniturePlacement, sections: [FurnitureSection],
                     in home: HabitatRecord, context: ModelContext) throws {
        var layout = try home.decodedLayout()
        guard var pieces = layout.furniture, let index = pieces.firstIndex(of: source) else { throw Failure.unavailable }
        var next = source
        next.storageSections = sections.map { .init(id: $0.id, name: $0.name.trimmingCharacters(in: .whitespacesAndNewlines)) }
        guard next.validSections else { throw Failure.invalidSections }
        let items = try context.fetch(FetchDescriptor<InventoryRecord>())
        let protected = usedSlots(habitat: home.id, furniture: source.id, items: items)
        guard protected.isSubset(of: Set(next.sections.map(\.id))) else { throw Failure.occupied }
        pieces[index] = next
        layout.furniture = pieces
        guard layout.isValid else { throw Failure.unavailable }
        do {
            try home.updateLayout(layout)
            for item in items {
                if item.habitatID == home.id, item.furnitureID == source.id,
                   let actual = item.placement.resolved(in: [home]) { item.location = actual.location }
                if let plan = item.plannedLocation, plan.habitat == home.id, plan.furniture == source.id,
                   let value = plan.resolved(in: [home]) { item.plannedLocationData = try JSONEncoder().encode(value) }
            }
            try context.save()
        } catch { context.rollback(); throw error }
    }

    static func remove(home: HabitatRecord, furniture: FurniturePlacement?, transfer: InventoryPlacement?,
                       context: ModelContext) throws {
        let homes = try context.fetch(FetchDescriptor<HabitatRecord>())
        guard homes.contains(where: { $0.id == home.id }) else { throw Failure.unavailable }
        let items = try context.fetch(FetchDescriptor<InventoryRecord>())
        func affected(_ place: InventoryPlacement) -> Bool {
            place.habitat == home.id && (furniture == nil || place.furniture == furniture?.id)
        }
        var target: InventoryPlacement?
        if let transfer {
            guard !affected(transfer), !transfer.isEmpty,
                  let resolved = transfer.resolved(in: homes.filter { $0.archivedAt == nil }) else { throw Failure.invalidDestination }
            target = resolved
        }
        var updated: HabitatLayout?
        if let furniture {
            var layout = try home.decodedLayout()
            guard layout.furniture?.contains(furniture) == true else { throw Failure.unavailable }
            layout.furniture?.removeAll { $0.id == furniture.id }
            guard layout.isValid else { throw Failure.unavailable }
            updated = layout
        }
        do {
            for item in items {
                let planRemoved = item.plannedLocation.map(affected) ?? false
                if affected(item.placement) {
                    if let target {
                        // A bulk relocation only supersedes a plan when it fulfills that plan
                        // or when the plan points to the location that is being removed.
                        let outstanding = item.plannedLocation
                        let data = item.plannedLocationData
                        try target.commit(to: item)
                        if let outstanding, !planRemoved, outstanding.resolved(in: homes) != target {
                            item.plannedLocationData = data
                        }
                    } else {
                        let previous = LibraryItemLocation.displayName(for: item, in: homes)
                        item.location = previous.isEmpty ? "待归位" : "待归位（原位置：" + previous + "）"
                        item.storageSlot = nil
                        item.furnitureID = nil
                        item.habitatID = nil
                        item.roomID = nil
                        item.placementStatusRaw = "pending"
                        item.updatedAt = Date()
                    }
                }
                if planRemoved { item.plannedLocationData = nil; item.updatedAt = Date() }
            }
            if let updated {
                try home.updateLayout(updated)
            } else {
                // Retain points across the remaining spaces, including archived ones.
                if let other = homes.first(where: { $0.id != home.id }) {
                    other.rewardedTaskIDs.formUnion(home.rewardedTaskIDs)
                    let (spent, overflow) = (other.growthSpent ?? 0).addingReportingOverflow(home.growthSpent ?? 0)
                    guard !overflow else { throw Failure.unavailable }
                    let purchases = try other.windowUpgrades() + home.windowUpgrades()
                    if !purchases.isEmpty { other.windowUpgradesData = try JSONEncoder().encode(purchases) }
                    other.growthSpent = spent
                }
                context.delete(home)
            }
            try context.save()
        } catch { context.rollback(); throw error }
    }
}
