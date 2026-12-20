import RealityKit
import UIKit

enum BedroomWardrobeZone: String, Hashable {
    case double, shelves
}

enum BedroomWardrobeSlot: String, CaseIterable, Identifiable, Hashable {
    case top, hanging, shelf1, shelf2, shelf3

    var id: Self { self }

    var title: String {
        switch self {
        case .top: "顶部格"
        case .hanging: "挂衣区"
        case .shelf1: "第一层"
        case .shelf2: "第二层"
        case .shelf3: "第三层"
        }
    }

    var zone: BedroomWardrobeZone {
        switch self {
        case .top, .hanging: .double
        case .shelf1, .shelf2, .shelf3: .shelves
        }
    }
}

@MainActor
enum BedroomWardrobeModel {
    static func make() -> Entity {
        let root = Entity()
        root.name = "bedroom-wardrobe"
        addCarcass(to: root)
        addInterior(to: root)
        for (index, door) in doors.enumerated() {
            addDoor(door, index: index, to: root)
        }
        update(root, openZones: [], selectedSlot: nil, animated: false)
        return root
    }

    static func update(_ root: Entity, openZones: Set<BedroomWardrobeZone>, selectedSlot: BedroomWardrobeSlot?, animated: Bool) {
        for (index, door) in doors.enumerated() {
            guard let hinge = root.findEntity(named: "wardrobe-hinge-\(index)") else { continue }
            let isOpen = openZones.contains(door.zone)
            let angle: Float = isOpen ? door.swing : 0
            let rotation = simd_quatf(angle: angle, axis: [0, 1, 0])
            let current = hinge.transform
            if abs(simd_dot(current.rotation.vector, rotation.vector)) < 0.99999 {
                hinge.stopAllAnimations(recursive: false)
                hinge.transform = current
                var destination = current
                destination.rotation = rotation
                if animated && hinge.scene != nil {
                    hinge.move(to: destination, relativeTo: root, duration: 0.38, timingFunction: .easeInOut)
                } else {
                    hinge.transform = destination
                }
            } else if !animated {
                hinge.stopAllAnimations(recursive: false)
                hinge.orientation = rotation
            }
        }

        for slot in BedroomWardrobeSlot.allCases {
            let isOpen = openZones.contains(slot.zone)
            root.findEntity(named: "wardrobe-slot-\(slot.rawValue)")?.isEnabled = isOpen
            root.findEntity(named: "wardrobe-content-\(slot.rawValue)")?.isEnabled = isOpen
            root.findEntity(named: "wardrobe-selection-\(slot.rawValue)")?.isEnabled = isOpen && selectedSlot == slot
        }
    }

    private struct Door {
        let hingeX: Float
        let innerSign: Float
        let swing: Float
        let zone: BedroomWardrobeZone
    }

    private static let doors: [Door] = [
        .init(hingeX: -0.944, innerSign: 1, swing: -.pi * 0.56, zone: .double),
        .init(hingeX: 0.306, innerSign: -1, swing: .pi * 0.48, zone: .double),
        .init(hingeX: 0.944, innerSign: -1, swing: .pi * 0.50, zone: .shelves)
    ]

    private static func addCarcass(to root: Entity) {
        box([2.02, 0.070, 0.88], at: [0, 1.875, -0.006], color: oak, radius: 0.029, in: root)
        box([1.96, 0.034, 0.87], at: [0, 1.825, -0.006], color: honey, radius: 0.012, in: root)
        box([1.91, 0.076, 0.88], at: [0, 0.179, -0.010], color: oak, radius: 0.023, in: root)
        box([1.90, 0.028, 0.80], at: [0, 0.226, -0.022], color: honey, radius: 0.010, in: root)
        box([1.93, 1.60, 0.051], at: [0, 1.025, -0.418], color: heartwood, radius: 0.013, in: root)

        for x: Float in [-0.948, 0.948] {
            box([0.087, 1.61, 0.86], at: [x, 1.023, -0.013], color: softOak, radius: 0.022, in: root)
            box([0.024, 1.53, 0.018], at: [x, 1.022, 0.415], color: honey, radius: 0.007, in: root)
        }
        for x: Float in [-0.794, 0.794] {
            for z: Float in [-0.323, 0.323] {
                box([0.128, 0.151, 0.126], at: [x, 0.0755, z], color: heartwood, radius: 0.025, in: root)
            }
        }
        for (index, z) in ([Float(-0.24), -0.06, 0.19, 0.30]).enumerated() {
            let width: Float = index.isMultiple(of: 2) ? 1.70 : 1.86
            box([width, 0.002, 0.005], at: [0, 1.910, z], color: index.isMultiple(of: 2) ? honey : heartwood, radius: 0, in: root)
        }
    }

