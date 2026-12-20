import Foundation

/// A creation draft uses unique room names as temporary keys. Saved records always use UUIDs.
/// Repack only a new home, never an existing room with furniture and inventory.
struct SetupPlan: Codable, Equatable {
    var order: [String] = []
    var sizes: [String: Int] = [:]

    mutating func exchange(_ first: String, _ second: String, in layout: HabitatLayout) {
        var names = layout.rooms.map(\.name)
        guard let a = names.firstIndex(of: first), let b = names.firstIndex(of: second), a != b else { return }
        names.swapAt(a, b)
        order = names
    }

    func template(for recipe: QuickHomeRecipe) -> SpaceTemplate {
        var template = recipe.makeTemplate()
        guard recipe.kind == .home else { return template }
        let rooms = template.layout.rooms
        let floors = template.layout.floors
        let names = rooms.map(\.name)
        guard !rooms.isEmpty, Set(names).count == rooms.count else { return template }
        let chosen = order.count == rooms.count && Set(order) == Set(names) ? order : names
        let byName = Dictionary(uniqueKeysWithValues: rooms.map { ($0.name, $0) })
        let perFloor = (rooms.count + floors.count - 1) / floors.count
        var result = [RoomUnit]()
        for (index, floor) in floors.enumerated() {
            let group = chosen.dropFirst(index * perFloor).prefix(perFloor).compactMap { byName[$0] }
            guard !group.isEmpty else { continue }
            let columns = Int(ceil(sqrt(Double(group.count))))
            let rows = (group.count + columns - 1) / columns
            // The original geometry validator uses a 40-unit square and a 12-unit room limit.
            let limit = min(12, (RoomGeometry.gridLimit - 2) / max(columns, rows) - 1)
            var y = 2
            for start in stride(from: 0, to: group.count, by: columns) {
                var x = 2
                var height = 0
                for var room in group.dropFirst(start).prefix(columns) {
                    let factor = Double(min(150, max(65, sizes[room.name] ?? 100))) / 100
                    let width = Int((Double(room.width) * factor).rounded())
                    let depth = Int((Double(room.depth) * factor).rounded())
                    room.floorID = floor.id
                    room.width = min(limit, max(2, width))
                    room.depth = min(limit, max(2, depth))
                    room.x = x
                    room.y = y
                    x += room.width + 1
                    height = max(height, room.depth)
                    result.append(room)
                }
                y += height + 1
            }
        }
        template.layout.rooms = result
        return template
    }
}
