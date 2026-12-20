import SwiftUI
import RealityKit
import UIKit
import ImageIO

struct DeskObjectVisual: Equatable, Identifiable {
    let id: UUID
    let category: String
    let imageData: Data?
    var name: String = ""
}

private struct MiniatureSceneTap {
    let id = UUID()
    let location: CGPoint
}

/// One native scene for the room and close looks at its furniture.
struct MiniatureRoomView: View {
    var furniture: [FurniturePlacement]
    var room: RoomUnit? = nil
    var selectedID: UUID?
    var focusedWardrobeID: UUID? = nil
    var openWardrobeZones: Set<BedroomWardrobeZone> = []
    var highlightedWardrobeSlot: BedroomWardrobeSlot? = nil
    var focusedDeskID: UUID? = nil
    var openDeskDrawer: DeskDrawer? = nil
    var deskContents: [DeskDrawer: [DeskObjectVisual]] = [:]
    var wardrobeContents: [BedroomWardrobeSlot: [DeskObjectVisual]] = [:]
    var windowLevel = 1
    var usesBedroomStyle = false
    var showsPlacementGrid = false
    var previewKind: HabitatKind? = nil
    var previewScene: SceneConfiguration? = nil
    var overviewRooms: [RoomUnit] = []
    var sceneDusk = false
    var showsAmbientBackdrop = false
    var onSelect: ((UUID) -> Void)? = nil
    var onMove: (UUID, Double, Double) -> Void = { _, _, _ in }
    var onWardrobeZone: (BedroomWardrobeZone) -> Void = { _ in }
    var onWardrobeSlot: (BedroomWardrobeSlot) -> Void = { _ in }
    var onItem: (UUID) -> Void = { _ in }
    var onDeskDrawer: (DeskDrawer) -> Void = { _ in }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var readyToRender = false
    @State private var sceneTap: MiniatureSceneTap?
    @GestureState private var isDragging = false

    private var width: Float { Float(room?.width ?? 6) }
    private var depth: Float { Float(room?.depth ?? 5) }
    private var viewScale: Float { max(9.5, (width + depth) * 0.87) }
    private var isBedroom: Bool { usesBedroomStyle && room?.kind == .bedroom && previewKind == nil }
    private var focusedWardrobe: FurniturePlacement? {
        guard previewKind == nil, let focusedWardrobeID else { return nil }
        return furniture.first { $0.id == focusedWardrobeID && $0.kind == .wardrobe }
    }
    private var focusedDesk: FurniturePlacement? {
        guard previewKind == nil, let focusedDeskID else { return nil }
        return furniture.first { $0.id == focusedDeskID && $0.kind == .desk }
    }

    private var canDragFurniture: Bool {
        overviewRooms.isEmpty && selectedID != nil && previewKind == nil && focusedWardrobe == nil && focusedDesk == nil
    }

    private var sceneAccessibilityLabel: String {
        if !overviewRooms.isEmpty { return "实物布局，轻点房间进入，或使用下方的房间按钮。" }
        if focusedDesk != nil { return "立体书桌。" }
        if focusedWardrobe != nil { return "立体衣柜正面。" }
        return "立体房间。选择下方家具后，可以在这里拖动摆放。"
    }

    private var sceneAccessibilityValue: String {
        if !overviewRooms.isEmpty { return "\(overviewRooms.count) 个房间，\(furniture.count) 件家具" }
        guard let focusedDesk else { return "" }
        guard let openDeskDrawer else { return "抽屉已关闭" }
        return "\(focusedDesk.drawerTitle(openDeskDrawer))已打开，\(deskContents[openDeskDrawer, default: []].count) 件物品"
    }