    private static func addInterior(to root: Entity) {
        box([0.055, 1.566, 0.78], at: [0.322, 1.015, 0.001], color: oak, radius: 0.009, in: root)
        addShelf(width: 1.202, x: -0.295, y: 1.438, to: root)
        addShelf(width: 0.548, x: 0.629, y: 1.270, to: root)
        addShelf(width: 0.548, x: 0.629, y: 0.746, to: root)

        let rod = ModelEntity(mesh: .generateCylinder(height: 1.15, radius: 0.015), materials: [material(brass, roughness: 0.42)])
        rod.position = [-0.295, 1.355, 0.122]
        rod.orientation = simd_quatf(angle: .pi / 2, axis: [0, 0, 1])
        root.addChild(rod)
        for x: Float in [-0.877, 0.285] {
            box([0.034, 0.060, 0.049], at: [x, 1.355, 0.122], color: darkBrass, radius: 0.013, in: root)
        }

        addSlot(.top, x: -0.295, width: 1.20, bottom: 1.46, top: 1.80, to: root)
        addSlot(.hanging, x: -0.295, width: 1.20, bottom: 0.24, top: 1.40, to: root)
        addSlot(.shelf1, x: 0.629, width: 0.54, bottom: 1.30, top: 1.80, to: root)
        addSlot(.shelf2, x: 0.629, width: 0.54, bottom: 0.77, top: 1.24, to: root)
        addSlot(.shelf3, x: 0.629, width: 0.54, bottom: 0.24, top: 0.72, to: root)
    }

    private static func addShelf(width: Float, x: Float, y: Float, to root: Entity) {
        box([width, 0.047, 0.728], at: [x, y, -0.014], color: softOak, radius: 0.014, in: root)
        box([width, 0.020, 0.027], at: [x, y + 0.004, 0.346], color: honey, radius: 0.006, in: root)
    }

    private static func addSlot(_ slot: BedroomWardrobeSlot, x: Float, width: Float, bottom: Float, top: Float, to root: Entity) {
        let contents = Entity()
        contents.name = "wardrobe-content-" + slot.rawValue
        contents.position = [x, bottom + 0.035, 0]
        if slot == .hanging { contents.position.y = 0.72; contents.orientation = simd_quatf(angle: .pi / 2, axis: [1,0,0]) }
        root.addChild(contents)
        let centerY = (bottom + top) / 2
        let height = top - bottom
        let hit = Entity()
        hit.name = "wardrobe-slot-\(slot.rawValue)"
        hit.position = [x, centerY, 0.348]
        addCollision(to: hit, size: [width, height, 0.023])
        root.addChild(hit)

        let mark = Entity()
        mark.name = "wardrobe-selection-\(slot.rawValue)"
        let backing = box([width - 0.050, height - 0.045, 0.012], at: [x, centerY, -0.368], color: amberInset, radius: 0.004, in: mark)
        backing.model?.materials = [UnlitMaterial(color: amberInset, applyPostProcessToneMap: false)]
        let ledge = box([width - 0.043, 0.022, 0.027], at: [x, bottom + 0.012, 0.362], color: amberEdge, radius: 0.008, in: mark)
        ledge.model?.materials = [UnlitMaterial(color: amberEdge, applyPostProcessToneMap: false)]
        root.addChild(mark)
    }

