import RealityKit
import UIKit

enum DeskDrawer: String, CaseIterable, Identifiable {
    case upper, lower

    var id: Self { self }
    var title: String { self == .upper ? "上抽屉" : "下抽屉" }
}

/// The same desk is used in the room and in the close view. Real inventory
/// content can attach to each sliding tray's content anchor.
@MainActor
enum InteractiveDeskModel {
    static func make() -> Entity {
        let root = Entity()
        root.name = "interactive-desk"
        addFrame(to: root)
        for drawer in DeskDrawer.allCases {
            addDrawer(drawer, to: root)
        }
        for drawer in DeskDrawer.allCases {
            setContentsVisible(false, in: root, drawer: drawer)
        }
        return root
    }

    static let drawerTravel: Float = 0.64
    private static let closedFaceZ: Float = 0.503

    static func tray(in root: Entity, drawer: DeskDrawer) -> Entity? {
        root.children.first { $0.name == "desk-drawer-\(drawer.rawValue)" }
    }

    static func travel(of tray: Entity) -> Float {
        guard let face = tray.children.first(where: { $0.name == tray.name }) else { return 0 }
        return face.position.z - closedFaceZ
    }

    static func slide(_ tray: Entity, to travel: Float) {
        let delta = travel - self.travel(of: tray)
        // Move the visible mesh entities directly. The non-AR renderer can
        // retain the previous mesh positions when only the group moves.
        for part in tray.children {
            part.position.z += delta
        }
    }

    static func setContentsVisible(_ visible: Bool, in root: Entity, drawer: DeskDrawer) {
        contentAnchor(in: root, drawer: drawer)?.isEnabled = visible
    }

    static func contentAnchor(in root: Entity, drawer: DeskDrawer) -> Entity? {
        root.findEntity(named: "desk-content-\(drawer.rawValue)")
    }

    private static func addFrame(to root: Entity) {
        // Rounded oak desktop with a quieter underside keeps the top readable
        // as one large surface, even at the room's small scale.
        let desktop = box([2.0, 0.105, 1.2], at: [0, 0.895, 0], color: oak, radius: 0.045, in: root)
        makeInteractive(desktop, size: [2.0, 0.105, 1.2])
        box([1.94, 0.022, 1.13], at: [0, 0.833, 0], color: darkOak, radius: 0.010, in: root)
        for (index, z) in ([Float(-0.405), -0.197, 0.112, 0.307]).enumerated() {
            box([index.isMultiple(of: 2) ? 1.80 : 1.94, 0.0015, 0.003],
                at: [0, 0.948, z], color: index.isMultiple(of: 2) ? grainLight : grainDark,
                radius: 0, in: root)
        }

        // Slim left legs and a rear stretcher leave the seating opening clear.
        for z: Float in [-0.44, 0.44] {
            box([0.085, 0.81, 0.085], at: [-0.865, 0.42, z], color: oak, radius: 0.024, in: root)
            box([0.075, 0.024, 0.075], at: [-0.865, 0.018, z], color: darkOak, radius: 0.008, in: root)
        }
        box([0.072, 0.075, 0.91], at: [-0.865, 0.18, 0], color: darkOak, radius: 0.018, in: root)
        box([1.78, 0.115, 0.06], at: [0, 0.735, -0.49], color: softOak, radius: 0.015, in: root)

        // The pedestal is built from real panels. There is no solid hidden box
        // behind a drawer, so an opened tray exposes its actual shallow cavity.
        let centerX: Float = 0.605
        for x: Float in [0.262, 0.948] {
            let side = box([0.045, 0.699, 1.015], at: [x, 0.454, -0.027], color: softSage, radius: 0.014, in: root)
            makeInteractive(side, size: [0.045, 0.699, 1.015])
            box([0.027, 0.688, 0.023], at: [x, 0.453, 0.493], color: sageEdge, radius: 0.007, in: root)
        }
        box([0.725, 0.051, 1.03], at: [centerX, 0.103, -0.027], color: oak, radius: 0.018, in: root)
        box([0.648, 0.65, 0.032], at: [centerX, 0.453, -0.521], color: deepSage, radius: 0.009, in: root)
        // Small toe space and two timber runners give the base contact weight.
        for x: Float in [0.313, 0.898] {
            box([0.085, 0.085, 0.88], at: [x, 0.047, -0.04], color: darkOak, radius: 0.012, in: root)
        }
        // Shadow gaps between the faces make the two available targets clear.
        for y: Float in [0.227, 0.504, 0.781] {
            box([0.641, 0.025, 0.04], at: [centerX, y, 0.481], color: deepSage, radius: 0.003, in: root)
        }
        for y: Float in [0.238, 0.515] {
            for x: Float in [0.302, 0.907] {
                box([0.015, 0.023, 0.91], at: [x, y, -0.031], color: railMetal,
                    radius: 0.005, roughness: 0.48, metallic: true, in: root)
            }
        }
    }