    var body: some View {
        GeometryReader { geometry in
            Group {
                if readyToRender {
                    NativeMiniatureSurface(signature: signature, scene: makeScene,
                        overview: overviewPose(in: geometry.size), focus: focusPose(aspectRatio: geometry.size.width / max(1, geometry.size.height)),
                        wardrobeID: focusedWardrobe?.id, wardrobeContents: wardrobeContents, openZones: openWardrobeZones, selectedSlot: highlightedWardrobeSlot,
                        deskID: focusedDesk?.id, openDrawer: openDeskDrawer, deskContents: deskContents, sceneTap: sceneTap,
                        showsPlacementGrid: showsPlacementGrid || isDragging, reduceMotion: reduceMotion,
                        transparentBackdrop: showsAmbientBackdrop || !overviewRooms.isEmpty, onSelect: onSelect ?? { _ in },
                        onWardrobeZone: onWardrobeZone, onWardrobeSlot: onWardrobeSlot, onDeskDrawer: onDeskDrawer, onItem: onItem)
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .overlay {
                if readyToRender && focusedWardrobe == nil && (!furniture.isEmpty || !overviewRooms.isEmpty) && previewKind == nil {
                    Color.clear.contentShape(Rectangle())
                        .gesture(SpatialTapGesture().onEnded { value in
                            guard onSelect != nil, !canDragFurniture else { return }
                            sceneTap = MiniatureSceneTap(location: value.location)
                        })
                        .accessibilityHidden(true)
                }
            }
            .overlay {
                if readyToRender && !overviewRooms.isEmpty {
                    emptyRoomLabels(in: geometry.size)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
            .highPriorityGesture(placementGesture(in: geometry.size),
                                 including: canDragFurniture ? .all : .subviews)
            .accessibilityLabel(sceneAccessibilityLabel)
            .accessibilityValue(sceneAccessibilityValue)
            .accessibilityActions {
                if let focusedDesk {
                    ForEach(DeskDrawer.allCases) { drawer in
                        Button(openDeskDrawer == drawer ? "关闭\(focusedDesk.drawerTitle(drawer))" : "打开\(focusedDesk.drawerTitle(drawer))") {
                            onDeskDrawer(drawer)
                        }
                    }
                }
            }
        }
        .task {
            // Let navigation and its first frame finish before allocating Metal surfaces.
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            readyToRender = true
        }
        .onDisappear { readyToRender = false }
    }

    // A selected piece can be moved across the whole scene, inside a scroll view.
    // Keep one recognizer on the stable scene container throughout the interaction.
    private func placementGesture(in size: CGSize) -> some Gesture {
        let threshold: CGFloat = 9
        // The placement sheets have no tap action. Let the system wait for a
        // real drag there so a touch-down inside a sheet does not start a move.
        return DragGesture(minimumDistance: onSelect == nil ? threshold : 0)
            .updating($isDragging) { value, dragged, _ in
                dragged = dragged || hypot(value.translation.width, value.translation.height) >= threshold
            }
            .onEnded { value in
                guard canDragFurniture, let selectedID, size.width > 0,
                      let item = furniture.first(where: { $0.id == selectedID }) else { return }
                let delta = value.translation
                if hypot(delta.width, delta.height) < threshold {
                    if onSelect != nil && !isDragging { sceneTap = MiniatureSceneTap(location: value.startLocation) }
                    return
                }
                let unit = Double(size.width) / Double(viewScale)
                let horizontal = Double(delta.width) / (unit * 0.7071)
                let vertical = Double(delta.height) / (unit * 0.4342)
                onMove(item.id, item.x + (horizontal + vertical) / 2,
                       item.z + (vertical - horizontal) / 2)
            }
    }

    /// Use the same orthographic camera as the rendered floor. Suppress overlapping
    /// labels when the user zooms out to a crowded floor or a small viewport.
    private func emptyRoomLabels(in size: CGSize) -> some View {
        let pose = overviewPose(in: size)
        let unit = size.width / CGFloat(max(0.001, 2 * pose.scale))
        let occupied = Set(furniture.map(\.roomID))
        var reserved: [CGRect] = []
        var points: [UUID: CGRect] = [:]
        let font = UIFont.systemFont(ofSize: 12, weight: .semibold)
        for room in overviewRooms where !occupied.contains(room.id) {
            let center = SIMD3<Float>(Float(room.x) + Float(room.width) / 2, 0, Float(room.y) + Float(room.depth) / 2)
            let vector = center - pose.target
            let x = size.width / 2 + CGFloat(simd_dot(vector, pose.right)) * unit
            let y = size.height / 2 - CGFloat(simd_dot(vector, pose.up)) * unit
            let measured = (room.name as NSString).size(withAttributes: [.font: font]).width
            let width = min(76, max(40, ceil(measured) + 14))
            let frame = CGRect(x: x - width / 2, y: y - 13, width: width, height: 26)
            guard CGRect(origin: .zero, size: size).contains(frame), !reserved.contains(where: { $0.intersects(frame) }) else { continue }
            reserved.append(frame.insetBy(dx: -2, dy: -1))
            points[room.id] = frame
        }
        return ZStack {
            ForEach(overviewRooms) { room in
                if let frame = points[room.id] {
                    Text(room.name).font(.caption.weight(.semibold)).foregroundStyle(NestStyle.ink)
                        .lineLimit(1).dynamicTypeSize(...DynamicTypeSize.large)
                        .padding(.horizontal, 6).frame(width: frame.width, height: frame.height - 2)
                        .background(NestStyle.paper.opacity(0.95), in: Capsule())
                        .position(x: frame.midX, y: frame.midY)
                }
            }
        }.frame(width: size.width, height: size.height)
    }

    private var signature: String {
        let objects = furniture.map { "\($0.id)|\($0.roomID)|\($0.kind.rawValue)|\($0.x)|\($0.z)|\($0.rotation)" }
        let rooms = overviewRooms.map { "\($0.id)|\($0.kind.rawValue)|\($0.x)|\($0.y)|\($0.width)|\($0.depth)" }
        return "\(width)|\(depth)|\(windowLevel)|\(isBedroom)|\(selectedID?.uuidString ?? "")|\(previewKind?.rawValue ?? "")|\(previewScene?.summary ?? "")|\(sceneDusk)|" +
            (objects + rooms).joined(separator: ";")
    }

    private func overviewPose(in size: CGSize) -> MiniatureCameraPose {
        if !overviewRooms.isEmpty {
            let axes = MiniatureCameraPose(target: .zero, yaw: .pi / 6, pitch: 0.91, radius: 46, scale: 1, focus: 0)
            let corners = overviewRooms.flatMap { room -> [SIMD3<Float>] in
                [Float(room.x), Float(room.x + room.width)].flatMap { x in
                    [Float(room.y), Float(room.y + room.depth)].flatMap { z in
                        [SIMD3<Float>(x, -0.12, z), SIMD3<Float>(x, 2.0, z)]
                    }
                }
            }
            let across = corners.map { simd_dot($0, axes.right) }
            let above = corners.map { simd_dot($0, axes.up) }
            let minX = across.min() ?? 0, maxX = across.max() ?? 1
            let minY = above.min() ?? 0, maxY = above.max() ?? 1
            let target = axes.right * ((minX + maxX) / 2) + axes.up * ((minY + maxY) / 2)
            let aspect = Float(size.width / max(size.height, 1))
            let scale = max((maxX - minX) / 2, (maxY - minY) * aspect / 2) * 1.07
            return MiniatureCameraPose(target: target, yaw: axes.yaw, pitch: axes.pitch, radius: axes.radius, scale: scale, focus: 0)
        }
        return MiniatureCameraPose(target: [0, isBedroom ? 0.60 : 0.50, 0], yaw: .pi / 4,
            pitch: atan2(13.2, Float(12 * sqrt(2.0))), radius: 21.5, scale: viewScale / 2, focus: 0)
    }

    private func focusPose(aspectRatio: CGFloat) -> MiniatureCameraPose? {
        if let desk = focusedDesk {
            let facing = Float(desk.rotation) * .pi / 2
            let center = SIMD3<Float>(Float(desk.x) - width / 2, 0.56, Float(desk.z) - depth / 2)
            // The slight offset leaves room for a drawer to slide toward the lens.
            let target = center + SIMD3<Float>(sin(facing) * 0.16, 0, cos(facing) * 0.16)
            return MiniatureCameraPose(target: target, yaw: facing - 0.22, pitch: 0.60, radius: 4.6,
                scale: max(1.32, Float(aspectRatio) * 0.94), focus: 1)
        }
        guard let wardrobe = focusedWardrobe else { return nil }
        return MiniatureCameraPose(target: [Float(wardrobe.x) - width / 2, 1.00, Float(wardrobe.z) - depth / 2],
            yaw: Float(wardrobe.rotation) * .pi / 2, pitch: 0.105, radius: 4.8,
            scale: max(1.40, Float(aspectRatio) * 1.11), focus: 1)
    }

    private func makeScene() -> Entity {
        if !overviewRooms.isEmpty { return makeHomeOverview() }
        let scene = Entity()
        let shell = Entity()
        shell.name = "room-shell"
        scene.addChild(shell)
        let furnishings = Entity()
        furnishings.name = "room-furnishings"
        scene.addChild(furnishings)
        let w = width, d = depth

        let sun = DirectionalLight()
        sun.light.color = sceneDusk ? UIColor(red: 1, green: 0.82, blue: 0.68, alpha: 1)
            : UIColor(red: 1, green: 0.94, blue: 0.83, alpha: 1)
        sun.light.intensity = sceneDusk ? 1950 : (isBedroom ? 3200 : 2400)
        sun.shadow = .init()
        sun.look(at: .zero, from: isBedroom ? [1.4, 6, 4.8] : [4, 9, 5], relativeTo: nil)
        scene.addChild(sun)
        let fill = PointLight()
        fill.light.intensity = isBedroom ? 365 : 450
        fill.light.attenuationRadius = 25
        fill.position = isBedroom ? [4, 2.8, 6] : [-3, 5, 4]
        scene.addChild(fill)
        if isBedroom {
            let bounce = PointLight()
            bounce.light.color = UIColor(red: 0.84, green: 0.91, blue: 1, alpha: 1)
            bounce.light.intensity = 265
            bounce.light.attenuationRadius = 15
            bounce.position = [-4, 3, -2]
            scene.addChild(bounce)
        }

        // A single room has a cutaway shell. The floor overview above stays
        // unobstructed, and the shell fades out when a drawer or wardrobe opens.
        if isBedroom && w >= 3 && d >= 3 {
            addBedroomShell(to: shell, width: w, depth: d)
        } else {
            addStandardShell(to: shell, width: w, depth: d)
        }

        if let previewKind { addPreview(previewKind, to: shell) }
        else {
            if furniture.contains(where: { $0.id == selectedID }) {
                addPlacementGrid(to: shell, width: w, depth: d)
            }
            for item in furniture {
                let usesInteractiveWardrobe = item.kind == .wardrobe
                let usesInteractiveDesk = item.kind == .desk
                let entity: Entity
                if usesInteractiveWardrobe { entity = BedroomWardrobeModel.make() }
                else if usesInteractiveDesk { entity = InteractiveDeskModel.make() }
                else { entity = makeFurniture(item.kind, styledBedroom: isBedroom, wardrobeDoors: 3) }
                entity.name = item.id.uuidString
                entity.position = [Float(item.x) - w / 2, 0.04, Float(item.z) - d / 2]
                entity.orientation = simd_quatf(angle: Float(item.rotation) * .pi / 2, axis: [0, 1, 0])
                // The room overview can select a desk anywhere on its visible body;
                // in the close view, drawer hits follow the actual sliding faces.
                if !usesInteractiveWardrobe { entity.generateCollisionShapes(recursive: true) }
                entity.components.set(InputTargetComponent())
                if isBedroom { addBedroomContactShadow(to: entity, kind: item.kind) }
                if usesInteractiveWardrobe || usesInteractiveDesk { addFocusFloor(to: entity) }
                if item.id == selectedID {
                    addPlacementOutline(to: entity, width: Float(item.kind.width), depth: Float(item.kind.depth))
                }
                furnishings.addChild(entity)
            }
        }
        return scene
    }

    private var floorFinish: UIColor { UIColor(red: 0.88, green: 0.80, blue: 0.68, alpha: 1) }

    private func makeHomeOverview() -> Entity {
        let scene = Entity()
        let rooms = Entity()
        rooms.name = "room-furnishings"
        scene.addChild(rooms)
        let light = DirectionalLight()
        light.light.color = sceneDusk ? UIColor(red: 1, green: 0.79, blue: 0.64, alpha: 1) : UIColor(red: 1, green: 0.96, blue: 0.87, alpha: 1)
        light.light.intensity = sceneDusk ? 2300 : 3250
        light.look(at: .zero, from: [4, 9, 5], relativeTo: nil)
        scene.addChild(light)

        let furnitureByRoom = Dictionary(grouping: furniture, by: \.roomID)
        for room in overviewRooms {
            let tile = Entity()
            tile.name = room.id.uuidString
            let w = Float(room.width), d = Float(room.depth)
            tile.position = [Float(room.x) + w / 2, 0, Float(room.y) + d / 2]
            let floor = box(tile, [w - 0.13, 0.11, d - 0.13], [0, -0.055, 0], floorFinish, radius: 0.045)
            floor.generateCollisionShapes(recursive: false)
            // A low cutaway edge makes each footprint legible without hiding its contents.
            let edge = room.kind == .bedroom || room.kind == .bathroom ? sky : sageLight
            box(tile, [w - 0.12, 0.38, 0.095], [0, 0.15, -d / 2 + 0.09], cream, radius: 0.033)
            box(tile, [0.095, 0.38, d - 0.12], [-w / 2 + 0.09, 0.15, 0], edge, radius: 0.033)
            for index in 1..<max(1, Int(d)) {
                box(tile, [w - 0.26, 0.008, 0.016], [0, 0.002, Float(index) - d / 2], wood, radius: 0.002)
            }
            // Every marker is backed by one saved placement. Empty rooms stay empty.
            for item in furnitureByRoom[room.id, default: []] {
                let marker = makeFurniture(item.kind)
                marker.name = item.id.uuidString
                marker.position = [Float(item.x) - w / 2, 0.017, Float(item.z) - d / 2]
                marker.orientation = simd_quatf(angle: Float(item.rotation) * .pi / 2, axis: [0, 1, 0])
                let footprint = marker.visualBounds(relativeTo: marker).extents
                // The overview only needs a single hit volume per piece. Individual drawer
                // faces and wardrobe doors are selectable after entering the room.
                marker.components.set(CollisionComponent(shapes: [
                    ShapeResource.generateBox(size: footprint).offsetBy(translation: SIMD3<Float>(0, footprint.y / 2, 0))
                ]))
                addContactShadow(to: marker, footprint: footprint, opacity: 0.55)
                tile.addChild(marker)
            }
            rooms.addChild(tile)
        }
        return scene
    }

    private func addStandardShell(to scene: Entity, width w: Float, depth d: Float) {
        box(scene, [w + 0.25, 0.20, d + 0.25], [0, -0.12, 0], wood, radius: 0.10)
        // Fine, staggered timber strips supply material detail without clutter.
        let plankCount = max(8, Int(d * 3))
        for index in 0..<plankCount {
            let z = -d / 2 + (Float(index) + 0.5) * d / Float(plankCount)
            let tint = Float(index % 3) * 0.016
            box(scene, [w - 0.03, 0.025, d / Float(plankCount) - 0.018], [0, 0.005, z],
                UIColor(red: CGFloat(0.82 + tint), green: CGFloat(0.69 + tint), blue: CGFloat(0.52 + tint), alpha: 1), radius: 0.012)
            for joint in 0..<3 {
                let x = -w / 2 + w * (Float(joint) + (index.isMultiple(of: 2) ? 0.35 : 0.75)) / 3
                box(scene, [0.012, 0.003, d / Float(plankCount) - 0.035], [x, 0.022, z], woodDark.withAlphaComponent(0.2), radius: 0)
            }
        }
        let wallHeight: Float = 2.05
        box(scene, [w + 0.18, wallHeight, 0.14], [0, wallHeight / 2, -d / 2], cream, radius: 0.055)
        box(scene, [0.14, wallHeight, d], [-w / 2, wallHeight / 2, 0], ivory, radius: 0.055)
        box(scene, [w, 0.10, 0.06], [0, 0.10, -d / 2 + 0.09], ivory, radius: 0.02)
        box(scene, [0.06, 0.10, d], [-w / 2 + 0.09, 0.10, 0], ivory, radius: 0.02)
        guard w >= 2.5 else { return }
        let windowX = w * 0.10
        let wall = -d / 2
        addWindowArch(to: scene, at: [windowX, 0.83, wall + 0.13],
                      width: 1.55, straightHeight: 0.59, archHeight: 0.43, material: ivory)
        let glass = sceneDusk ? UIColor(red: 0.57, green: 0.57, blue: 0.77, alpha: 1)
            : UIColor(red: 0.98, green: 0.86, blue: 0.67, alpha: 1)
        addWindowArch(to: scene, at: [windowX, 0.90, wall + 0.183],
                      width: 1.29, straightHeight: 0.50, archHeight: 0.34, material: glass)
        box(scene, [0.045, 0.83, 0.045], [windowX, 1.315, wall + 0.227], ivory, radius: 0.009)
        box(scene, [1.31, 0.045, 0.045], [windowX, 1.31, wall + 0.227], ivory, radius: 0.009)
        box(scene, [1.69, 0.08, 0.29], [windowX, 0.84, wall + 0.22], wood, radius: 0.028)
    }

    private func addWindowArch(to scene: Entity, at base: SIMD3<Float>, width: Float, straightHeight: Float,
                               archHeight: Float, material: UIColor) {
        let upper = ModelEntity(mesh: .generateSphere(radius: 1),
                                materials: [SimpleMaterial(color: material, roughness: 0.92, isMetallic: false)])
        upper.scale = [width / 2, archHeight, 0.034]
        upper.position = base + [0, straightHeight, 0]
        scene.addChild(upper)
        box(scene, [width, straightHeight, 0.071], base + [0, straightHeight / 2, 0], material, radius: 0.006)
    }

    private func addBedroomShell(to scene: Entity, width w: Float, depth d: Float) {
        let back = -d / 2 - 0.04
        let left = -w / 2 - 0.04
        let wallHeight: Float = 2.28
        let board: Float = 0.42
        let plaster = UIColor(red: 0.88, green: 0.80, blue: 0.69, alpha: 1)
        let wallSide = UIColor(red: 0.62, green: 0.73, blue: 0.67, alpha: 1)
        let trim = UIColor(red: 0.88, green: 0.87, blue: 0.80, alpha: 1)
        box(scene, [w + 0.22, 0.23, d + 0.22], [0, -0.145, 0], oakShadow, radius: 0.095)
        box(scene, [w + 0.19, 0.075, d + 0.19], [0, -0.048, 0], oak, radius: 0.042)

        let rows = max(1, Int(ceil(d / board)))
        let rowDepth = d / Float(rows)
        for row in 0..<rows {
            let z = -d / 2 + (Float(row) + 0.5) * rowDepth
            var start = -w / 2
            var piece = 0
            while start < w / 2 - 0.03 {
                let length = piece == 0 ? 0.65 + Float(row % 3) * 0.55 : 2.15
                let end = min(w / 2, start + length)
                let gain = CGFloat((row * 11 + piece * 7) % 9) * 0.008
                let grain = UIColor(red: 0.76 + gain, green: 0.61 + gain, blue: 0.43 + gain, alpha: 1)
                box(scene, [max(0.015, end - start - 0.013), 0.028, rowDepth - 0.011],
                    [(start + end) / 2, 0.006, z], grain, radius: 0.013)
                start = end
                piece += 1
            }
        }

        box(scene, [w + 0.17, wallHeight, 0.16], [0, wallHeight / 2, back], plaster, radius: 0.045)
        box(scene, [0.16, wallHeight, d + 0.10], [left, wallHeight / 2, 0], wallSide, radius: 0.045)
        box(scene, [w + 0.16, 0.065, 0.17], [0, wallHeight, back], trim, radius: 0.022)
        box(scene, [0.17, 0.065, d + 0.11], [left, wallHeight, 0], trim, radius: 0.022)
        box(scene, [w, 0.18, 0.065], [0, 0.11, back + 0.12], trim, radius: 0.016)
        box(scene, [0.065, 0.18, d], [left + 0.12, 0.11, 0], trim, radius: 0.016)
        box(scene, [w, 0.03, 0.085], [0, 0.205, back + 0.12], oak, radius: 0.014)
        box(scene, [0.085, 0.03, d], [left + 0.12, 0.205, 0], oak, radius: 0.014)
        box(scene, [w, 0.035, 0.035], [0, 0.71, back + 0.088], trim, radius: 0.012)
        box(scene, [0.035, 0.035, d], [left + 0.088, 0.71, 0], trim, radius: 0.012)

        let windowX = w * 0.22
        let windowWidth = min(1.90, w * 0.43)
        let windowY: Float = 1.45
        box(scene, [windowWidth + 0.33, 1.35, 0.08], [windowX, windowY, back + 0.105], ivory, radius: 0.04)
        let glass = sceneDusk ? UIColor(red: 0.57, green: 0.57, blue: 0.77, alpha: 1)
            : UIColor(red: 0.98, green: windowLevel > 1 ? 0.90 : 0.85, blue: 0.69, alpha: 1)
        box(scene, [windowWidth, 1.04, 0.025], [windowX, windowY, back + 0.156], glass, radius: 0.019)
        box(scene, [windowWidth - 0.025, 0.31, 0.023], [windowX, 1.09, back + 0.172],
            UIColor(red: 0.73, green: 0.83, blue: 0.76, alpha: 1), radius: 0.016)
        box(scene, [0.061, 1.10, 0.046], [windowX, windowY, back + 0.196], ivory, radius: 0.013)
        box(scene, [windowWidth + 0.035, 0.061, 0.046], [windowX, windowY - 0.12, back + 0.196], ivory, radius: 0.013)
        box(scene, [windowWidth + 0.44, 0.11, 0.31], [windowX, 0.78, back + 0.20], oak, radius: 0.038)

        if windowLevel >= 3 {
            for x: Float in [-0.38, 0.40] {
                box(scene, [0.18, 0.18, 0.18], [windowX + x, 0.91, back + 0.25], oak, radius: 0.04)
                let leaf = ModelEntity(mesh: .generateSphere(radius: 0.16), materials: [SimpleMaterial(color: sage, roughness: 0.85, isMetallic: false)])
                leaf.position = [windowX + x, 1.10, back + 0.25]; scene.addChild(leaf)
            }
        }
        let rugX = -w * 0.10
        let rugZ = d * 0.19
        let rugW = w * 0.50
        let rugD = d * 0.49
        let rugEdge = UIColor(red: 0.69, green: 0.63, blue: 0.51, alpha: 1)
        let rugField = UIColor(red: 0.85, green: 0.76, blue: 0.62, alpha: 1)
        box(scene, [rugW, 0.022, rugD], [rugX, 0.024, rugZ], rugEdge, radius: 0.010)
        box(scene, [rugW * 0.94, 0.010, rugD * 0.92], [rugX, 0.037, rugZ], rugField, radius: 0.005)
        let woven = UIColor(red: 0.77, green: 0.68, blue: 0.54, alpha: 1)
        for end: Float in [-1, 1] {
            let bandZ = rugZ + rugD * end * 0.38
            box(scene, [rugW * 0.90, 0.006, 0.045], [rugX, 0.043, bandZ], woven, radius: 0.003)
            box(scene, [rugW * 0.90, 0.006, 0.020], [rugX, 0.043, bandZ - end * 0.073], woven, radius: 0.003)
        }

        // Project the four window panes diagonally onto the floor.
        var glow = UnlitMaterial(color: UIColor(red: 1, green: 0.94, blue: 0.77, alpha: 1), applyPostProcessToneMap: false)
        glow.blending = .transparent(opacity: .init(scale: sceneDusk ? 0.12 : 0.46))
        var panes: [FloorMark] = []
        for x: Float in [-0.27, 0.27] {
            for z: Float in [-0.32, 0.32] {
                panes.append(FloorMark(x: x * windowWidth, z: z, width: windowWidth * 0.45, depth: 0.57))
            }
        }
        let windowLight = Entity()
        windowLight.position = [windowX - min(0.5, w * 0.12), 0, -d * 0.20]
        addFloorMarks(panes, y: 0.047, material: glow, to: windowLight, shear: -min(0.38, w * 0.12))
        scene.addChild(windowLight)
    }

    private func addPreview(_ kind: HabitatKind, to scene: Entity) {
        func put(_ kind: FurnitureKind, x: Float, z: Float, turn: Float = 0) {
            let entity = makeFurniture(kind)
            entity.position = [x, 0.04, z]
            entity.orientation = simd_quatf(angle: turn, axis: [0, 1, 0])
            scene.addChild(entity)
        }
        switch kind {
        case .home:
            put(.cabinet, x: -1.9, z: -1.75)
            put(.shelf, x: 1.85, z: -1.9)
            put(.table, x: 0.4, z: 0.65)
            // Two small chairs; useful furnishing, no piles of decoration.
            for x: Float in [-0.85, 1.65] {
                box(scene, [0.48, 0.08, 0.48], [x, 0.55, 0.65], sage, radius: 0.05)
                box(scene, [0.48, 0.65, 0.07], [x, 0.78, 0.88], sage, radius: 0.04)
                for dx: Float in [-0.17, 0.17] { for dz: Float in [-0.17, 0.17] {
                    box(scene, [0.055, 0.5, 0.055], [x + dx, 0.26, 0.65 + dz], woodDark, radius: 0.02)
                }}
            }
        case .workspace:
            put(.desk, x: -0.4, z: -0.4)
            put(.shelf, x: 1.7, z: -1.9)
            put(.cabinet, x: -1.9, z: -1.7)
        case .dorm:
            let style = previewScene?.bedStyle ?? .loftDesk
            if style == .single {
                put(.bed, x: -1.55, z: -0.45)
                put(.desk, x: 1.15, z: 0.6)
                put(.wardrobe, x: 1.75, z: -1.8)
                return
            }
            if style == .loftDesk { put(.desk, x: -1.15, z: -0.4) }
            else {
                let lowerBed = makeFurniture(.bed)
                lowerBed.scale = [1, 0.6, 1]
                lowerBed.position = [-1.15, 0.05, -0.4]
                scene.addChild(lowerBed)
            }
            put(.wardrobe, x: 1.75, z: -1.8)
            let bed = makeFurniture(.bed)
            bed.scale = [1, 0.6, 1]
            bed.position = [-1.15, 1.85, -0.4]
            scene.addChild(bed)
            for x: Float in [-2.12, -0.18] { for z: Float in [-1.72, 0.92] {
                box(scene, [0.09, 1.95, 0.09], [x, 0.99, z], woodDark, radius: 0.025)
            }}
            for y in stride(from: Float(0.22), through: 1.7, by: 0.3) {
                box(scene, [0.43, 0.055, 0.08], [-0.18, y, 1.01], wood, radius: 0.02)
            }
        }
    }

    private func makeFurniture(_ kind: FurnitureKind, styledBedroom: Bool = false, wardrobeDoors: Int = 2) -> Entity {
        let e = Entity()
        let w = Float(kind.width), d = Float(kind.depth)
        func piece(_ size: SIMD3<Float>, _ at: SIMD3<Float>, _ color: UIColor, radius: Float = 0.035) {
            box(e, size, at, color, radius: radius)
        }
        switch kind {
        case .bedside, .shoes:
            let height: Float = kind == .bedside ? 0.81 : 1.18
            let count = kind == .bedside ? 2 : 3
            let panel = (height - 0.13) / Float(count)
            piece([w, height - 0.1, d], [0, height / 2 + 0.05, 0], woodDark)
            piece([w + 0.06, 0.08, d + 0.06], [0, height + 0.04, 0], wood)
            for index in 0..<count {
                let y = 0.11 + panel * (Float(index) + 0.5)
                piece([w - 0.06, panel - 0.022, 0.055], [0, y, d / 2], cream, radius: 0.024)
                piece([w * 0.2, 0.035, 0.045], [0, y + 0.04, d / 2 + 0.05], brass, radius: 0.014)
            }
            for x in [-w * 0.38, w * 0.38] { for z in [-d * 0.32, d * 0.32] {
                piece([0.08, 0.15, 0.08], [x, 0.075, z], woodDark)
            }}
        case .cabinet, .wardrobe:
            let h: Float = kind == .wardrobe ? 1.85 : 1.06
            piece([w, h - 0.12, d], [0, h / 2 + 0.07, 0], kind == .wardrobe ? ivory : sage)
            piece([w + 0.06, 0.09, d + 0.04], [0, h + 0.045, 0], wood)
            let doorCount = kind == .wardrobe ? wardrobeDoors : 2
            let doorWidth = w / Float(doorCount)
            for index in 0..<doorCount {
                let x = -w / 2 + (Float(index) + 0.5) * doorWidth
                let panelColor = kind == .wardrobe ? cream : sageLight
                piece([doorWidth - 0.055, h - 0.24, 0.045], [x, h / 2 + 0.1, d / 2 + 0.018], panelColor)
                if doorCount == 3 {
                    piece([doorWidth - 0.13, h - 0.42, 0.024], [x, h / 2 + 0.1, d / 2 + 0.047], ivory)
                }
                let knobX = x + doorWidth * (index == 0 ? 0.32 : -0.32)
                piece([0.045, 0.16, 0.06], [knobX, h * 0.55, d / 2 + 0.065], brass, radius: 0.02)
            }
            for x in [-w * 0.38, w * 0.38] { for z in [-d * 0.32, d * 0.32] {
                piece([0.09, 0.17, 0.09], [x, 0.09, z], woodDark)
            }}
        case .desk, .table:
            piece([w, 0.13, d], [0, 0.85, 0], wood, radius: 0.065)
            for x in [-w * 0.41, w * 0.41] { for z in [-d * 0.34, d * 0.34] {
                piece([0.085, 0.80, 0.085], [x, 0.42, z], woodDark, radius: 0.025)
            }}
            if kind == .desk {
                piece([0.60, 0.47, d * 0.85], [w * 0.28, 0.56, 0], ivory)
                for y: Float in [0.44, 0.66] {
                    piece([0.54, 0.20, 0.025], [w * 0.28, y, d * 0.43], cream)
                    piece([0.16, 0.025, 0.035], [w * 0.28, y, d * 0.46], brass, radius: 0.01)
                }
                piece([0.18, 0.025, 0.3], [-0.28, 0.94, -0.15], woodDark)
                piece([0.07, 0.25, 0.07], [-0.28, 1.05, -0.15], woodDark)
                piece([0.72, 0.44, 0.055], [-0.28, 1.31, -0.15], woodDark)
                piece([0.65, 0.36, 0.015], [-0.28, 1.31, -0.115], sky)
                piece([0.52, 0.035, 0.19], [-0.28, 0.94, 0.26], ivory)
            } else {
                piece([0.32, 0.045, 0.25], [0.25, 0.95, 0.1], cream)
                piece([0.28, 0.035, 0.23], [0.23, 0.985, 0.1], sageLight)
            }
        case .shelf:
            for x in [-w / 2 + 0.05, w / 2 - 0.05] {
                piece([0.09, 1.75, d], [x, 0.9, 0], wood)
            }
            for y: Float in [0.13, 0.65, 1.18, 1.75] {
                piece([w, 0.075, d], [0, y, 0], wood)
            }
            piece([w - 0.12, 1.62, 0.04], [0, 0.9, -d / 2 + 0.02], cream)
            for i in 0..<5 {
                let x = -w * 0.35 + Float(i) * 0.16
                piece([0.11, 0.28 + Float(i % 2) * 0.06, d * 0.65], [x, 0.85, 0], i.isMultiple(of: 2) ? sage : ivory, radius: 0.018)
            }
            piece([0.42, 0.29, d * 0.75], [w * 0.17, 0.32, 0], sageLight)
        case .bed:
            piece([w, 0.25, d], [0, 0.29, 0], wood)
            piece([w - 0.1, 0.21, d - 0.12], [0, 0.51, 0], ivory, radius: 0.10)
            piece([w - 0.08, 0.10, d * 0.57], [0, 0.65, d * 0.17], sageLight, radius: 0.065)
            piece([w * 0.65, 0.16, 0.50], [0, 0.69, -d * 0.32], cream, radius: 0.075)
            piece([w, 0.70, 0.12], [0, 0.51, -d / 2], wood)
            if styledBedroom {
                let padding = UIColor(red: 0.55, green: 0.66, blue: 0.68, alpha: 1)
                let linen = UIColor(red: 0.65, green: 0.73, blue: 0.72, alpha: 1)
                let tuck = UIColor(red: 0.47, green: 0.60, blue: 0.61, alpha: 1)
                piece([w * 0.87, 0.51, 0.085], [0, 0.58, -d / 2 + 0.066], padding, radius: 0.040)
                piece([w * 0.95, 0.115, d * 0.55], [0, 0.676, d * 0.17], linen, radius: 0.055)
                piece([w * 0.96, 0.20, 0.10], [0, 0.62, d * 0.438], linen, radius: 0.048)
                piece([w * 0.94, 0.026, 0.095], [0, 0.741, -d * 0.098], tuck, radius: 0.013)
                for x in [-w * 0.22, w * 0.22] {
                    piece([w * 0.39, 0.17, 0.53], [x, 0.761, -d * 0.30], ivory, radius: 0.080)
                }
            }
        case .sofa:
            piece([w, 0.54, d], [0, 0.42, 0], sage)
            piece([w, 0.68, 0.22], [0, 0.73, -d / 2 + 0.1], sageLight)
            for x in [-w * 0.46, w * 0.46] { piece([0.20, 0.45, d], [x, 0.65, 0], sageLight) }
            for x in [-w * 0.23, w * 0.23] { piece([w * 0.4, 0.16, d * 0.77], [x, 0.72, 0.08], sageLight) }
        }
        return e
    }

    private struct FloorMark {
        let x: Float
        let z: Float
        let width: Float
        let depth: Float
    }

    private func addPlacementGrid(to scene: Entity, width: Float, depth: Float) {
        let thickness: Float = 0.021
        var marks: [FloorMark] = []
        for x in stride(from: -width / 2 + 1, to: width / 2, by: 1) {
            marks.append(FloorMark(x: x, z: 0, width: thickness, depth: depth - 0.07))
        }
        for z in stride(from: -depth / 2 + 1, to: depth / 2, by: 1) {
            marks.append(FloorMark(x: 0, z: z, width: width - 0.07, depth: thickness))
        }
        var material = UnlitMaterial(color: ivory, applyPostProcessToneMap: false)
        material.blending = .transparent(opacity: .init(scale: 0.50))
        addFloorMarks(marks, y: isBedroom ? 0.052 : 0.029, material: material, to: scene, name: "placement-grid")
    }

    private func addPlacementOutline(to furniture: Entity, width: Float, depth: Float) {
        let x = width / 2 + 0.085
        let z = depth / 2 + 0.085
        let stroke: Float = 0.037
        let corner: Float = 0.22
        let cornerStroke: Float = 0.065
        var marks = [
            FloorMark(x: 0, z: z, width: 2 * x, depth: stroke),
            FloorMark(x: 0, z: -z, width: 2 * x, depth: stroke),
            FloorMark(x: x, z: 0, width: stroke, depth: 2 * z),
            FloorMark(x: -x, z: 0, width: stroke, depth: 2 * z)
        ]
        for signX: Float in [-1, 1] {
            for signZ: Float in [-1, 1] {
                marks.append(FloorMark(x: (x - corner / 2) * signX, z: z * signZ, width: corner, depth: cornerStroke))
                marks.append(FloorMark(x: x * signX, z: (z - corner / 2) * signZ, width: cornerStroke, depth: corner))
            }
        }
        let material = UnlitMaterial(color: UIColor(NestStyle.accent), applyPostProcessToneMap: false)
        addFloorMarks(marks, y: 0.018, material: material, to: furniture, name: "placement-outline")
    }

    @MainActor private static let wardrobeFloorTexture: TextureResource? = {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(data: nil, width: 160, height: 112, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: colorSpace,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        func wash(center: CGPoint, scale: CGSize, color: UIColor, alpha: [CGFloat], stops: [CGFloat]) {
            let colors = alpha.map { color.withAlphaComponent($0).cgColor }
            guard let gradient = CGGradient(colorsSpace: colorSpace, colors: colors as CFArray, locations: stops) else { return }
            context.saveGState()
            context.translateBy(x: center.x, y: center.y)
            context.scaleBy(x: scale.width, y: scale.height)
            context.drawRadialGradient(gradient, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: [])
            context.restoreGState()
        }
        wash(center: CGPoint(x: 80, y: 56), scale: CGSize(width: 65, height: 34),
             color: UIColor(red: 0.36, green: 0.27, blue: 0.20, alpha: 1),
             alpha: [0.39, 0.27, 0], stops: [0, 0.37, 1])
        guard let image = context.makeImage() else { return nil }
        return try? TextureResource(image: image, withName: "wardrobe-floor-light", options: .init(semantic: .color))
    }()

    private func addFocusFloor(to furniture: Entity) {
        guard let texture = Self.wardrobeFloorTexture else { return }
        var material = UnlitMaterial(applyPostProcessToneMap: false)
        material.color = .init(tint: .white, texture: .init(texture))
        material.blending = .transparent(opacity: .init(scale: 1))
        let ground = ModelEntity(mesh: .generatePlane(width: 3.10, depth: 2.18), materials: [material])
        ground.name = "furniture-focus-floor"
        ground.position.y = -0.009
        ground.isEnabled = false
        furniture.addChild(ground)
    }

    @MainActor private static let bedroomShadowTexture: TextureResource? = {
        let rgb = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(data: nil, width: 128, height: 128, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: rgb,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let umber = UIColor(red: 0.29, green: 0.21, blue: 0.15, alpha: 1)
        let colors = [0.55, 0.35, 0.15, 0].map { umber.withAlphaComponent(CGFloat($0)).cgColor }
        guard let gradient = CGGradient(colorsSpace: rgb, colors: colors as CFArray, locations: [0, 0.64, 0.84, 1]) else { return nil }
        let center = CGPoint(x: 64, y: 64)
        context.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: 63, options: [])
        guard let image = context.makeImage() else { return nil }
        return try? TextureResource(image: image, withName: "bedroom-furniture-shadow", options: .init(semantic: .color))
    }()

    private func addBedroomContactShadow(to furniture: Entity, kind: FurnitureKind) {
        addContactShadow(to: furniture, footprint: [Float(kind.width), 0, Float(kind.depth)], opacity: 0.82)
    }

    private func addContactShadow(to furniture: Entity, footprint: SIMD3<Float>, opacity: Float) {
        guard let texture = Self.bedroomShadowTexture else { return }
        var material = UnlitMaterial(applyPostProcessToneMap: false)
        material.color = .init(tint: .white, texture: .init(texture))
        material.blending = .transparent(opacity: .init(scale: opacity))
        let plane = ModelEntity(mesh: .generatePlane(width: footprint.x + 0.31, depth: footprint.z + 0.28), materials: [material])
        plane.name = "bedroom-contact-shadow"
        plane.position.y = 0.014
        furniture.addChild(plane)
    }

    private func addFloorMarks(_ marks: [FloorMark], y: Float, material: UnlitMaterial, to parent: Entity,
                               shear: Float = 0, name: String = "") {
        guard !marks.isEmpty else { return }
        var vertices: [SIMD3<Float>] = []
        var triangles: [UInt32] = []
        for mark in marks {
            let minX = mark.x - mark.width / 2
            let maxX = mark.x + mark.width / 2
            let minZ = mark.z - mark.depth / 2
            let maxZ = mark.z + mark.depth / 2
            let first = UInt32(vertices.count)
            vertices.append(contentsOf: [[minX + minZ * shear, y, minZ], [minX + maxZ * shear, y, maxZ],
                                        [maxX + maxZ * shear, y, maxZ], [maxX + minZ * shear, y, minZ]])
            triangles.append(contentsOf: [first, first + 1, first + 2, first, first + 2, first + 3])
        }
        var descriptor = MeshDescriptor()
        descriptor.positions = MeshBuffers.Positions(vertices)
        descriptor.primitives = .triangles(triangles)
        guard let mesh = try? MeshResource.generate(from: [descriptor]) else { return }
        // The floor marks are added after furniture collisions so they never intercept a tap.
        let entity = ModelEntity(mesh: mesh, materials: [material])
        entity.name = name
        parent.addChild(entity)
    }

    @discardableResult private func box(_ parent: Entity, _ size: SIMD3<Float>, _ at: SIMD3<Float>, _ color: UIColor, radius: Float) -> ModelEntity {
        let mesh = MeshResource.generateBox(size: size, cornerRadius: min(radius, min(size.x, size.y, size.z) / 2))
        let material = SimpleMaterial(color: color, roughness: 0.83, isMetallic: false)
        let entity = ModelEntity(mesh: mesh, materials: [material])
        entity.position = at
        parent.addChild(entity)
        return entity
    }

    private var wood: UIColor { UIColor(red: 0.72, green: 0.56, blue: 0.37, alpha: 1) }
    private var woodDark: UIColor { UIColor(red: 0.45, green: 0.34, blue: 0.23, alpha: 1) }
    private var cream: UIColor { UIColor(red: 0.90, green: 0.86, blue: 0.77, alpha: 1) }
    private var ivory: UIColor { UIColor(red: 0.97, green: 0.94, blue: 0.87, alpha: 1) }
    private var sage: UIColor { UIColor(red: 0.40, green: 0.52, blue: 0.42, alpha: 1) }
    private var sageLight: UIColor { UIColor(red: 0.66, green: 0.73, blue: 0.60, alpha: 1) }
    private var sky: UIColor { UIColor(red: 0.66, green: 0.82, blue: 0.83, alpha: 1) }
    private var brass: UIColor { UIColor(red: 0.63, green: 0.46, blue: 0.25, alpha: 1) }
    private var oak: UIColor { UIColor(red: 0.69, green: 0.53, blue: 0.36, alpha: 1) }
    private var oakShadow: UIColor { UIColor(red: 0.52, green: 0.40, blue: 0.29, alpha: 1) }
}

private struct MiniatureCameraPose: Equatable {
    var target: SIMD3<Float>
    var yaw: Float
    var pitch: Float
    var radius: Float
    var scale: Float
    var focus: Float

    func interpolated(to end: Self, progress: Float) -> Self {
        let deltaYaw = atan2(sin(end.yaw - yaw), cos(end.yaw - yaw))
        return Self(target: target + (end.target - target) * progress,
            yaw: yaw + deltaYaw * progress, pitch: pitch + (end.pitch - pitch) * progress,
            radius: radius + (end.radius - radius) * progress,
            scale: scale + (end.scale - scale) * progress,
            focus: focus + (end.focus - focus) * progress)
    }

    var location: SIMD3<Float> {
        let horizontalRadius = cos(pitch) * radius
        return target + [sin(yaw) * horizontalRadius, sin(pitch) * radius, cos(yaw) * horizontalRadius]
    }

    var right: SIMD3<Float> { [cos(yaw), 0, -sin(yaw)] }
    var up: SIMD3<Float> { [-sin(yaw) * sin(pitch), cos(pitch), -cos(yaw) * sin(pitch)] }
}

/// ARView's non-AR renderer avoids the RealityView compositor's first-frame
/// stall on this simulator. The scene and all interactions remain native RealityKit.
private struct NativeMiniatureSurface: UIViewRepresentable {
    let signature: String
    let scene: () -> Entity
    let overview: MiniatureCameraPose
    let focus: MiniatureCameraPose?
    let wardrobeID: UUID?
    let wardrobeContents: [BedroomWardrobeSlot: [DeskObjectVisual]]
    let openZones: Set<BedroomWardrobeZone>
    let selectedSlot: BedroomWardrobeSlot?
    let deskID: UUID?
    let openDrawer: DeskDrawer?
    let deskContents: [DeskDrawer: [DeskObjectVisual]]
    let sceneTap: MiniatureSceneTap?
    let showsPlacementGrid: Bool
    let reduceMotion: Bool
    let transparentBackdrop: Bool
    let onSelect: (UUID) -> Void
    let onWardrobeZone: (BedroomWardrobeZone) -> Void
    let onWardrobeSlot: (BedroomWardrobeSlot) -> Void
    let onDeskDrawer: (DeskDrawer) -> Void
    let onItem: (UUID) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> ARView {
        let view = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        if transparentBackdrop {
            view.isOpaque = false
            view.backgroundColor = .clear
            view.environment.background = .color(.clear)
        } else {
            view.environment.background = .color(UIColor(NestStyle.canvas))
        }
        view.renderOptions = [.disableMotionBlur, .disableDepthOfField, .disableCameraGrain, .disableAREnvironmentLighting, .disableHDR]
        view.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tap(_:))))
        context.coordinator.view = view
        return view
    }

    func updateUIView(_ view: ARView, context: Context) {
        let coordinator = context.coordinator
        coordinator.onSelect = onSelect
        coordinator.onWardrobeZone = onWardrobeZone
        coordinator.onWardrobeSlot = onWardrobeSlot
        coordinator.onDeskDrawer = onDeskDrawer
        coordinator.onItem = onItem
        if coordinator.signature != signature {
            coordinator.signature = signature
            coordinator.install(scene(), in: view)
        }
        coordinator.setGridVisible(showsPlacementGrid)
        coordinator.updateWardrobe(wardrobeID, contents: wardrobeContents, zones: openZones, slot: selectedSlot, animated: !reduceMotion)
        coordinator.updateDesk(deskID, openDrawer: openDrawer, contents: deskContents, animated: !reduceMotion)
        coordinator.moveCamera(to: focus ?? overview, animated: !reduceMotion)
        if let sceneTap { coordinator.handleSceneTap(sceneTap) }
    }

    static func dismantleUIView(_ view: ARView, coordinator: Coordinator) {
        coordinator.stopAnimations()
        coordinator.view = nil
        view.scene.anchors.removeAll()
        view.session.pause()
    }

    @MainActor
    final class Coordinator: NSObject {
        weak var view: ARView?
        var signature: String?
        var onSelect: (UUID) -> Void = { _ in }
        var onWardrobeZone: (BedroomWardrobeZone) -> Void = { _ in }
        var onWardrobeSlot: (BedroomWardrobeSlot) -> Void = { _ in }
        var onItem: (UUID) -> Void = { _ in }
        var onDeskDrawer: (DeskDrawer) -> Void = { _ in }
        private let anchor = AnchorEntity(world: .zero)
        private let camera = Entity()
        private var roomScene: Entity?
        private var roomShell: Entity?
        private var furnishings: Entity?
        private var activeWardrobe: Entity?
        private var activeDesk: Entity?
        private var activeDrawer: DeskDrawer?
        private var lastSceneTapID: UUID?
        private var renderedDeskContents: [DeskDrawer: [DeskObjectVisual]] = [:]
        private var furnitureInFrame: Entity?
        private var zones: Set<BedroomWardrobeZone> = []
        private var slot: BedroomWardrobeSlot?
        private var currentPose: MiniatureCameraPose?
        private var goalPose: MiniatureCameraPose?
        private var startPose: MiniatureCameraPose?
        private var transitionStart: CFTimeInterval = 0
        private var lastSurroundingsOpacity: Float?
        private var animationTimer: Timer?
        private var drawerMotion: [DrawerMotion] = []

        private struct DrawerMotion {
            let tray: Entity
            let drawer: DeskDrawer
            let desk: Entity
            let start: Float
            let end: Float
            let startTime: CFTimeInterval
        }

        func install(_ scene: Entity, in view: ARView) {
            roomScene?.removeFromParent()
            roomScene = scene
            roomShell = scene.findEntity(named: "room-shell")
            furnishings = scene.findEntity(named: "room-furnishings")
            activeWardrobe = nil
            activeDesk = nil
            renderedDeskContents = [:]
            drawerMotion.removeAll()
            furnitureInFrame = nil
            lastSurroundingsOpacity = nil
            if camera.parent == nil {
                anchor.addChild(camera)
                view.scene.addAnchor(anchor)
            }
            anchor.addChild(scene)
        }

        func updateWardrobe(_ id: UUID?, contents: [BedroomWardrobeSlot: [DeskObjectVisual]], zones: Set<BedroomWardrobeZone>, slot: BedroomWardrobeSlot?, animated: Bool) {
            let newWardrobe = id.flatMap { furnishings?.findEntity(named: $0.uuidString) }
            let changed = newWardrobe !== activeWardrobe
            if let newWardrobe {
                for value in BedroomWardrobeSlot.allCases {
                    if let anchor = newWardrobe.findEntity(named: "wardrobe-content-" + value.rawValue) {
                        let signature = (contents[value] ?? []).map { $0.id.uuidString + String($0.imageData?.hashValue ?? 0) }.joined()
                        if anchor.name != "" && anchor.components[WardrobeContentStamp.self]?.value != signature {
                            DeskObjectRenderer.populate(anchor, with: contents[value] ?? [])
                            anchor.components.set(WardrobeContentStamp(value: signature))
                        }
                    }
                }
            }
            guard changed || zones != self.zones || slot != self.slot else { return }
            if changed, let activeWardrobe {
                BedroomWardrobeModel.update(activeWardrobe, openZones: [], selectedSlot: nil, animated: animated)
            }
            activeWardrobe = newWardrobe
            self.zones = zones
            self.slot = slot
            lastSurroundingsOpacity = nil
            if let newWardrobe {
                furnitureInFrame = newWardrobe
                BedroomWardrobeModel.update(newWardrobe, openZones: zones, selectedSlot: slot, animated: animated && !changed)
            }
        }

        func updateDesk(_ id: UUID?, openDrawer: DeskDrawer?, contents: [DeskDrawer: [DeskObjectVisual]], animated: Bool) {
            let nextDesk = id.flatMap { furnishings?.findEntity(named: $0.uuidString) }
            let changed = nextDesk !== activeDesk
            if changed, let activeDesk {
                applyDrawerState(to: activeDesk, open: nil, animated: false)
            }
            activeDesk = nextDesk
            guard let nextDesk else {
                activeDrawer = nil
                renderedDeskContents = [:]
                if changed { lastSurroundingsOpacity = nil }
                return
            }
            if changed {
                furnitureInFrame = nextDesk
                lastSurroundingsOpacity = nil
            }
            if changed || contents != renderedDeskContents {
                for drawer in DeskDrawer.allCases where changed || contents[drawer] != renderedDeskContents[drawer] {
                    guard let anchor = InteractiveDeskModel.contentAnchor(in: nextDesk, drawer: drawer) else { continue }
                    DeskObjectRenderer.populate(anchor, with: contents[drawer] ?? [])
                }
                renderedDeskContents = contents
            }
            if changed || openDrawer != activeDrawer {
                activeDrawer = openDrawer
                applyDrawerState(to: nextDesk, open: openDrawer, animated: animated && !changed)
            }
        }

        private func applyDrawerState(to desk: Entity, open: DeskDrawer?, animated: Bool) {
            drawerMotion.removeAll()
            let startTime = CACurrentMediaTime()
            for drawer in DeskDrawer.allCases {
                guard let tray = InteractiveDeskModel.tray(in: desk, drawer: drawer) else { continue }
                let end: Float = open == drawer ? InteractiveDeskModel.drawerTravel : 0
                let start = InteractiveDeskModel.travel(of: tray)
                if animated && abs(end - start) > 0.0001 {
                    if open == drawer { InteractiveDeskModel.setContentsVisible(true, in: desk, drawer: drawer) }
                    drawerMotion.append(.init(tray: tray, drawer: drawer, desk: desk, start: start, end: end, startTime: startTime))
                } else {
                    InteractiveDeskModel.slide(tray, to: end)
                    InteractiveDeskModel.setContentsVisible(open == drawer, in: desk, drawer: drawer)
                }
            }
            if !drawerMotion.isEmpty { startAnimationTimer() }
        }

        func setGridVisible(_ visible: Bool) {
            roomShell?.findEntity(named: "placement-grid")?.isEnabled = visible
        }

        func moveCamera(to pose: MiniatureCameraPose, animated: Bool) {
            if !animated, let activeDesk, !drawerMotion.isEmpty {
                applyDrawerState(to: activeDesk, open: activeDrawer, animated: false)
            }
            guard pose != goalPose else {
                if !animated, startPose != nil {
                    startPose = nil
                    apply(pose)
                }
                if let currentPose { updateSurroundings(focus: currentPose.focus) }
                return
            }
            goalPose = pose
            startPose = nil
            guard let currentPose, animated else { apply(pose); return }
            startPose = currentPose
            transitionStart = CACurrentMediaTime()
            startAnimationTimer()
        }

        private func startAnimationTimer() {
            guard animationTimer == nil else { return }
            let timer = Timer(timeInterval: 1.0 / 60, target: self, selector: #selector(stepAnimations(_:)),
                              userInfo: nil, repeats: true)
            RunLoop.main.add(timer, forMode: .common)
            animationTimer = timer
        }

        func stopAnimations() {
            animationTimer?.invalidate()
            animationTimer = nil
            startPose = nil
            drawerMotion.removeAll()
        }

        @objc private func stepAnimations(_ timer: Timer) {
            let now = CACurrentMediaTime()
            if let startPose, let goalPose {
                let progress = Float(min(1, (now - transitionStart) / 0.54))
                apply(progress == 1 ? goalPose : startPose.interpolated(to: goalPose, progress: smooth(progress)))
                if progress == 1 { self.startPose = nil }
            }
            drawerMotion.removeAll { movement in
                let progress = Float(min(1, (now - movement.startTime) / 0.40))
                let travel = movement.start + (movement.end - movement.start) * smooth(progress)
                InteractiveDeskModel.slide(movement.tray, to: travel)
                if progress == 1 && movement.end == 0 {
                    InteractiveDeskModel.setContentsVisible(false, in: movement.desk, drawer: movement.drawer)
                }
                return progress == 1
            }
            if startPose == nil && drawerMotion.isEmpty { stopAnimations() }
        }

        private func smooth(_ progress: Float) -> Float {
            progress * progress * (3 - 2 * progress)
        }

        private func apply(_ pose: MiniatureCameraPose) {
            currentPose = pose
            var lens = OrthographicCameraComponent()
            lens.scale = pose.scale
            lens.scaleDirection = .horizontal
            lens.near = 0.05
            lens.far = 100
            camera.components.set(lens)
            camera.look(at: pose.target, from: pose.location, relativeTo: nil)
            updateSurroundings(focus: pose.focus)
        }

        private func updateSurroundings(focus: Float) {
            if focus == 0 && activeWardrobe == nil && activeDesk == nil { furnitureInFrame = nil }
            let opacity = 1 - min(1, focus * 1.8)
            guard opacity != lastSurroundingsOpacity else { return }
            lastSurroundingsOpacity = opacity
            func fade(_ entity: Entity?, opacity: Float) {
                guard let entity else { return }
                entity.isEnabled = opacity > 0.001
                if opacity < 1 { entity.components.set(OpacityComponent(opacity: opacity)) }
                else { entity.components.remove(OpacityComponent.self) }
            }
            fade(roomShell, opacity: opacity)
            guard let furnishings else { return }
            for entity in furnishings.children {
                let inFrame = entity === furnitureInFrame
                fade(entity, opacity: inFrame ? 1 : opacity)
                fade(entity.findEntity(named: "placement-outline"), opacity: opacity)
                fade(entity.findEntity(named: "bedroom-contact-shadow"), opacity: inFrame ? opacity : 1)
                fade(entity.findEntity(named: "furniture-focus-floor"), opacity: inFrame ? 1 - opacity : 0)
            }
        }

        @objc func tap(_ gesture: UITapGestureRecognizer) {
            guard let view, let activeWardrobe,
                  let hit = view.entity(at: gesture.location(in: view)),
                  sequence(first: hit, next: { $0.parent }).contains(where: { $0 === activeWardrobe }) else { return }
            for entity in sequence(first: hit, next: { $0.parent }) {
                if entity.name.hasPrefix("inventory-"), let id = UUID(uuidString: String(entity.name.dropFirst(10))) { onItem(id); return }
                if entity.name.hasPrefix("wardrobe-slot-"),
                   let slot = BedroomWardrobeSlot(rawValue: String(entity.name.dropFirst("wardrobe-slot-".count))) {
                    onWardrobeSlot(slot)
                    return
                }
                if entity.name.hasPrefix("wardrobe-zone-"),
                   let zone = BedroomWardrobeZone(rawValue: String(entity.name.dropFirst("wardrobe-zone-".count))) {
                    onWardrobeZone(zone)
                    return
                }
            }
        }

        func handleSceneTap(_ tap: MiniatureSceneTap) {
            guard tap.id != lastSceneTapID else { return }
            lastSceneTapID = tap.id
            // The surface is being updated by SwiftUI when this request arrives.
            DispatchQueue.main.async { [weak self] in
                guard let self, tap.id == self.lastSceneTapID, let view = self.view else { return }
                if let hit = view.entity(at: tap.location) {
                    for entity in sequence(first: hit, next: { $0.parent }) {
                        if entity.name.hasPrefix("inventory-"), let id = UUID(uuidString: String(entity.name.dropFirst(10))) { self.onItem(id); return }
                    }
                }
                if let desk = self.activeDesk {
                    if let drawer = self.projectedDrawer(at: tap.location, in: desk, viewport: view.bounds.size) {
                        self.onDeskDrawer(drawer)
                    }
                } else if self.activeWardrobe == nil,
                          let id = self.overviewFurniture(at: tap.location, in: view) {
                    self.onSelect(id)
                }
            }
        }

        private func overviewFurniture(at point: CGPoint, in view: ARView) -> UUID? {
            guard let pose = currentPose, pose.focus < 0.001, view.bounds.width > 0 else { return nil }
            // Parallel rays follow the orthographic camera used to render the room.
            let unitsPerPoint = 2 * pose.scale / Float(view.bounds.width)
            let origin = pose.location
                + pose.right * (Float(point.x - view.bounds.midX) * unitsPerPoint)
                + pose.up * (Float(view.bounds.midY - point.y) * unitsPerPoint)
            let direction = simd_normalize(pose.target - pose.location)
            for hit in view.scene.raycast(origin: origin, direction: direction) {
                var entity = hit.entity
                while let parent = entity.parent, parent !== furnishings { entity = parent }
                if entity.parent === furnishings, let id = UUID(uuidString: entity.name) { return id }
            }
            return nil
        }

        // Hit areas follow the actual model faces, including each slide position.
        private func projectedDrawer(at point: CGPoint, in desk: Entity, viewport: CGSize) -> DeskDrawer? {
            guard let pose = currentPose, viewport.width > 0, viewport.height > 0 else { return nil }
            let scale = Float(viewport.width) / (2 * pose.scale)
            let right = pose.right
            let up = pose.up

            let ordered = activeDrawer.map { active in [active] + DeskDrawer.allCases.filter { $0 != active } } ?? DeskDrawer.allCases
            for drawer in ordered {
                let key = "desk-drawer-\(drawer.rawValue)"
                guard let tray = InteractiveDeskModel.tray(in: desk, drawer: drawer),
                      let face = tray.children.first(where: { $0.name == key }) else { continue }
                let bounds = face.visualBounds(recursive: false, relativeTo: face)
                let corners = [SIMD3<Float>(bounds.min.x, bounds.min.y, bounds.max.z),
                               SIMD3<Float>(bounds.max.x, bounds.min.y, bounds.max.z),
                               SIMD3<Float>(bounds.max.x, bounds.max.y, bounds.max.z),
                               SIMD3<Float>(bounds.min.x, bounds.max.y, bounds.max.z)]
                let polygon = corners.map { corner in
                    let relative = face.convert(position: corner, to: nil) - pose.target
                    return CGPoint(x: viewport.width / 2 + CGFloat(simd_dot(relative, right) * scale),
                                   y: viewport.height / 2 - CGFloat(simd_dot(relative, up) * scale))
                }
                let path = UIBezierPath()
                path.move(to: polygon[0])
                polygon.dropFirst().forEach { path.addLine(to: $0) }
                path.close()
                if path.contains(point) { return drawer }
            }
            return nil
        }
    }
}


@MainActor
private enum DeskObjectRenderer {
    static func populate(_ anchor: Entity, with items: [DeskObjectVisual]) {
        anchor.children.removeAll()
        for (index, item) in items.prefix(8).enumerated() {
            let columns = items.count > 4 ? 3 : 2
            let rows = (min(items.count, 8) + columns - 1) / columns
            let column = index % columns
            let row = index / columns
            let width: Float = columns == 3 ? 0.126 : 0.18
            let startX: Float = columns == 3 ? -0.165 : -0.12
            let gapX: Float = columns == 3 ? 0.165 : 0.24
            let gapZ: Float = rows == 3 ? 0.105 : 0.14
            let object = makeObject(item, width: width, depth: gapZ - 0.017)
            object.position = [startX + Float(column) * gapX, 0, 0.10 - Float(row) * gapZ]
            object.name = "inventory-" + item.id.uuidString
            object.generateCollisionShapes(recursive: true)
            anchor.addChild(object)
        }
    }

    private static func makeObject(_ item: DeskObjectVisual, width: Float, depth: Float) -> Entity {
        let root = Entity()
        let classifier = (item.category + " " + item.name).lowercased()
        let terms = classifier.split { !$0.isLetter }
        let isBook = classifier.contains("书") || classifier.contains("本") || classifier.contains("纸")
            || terms.contains(where: { ["book", "books", "notebook", "notebooks", "paper"].contains($0) })
        let isPen = classifier.contains("笔") || terms.contains(where: { ["pen", "pens", "pencil", "pencils"].contains($0) })
        let warm = UIColor(red: 0.70, green: 0.42, blue: 0.28, alpha: 1)
        let denim = UIColor(red: 0.31, green: 0.51, blue: 0.53, alpha: 1)
        let paper = UIColor(red: 0.95, green: 0.89, blue: 0.73, alpha: 1)
        if let data = item.imageData, let image = thumbnail(data) {
            let ratio = Float(image.width) / Float(max(1, image.height))
            let faceWidth = min(width, depth * ratio)
            let faceDepth = min(depth, width / ratio)
            if let texture = try? TextureResource(image: image, withName: item.id.uuidString, options: .init(semantic: .color)) {
                if !data.starts(with: [137, 80, 78, 71]) { box([faceWidth + 0.009, 0.024, faceDepth + 0.009], at: [0, 0.012, 0], color: paper, in: root) }
                var material = UnlitMaterial(applyPostProcessToneMap: false)
                material.color = .init(tint: .white, texture: .init(texture))
                material.blending = .transparent(opacity: .init(scale: 1))
                let plane = ModelEntity(mesh: .generatePlane(width: faceWidth, depth: faceDepth), materials: [material])
                plane.position.y = 0.025
                root.addChild(plane)
                return root
            }
        }
        if isPen && !isBook {
            box([width, 0.028, 0.022], at: [0, 0.014, 0], color: denim, in: root)
            box([0.028, 0.030, 0.025], at: [width * 0.33, 0.015, 0], color: warm, in: root)
        } else if isBook {
            box([width, 0.036, depth], at: [0, 0.018, 0], color: denim, in: root)
            box([width * 0.86, 0.021, depth * 0.90], at: [0.004, 0.020, 0], color: paper, in: root)
            box([width, 0.009, depth], at: [0, 0.038, 0], color: denim, in: root)
            box([width * 0.42, 0.002, depth * 0.24], at: [0.015, 0.043, -depth * 0.16], color: paper, in: root)
        } else {
            box([width * 0.85, 0.046, depth * 0.89], at: [0, 0.023, 0], color: warm, in: root)
            box([width * 0.34, 0.004, depth * 0.27], at: [0, 0.048, 0], color: paper, in: root)
        }
        return root
    }

    private static func thumbnail(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                       kCGImageSourceCreateThumbnailWithTransform: true,
                       kCGImageSourceThumbnailMaxPixelSize: 192] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options)
    }

    private static func box(_ size: SIMD3<Float>, at position: SIMD3<Float>, color: UIColor, in parent: Entity) {
        let model = ModelEntity(mesh: .generateBox(size: size, cornerRadius: min(0.01, size.y * 0.45)),
                                materials: [SimpleMaterial(color: color, roughness: 0.85, isMetallic: false)])
        model.position = position
        parent.addChild(model)
    }
}

private struct WardrobeContentStamp: Component { var value: String }