    private static func addDoor(_ door: Door, index: Int, to root: Entity) {
        let hinge = Entity()
        hinge.name = "wardrobe-hinge-\(index)"
        hinge.position = [door.hingeX, 1.024, 0.433]
        root.addChild(hinge)

        let panelWidth: Float = 0.602
        let panelHeight: Float = 1.558
        let centerX = door.innerSign * (panelWidth / 2 + 0.008)
        let panel = box([panelWidth, panelHeight, 0.052], at: [centerX, 0, 0], color: ivory, radius: 0.024, in: hinge)
        panel.name = "wardrobe-zone-\(door.zone.rawValue)"
        addCollision(to: panel, size: [panelWidth, panelHeight, 0.11])

        // The shallow front layers give the panels readable edges at the room scale.
        box([0.527, 1.448, 0.016], at: [centerX, 0, 0.024], color: shade, radius: 0.007, in: hinge)
        box([0.491, 1.407, 0.019], at: [centerX, 0, 0.027], color: linen, radius: 0.009, in: hinge)
        box([0.518, 1.418, 0.012], at: [centerX, 0, -0.029], color: softOak, radius: 0.006, in: hinge)
        for y: Float in [-0.65, 0.65] {
            box([0.490, 0.008, 0.008], at: [centerX, y, 0.037], color: ivory, radius: 0.003, in: hinge)
        }

        let handleX = centerX + door.innerSign * 0.174
        for y: Float in [-0.061, 0.067] {
            box([0.062, 0.057, 0.012], at: [handleX, y, 0.039], color: darkBrass, radius: 0.006, in: hinge)
            box([0.025, 0.025, 0.035], at: [handleX, y, 0.062], color: brass, radius: 0.010, in: hinge)
        }
        box([0.034, 0.169, 0.036], at: [handleX, 0.003, 0.084], color: brass, radius: 0.016, in: hinge)
        box([0.010, 0.125, 0.005], at: [handleX - 0.005, 0.004, 0.102], color: honey, radius: 0.002, in: hinge)
    }

    private static func addCollision(to entity: Entity, size: SIMD3<Float>) {
        entity.components.set(CollisionComponent(shapes: [.generateBox(size: size)]))
        entity.components.set(InputTargetComponent())
    }

    @discardableResult
    private static func box(_ size: SIMD3<Float>, at position: SIMD3<Float>, color: UIColor, radius: Float, in parent: Entity) -> ModelEntity {
        let mesh = MeshResource.generateBox(size: size, cornerRadius: min(radius, min(size.x, size.y, size.z) / 2))
        let entity = ModelEntity(mesh: mesh, materials: [material(color)])
        entity.position = position
        parent.addChild(entity)
        return entity
    }

    private static func material(_ color: UIColor, roughness: Float = 0.80) -> SimpleMaterial {
        SimpleMaterial(color: color, roughness: .float(roughness), isMetallic: false)
    }

    private static let ivory = UIColor(red: 0.97, green: 0.93, blue: 0.83, alpha: 1)
    private static let linen = UIColor(red: 0.94, green: 0.88, blue: 0.77, alpha: 1)
    private static let shade = UIColor(red: 0.76, green: 0.65, blue: 0.50, alpha: 1)
    private static let oak = UIColor(red: 0.70, green: 0.52, blue: 0.32, alpha: 1)
    private static let softOak = UIColor(red: 0.80, green: 0.64, blue: 0.44, alpha: 1)
    private static let heartwood = UIColor(red: 0.61, green: 0.45, blue: 0.30, alpha: 1)
    private static let honey = UIColor(red: 0.88, green: 0.73, blue: 0.49, alpha: 1)
    private static let brass = UIColor(red: 0.75, green: 0.57, blue: 0.32, alpha: 1)
    private static let darkBrass = UIColor(red: 0.52, green: 0.38, blue: 0.24, alpha: 1)
    private static let amberInset = UIColor(red: 0.94, green: 0.73, blue: 0.43, alpha: 1)
    private static let amberEdge = UIColor(red: 0.99, green: 0.73, blue: 0.38, alpha: 1)
}