    private static func addDrawer(_ drawer: DeskDrawer, to root: Entity) {
        let tray = Entity()
        tray.name = "desk-drawer-\(drawer.rawValue)"
        let floorY: Float = drawer == .upper ? 0.525 : 0.248
        let faceY: Float = floorY + 0.123
        let centerX: Float = 0.605
        root.addChild(tray)

        // Tray: base, sides and back. Everything moves with the front and handle.
        box([0.584, 0.027, 0.87], at: [centerX, floorY, 0.005], color: paleOak, radius: 0.010, in: tray)
        for x: Float in [0.322, 0.888] {
            box([0.024, 0.169, 0.864], at: [x, floorY + 0.091, 0.005], color: softOak, radius: 0.008, in: tray)
        }
        box([0.55, 0.164, 0.025], at: [centerX, floorY + 0.091, -0.414], color: softOak, radius: 0.007, in: tray)
        // Fine floor grain remains visible in an empty drawer.
        for x: Float in [0.398, 0.582, 0.767] {
            box([0.003, 0.001, 0.73], at: [x, floorY + 0.014, 0.015], color: grainDark.withAlphaComponent(0.3), radius: 0, in: tray)
        }

        let face = box([0.642, 0.245, 0.049], at: [centerX, faceY, closedFaceZ],
                       color: drawer == .upper ? sage : softSage, radius: 0.018, in: tray)
        face.name = "desk-drawer-\(drawer.rawValue)"
        makeInteractive(face, size: [0.642, 0.245, 0.067])
        box([0.567, 0.169, 0.013], at: [centerX, faceY, 0.533], color: softSage, radius: 0.009, in: tray)
        box([0.545, 0.147, 0.008], at: [centerX, faceY, 0.540], color: sage, radius: 0.006, in: tray)

        // Distinct, small brass pull has real stand-off mounts and a rounded grip.
        for x: Float in [centerX - 0.10, centerX + 0.10] {
            box([0.035, 0.035, 0.032], at: [x, faceY + 0.013, 0.567], color: darkBrass,
                radius: 0.010, roughness: 0.40, metallic: true, in: tray)
        }
        box([0.252, 0.026, 0.032], at: [centerX, faceY + 0.013, 0.590], color: brass,
            radius: 0.013, roughness: 0.35, metallic: true, in: tray)

        let content = Entity()
        content.name = "desk-content-\(drawer.rawValue)"
        content.position = [centerX, floorY + 0.017, -0.005]
        tray.addChild(content)
    }

    @discardableResult
    private static func box(_ size: SIMD3<Float>, at position: SIMD3<Float>, color: UIColor,
                            radius: Float, roughness: Float = 0.80, metallic: Bool = false,
                            in parent: Entity) -> ModelEntity {
        let mesh = MeshResource.generateBox(size: size, cornerRadius: min(radius, min(size.x, size.y, size.z) / 2))
        let material = SimpleMaterial(color: color, roughness: .float(roughness), isMetallic: metallic)
        let entity = ModelEntity(mesh: mesh, materials: [material])
        entity.position = position
        parent.addChild(entity)
        return entity
    }

    private static func makeInteractive(_ entity: Entity, size: SIMD3<Float>) {
        entity.components.set(CollisionComponent(shapes: [.generateBox(size: size)]))
        entity.components.set(InputTargetComponent())
    }

    private static let oak = UIColor(red: 0.75, green: 0.58, blue: 0.38, alpha: 1)
    private static let softOak = UIColor(red: 0.82, green: 0.67, blue: 0.47, alpha: 1)
    private static let paleOak = UIColor(red: 0.88, green: 0.77, blue: 0.59, alpha: 1)
    private static let darkOak = UIColor(red: 0.51, green: 0.38, blue: 0.25, alpha: 1)
    private static let grainLight = UIColor(red: 0.81, green: 0.66, blue: 0.45, alpha: 1)
    private static let grainDark = UIColor(red: 0.61, green: 0.46, blue: 0.29, alpha: 1)
    private static let sage = UIColor(red: 0.55, green: 0.65, blue: 0.56, alpha: 1)
    private static let softSage = UIColor(red: 0.65, green: 0.73, blue: 0.63, alpha: 1)
    private static let deepSage = UIColor(red: 0.30, green: 0.39, blue: 0.31, alpha: 1)
    private static let sageEdge = UIColor(red: 0.48, green: 0.58, blue: 0.48, alpha: 1)
    private static let brass = UIColor(red: 0.75, green: 0.57, blue: 0.31, alpha: 1)
    private static let darkBrass = UIColor(red: 0.49, green: 0.35, blue: 0.19, alpha: 1)
    private static let railMetal = UIColor(red: 0.52, green: 0.54, blue: 0.50, alpha: 1)
}
