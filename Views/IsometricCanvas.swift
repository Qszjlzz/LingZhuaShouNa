import SwiftUI

/// Logical room modules are projected into a small, soft-edged world.
struct IsometricCanvas: View {
    let rooms: [RoomUnit]
    let selectedID: UUID?
    var interactive: Bool = true
    var fitToken: Int = 0
    let onSelect: (UUID) -> Void
    let onMove: (UUID, Int, Int) -> Bool
    var onResize: ((UUID, Int, Int) -> Bool)? = nil

    @Environment(\.colorScheme) private var colorScheme
    @State private var zoom: CGFloat = 1
    @State private var fittedScale: CGFloat = 1
    @State private var sceneCenter = CGPoint.zero
    @State private var pan = CGSize.zero
    @State private var generation = 0
    @State private var preview: MiniRoomPreview?
    @State private var panCompletion: MiniPanSession?
    @State private var deferredFitSize: CGSize?
    @GestureState private var panSession: MiniPanSession?
    @GestureState private var zoomSession: MiniZoomSession?

    private let tileWidth: CGFloat = 58
    private let tileHeight: CGFloat = 32
    private let spaceName = "miniature-room-world"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let selection = NestStyle.accent
    private var fitAnimation: Animation? {
        reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.86)
    }

    var body: some View {
        GeometryReader { geometry in
            let viewport = MiniViewport(size: geometry.size, scale: fittedScale * displayedZoom,
                                        center: sceneCenter, pan: displayedPan,
                                        tileWidth: tileWidth, tileHeight: tileHeight)
            let orderedRooms = sortedRooms
            let selectedRoom = interactive ? rooms.first(where: { $0.id == selectedID }) : nil
            ZStack(alignment: .topLeading) {
                background
                    .gesture(panGesture, including: interactive ? .all : .none)
                ForEach(orderedRooms) { original in
                    let room = displayed(original)
                    MiniRoomDrawing(room: room, viewport: viewport,
                                    palette: MiniPalette(kind: room.kind, dark: colorScheme == .dark),
                                    invalid: invalid(room), lifted: preview?.room.id == room.id)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
                // Keep the outline above all floors but below room names, even while resizing.
                if let selectedRoom {
                    let room = displayed(selectedRoom)
                    MiniFloorShape(points: viewport.floor(room).points, radius: 17 * viewport.scale)
                        .stroke(invalid(room) ? NestStyle.berry : selection,
                                style: StrokeStyle(lineWidth: 3, lineJoin: .round))
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
                ForEach(orderedRooms) { original in
                    roomControl(original, viewport: viewport)
                }
                if let original = selectedRoom, let onResize {
                    let floor = viewport.floor(displayed(original))
                    ForEach(MiniResizeEdge.allCases) { edge in
                        MiniResizeKnob(room: original, edge: edge, scale: viewport.scale,
                                       tileWidth: tileWidth, tileHeight: tileHeight,
                                       spaceName: spaceName, generation: generation,
                                       isZooming: zoomSession != nil, accent: selection,
                                       onPreview: { preview = $0 }, onClear: clearPreview,
                                       onResize: onResize)
                            .position(edge.point(in: floor))
                    }
                }
                if rooms.isEmpty && !interactive {
                    Image(systemName: "sparkles")
                        .font(.system(size: 32, weight: .medium, design: .rounded))
                        .foregroundStyle(selection.opacity(0.55))
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .accessibilityHidden(true).allowsHitTesting(false)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
            .coordinateSpace(name: spaceName)
            .simultaneousGesture(zoomGesture, including: interactive ? .all : .none)
            .onChange(of: geometry.size, initial: true) { _, size in requestFit(size) }
            .onChange(of: fitToken) { _, _ in
                withAnimation(fitAnimation) { requestFit(geometry.size) }
            }
            .onChange(of: rooms) { old, new in
                if !interactive || old.map(\.id) != new.map(\.id) {
                    withAnimation(fitAnimation) { requestFit(geometry.size) }
                } else if let bounds = editedRoomOutsideCanvas(old: old, new: new, viewport: viewport) {
                    // Only the committed change can shift the viewport. Keep the
                    // zoom and slide just enough to reach all three controls.
                    withAnimation(fitAnimation) {
                        let safe = viewport.adjustmentBounds
                        if bounds.width > safe.width || bounds.height > safe.height {
                            requestFit(geometry.size)
                        } else {
                            pan.width += max(0, safe.minX - bounds.minX) + min(0, safe.maxX - bounds.maxX)
                            pan.height += max(0, safe.minY - bounds.minY) + min(0, safe.maxY - bounds.maxY)
                        }
                    }
                }
            }
            .onChange(of: hasActiveGesture) { _, active in
                guard !active, deferredFitSize != nil else { return }
                Task { @MainActor in
                    await Task.yield()
                    guard !hasActiveGesture, let size = deferredFitSize else { return }
                    deferredFitSize = nil
                    withAnimation(fitAnimation) { fit(size) }
                }
            }
            .onChange(of: interactive) { _, enabled in
                if !enabled { preview = nil; generation &+= 1 }
            }
        }
    }

    private var background: some View {
        // The dots suggest a movable surface. They are independent of room dimensions.
        Canvas { context, size in
            let bounds = CGRect(origin: .zero, size: size)
            let frame = bounds.insetBy(dx: 12, dy: 9)
            guard frame.width > 0, frame.height > 0 else { return }
            let paper = Path(roundedRect: frame, cornerRadius: 26)
            context.fill(paper, with: .color(NestStyle.paper.opacity(0.45)))
            context.stroke(paper, with: .color(NestStyle.border.opacity(0.76)), lineWidth: 1)
            context.clip(to: paper)
            var pattern = Path()
            let pitch: CGFloat = 17
            for y in stride(from: frame.minY + 11, to: frame.maxY, by: pitch) {
                for x in stride(from: frame.minX + 11, to: frame.maxX, by: pitch) {
                    pattern.addEllipse(in: CGRect(x: x, y: y, width: 1.6, height: 1.6))
                }
            }
            context.fill(pattern, with: .color(NestStyle.muted.opacity(0.18)))
        }
        .contentShape(Rectangle())
        .accessibilityHidden(true)
    }

    private var sortedRooms: [RoomUnit] {
        rooms.sorted { lhs, rhs in
            let a = displayed(lhs), b = displayed(rhs)
            let left = a.x + a.y + a.width + a.depth
            let right = b.x + b.y + b.width + b.depth
            if left != right { return left < right }
            if a.x != b.x { return a.x < b.x }
            return a.id.uuidString < b.id.uuidString
        }
    }

    private func roomControl(_ original: RoomUnit, viewport: MiniViewport) -> some View {
        let room = displayed(original)
        let floor = viewport.floor(room)
        let palette = MiniPalette(kind: room.kind, dark: colorScheme == .dark)
        let center = viewport.point(x: CGFloat(room.x) + CGFloat(room.width) / 2,
                                    y: CGFloat(room.y) + CGFloat(room.depth) / 2)
        return MiniRoomControl(room: original, floor: floor, center: center,
                               palette: palette, scale: viewport.scale,
                               tileWidth: tileWidth, tileHeight: tileHeight, spaceName: spaceName,
                               interactive: interactive, selected: selectedID == room.id,
                               generation: generation, isZooming: zoomSession != nil,
                               onSelect: { onSelect(room.id) }, onPreview: { preview = $0 },
                               onClear: clearPreview, onMove: onMove, onResize: onResize)
            .position(x: floor.bounds.midX, y: floor.bounds.midY)
    }

    private func displayed(_ original: RoomUnit) -> RoomUnit {
        preview?.room.id == original.id ? (preview?.room ?? original) : original
    }

    private func invalid(_ room: RoomUnit) -> Bool {
        preview?.room.id == room.id && !RoomGeometry.validate(room, rooms: rooms)
    }

    private func clearPreview(_ token: UUID) {
        if preview?.token == token { preview = nil }
    }

    private var panGesture: some Gesture {
        DragGesture(minimumDistance: 5, coordinateSpace: .named(spaceName))
            .updating($panSession) { value, session, _ in
                if session == nil {
                    session = MiniPanSession(origin: pan, generation: generation,
                                             cancelled: zoomSession != nil || preview != nil)
                }
                guard var active = session else { return }
                active.translation = value.translation
                active.cancelled = active.cancelled || zoomSession != nil || preview != nil || active.generation != generation
                session = active
                panCompletion = active
            }
            .onEnded { value in
                guard let completed = panCompletion, !completed.cancelled,
                      completed.generation == generation, zoomSession == nil, preview == nil else { return }
                pan = completed.offset(value.translation)
            }
    }

    private var zoomGesture: some Gesture {
        MagnifyGesture(minimumScaleDelta: 0.01)
            .updating($zoomSession) { value, session, _ in
                if session == nil { session = MiniZoomSession(origin: zoom) }
                session?.magnification = value.magnification
            }
            .onChanged { _ in
                if let active = panSession, !active.cancelled, active.generation == generation {
                    pan = active.offset(active.translation)
                }
                generation &+= 1
                preview = nil
            }
            .onEnded { value in zoom = clampedZoom(zoom * value.magnification) }
    }

    private var displayedZoom: CGFloat {
        guard let session = zoomSession else { return zoom }
        return clampedZoom(session.origin * session.magnification)
    }

    private var displayedPan: CGSize {
        guard let active = panSession, !active.cancelled, active.generation == generation,
              zoomSession == nil else { return pan }
        return active.offset(active.translation)
    }

    private var hasActiveGesture: Bool { preview != nil || panSession != nil || zoomSession != nil }
    private func clampedZoom(_ value: CGFloat) -> CGFloat { min(2.3, max(0.5, value)) }

    private func requestFit(_ size: CGSize) {
        if hasActiveGesture { deferredFitSize = size } else { fit(size) }
    }

    private func editedRoomOutsideCanvas(old: [RoomUnit], new: [RoomUnit], viewport: MiniViewport) -> CGRect? {
        guard viewport.size.width > 60, viewport.size.height > 60 else { return nil }
        for room in new {
            guard let previous = old.first(where: { $0.id == room.id }),
                  previous.width != room.width || previous.depth != room.depth ||
                  previous.x != room.x || previous.y != room.y else { continue }
            let bounds = viewport.floor(room).bounds
            if !viewport.adjustmentBounds.contains(bounds) { return bounds }
        }
        return nil
    }

    private func fit(_ size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        let points = rooms.flatMap { room in
            [project(room.x, room.y), project(room.x + room.width, room.y),
             project(room.x + room.width, room.y + room.depth), project(room.x, room.y + room.depth)]
        }
        let minX = points.map(\.x).min() ?? -116
        let maxX = points.map(\.x).max() ?? 116
        let minY = (points.map(\.y).min() ?? -64) - 12
        let maxY = (points.map(\.y).max() ?? 64) + 20
        let widthPadding: CGFloat = interactive ? 62 : 28
        let heightPadding: CGFloat = interactive ? 104 : 34
        fittedScale = min(interactive ? 1.25 : 1.05,
                          max(1, size.width - widthPadding) / max(1, maxX - minX),
                          max(1, size.height - heightPadding) / max(1, maxY - minY))
        sceneCenter = CGPoint(x: (minX + maxX) / 2, y: (minY + maxY) / 2)
        zoom = 1
        pan = .zero
        preview = nil
        generation &+= 1
    }

    private func project(_ x: Int, _ y: Int) -> CGPoint {
        CGPoint(x: CGFloat(x - y) * tileWidth / 2, y: CGFloat(x + y) * tileHeight / 2)
    }
}

private struct MiniRoomPreview {
    let token: UUID
    let room: RoomUnit
}

private struct MiniPanSession {
    let origin: CGSize
    let generation: Int
    var cancelled: Bool
    var translation = CGSize.zero
    func offset(_ delta: CGSize) -> CGSize {
        CGSize(width: origin.width + delta.width, height: origin.height + delta.height)
    }
}

private struct MiniZoomSession {
    let origin: CGFloat
    var magnification: CGFloat = 1
}

private struct MiniEditSession {
    let token = UUID()
    let room: RoomUnit
    let scale: CGFloat
    let generation: Int
    var cancelled: Bool

    func gridDelta(_ translation: CGSize, tileWidth: CGFloat, tileHeight: CGFloat) -> (x: Int, y: Int) {
        let sx = translation.width / max(0.001, scale)
        let sy = translation.height / max(0.001, scale)
        return (Int((sx / tileWidth + sy / tileHeight).rounded()),
                Int((sy / tileHeight - sx / tileWidth).rounded()))
    }
}

private struct MiniRoomControl: View {
    let room: RoomUnit
    let floor: MiniFloor
    let center: CGPoint
    let palette: MiniPalette
    let scale: CGFloat
    let tileWidth: CGFloat
    let tileHeight: CGFloat
    let spaceName: String
    let interactive: Bool
    let selected: Bool
    let generation: Int
    let isZooming: Bool
    let onSelect: () -> Void
    let onPreview: (MiniRoomPreview) -> Void
    let onClear: (UUID) -> Void
    let onMove: (UUID, Int, Int) -> Bool
    let onResize: ((UUID, Int, Int) -> Bool)?

    @GestureState private var session: MiniEditSession?
    @State private var completion: MiniEditSession?

    private var shape: MiniFloorShape {
        MiniFloorShape(points: floor.points.map { CGPoint(x: $0.x - floor.bounds.minX, y: $0.y - floor.bounds.minY) },
                       radius: 17 * scale)
    }

    private var accessibleValue: String {
        if ProcessInfo.processInfo.arguments.contains("--ui-testing") {
            return "\(selected ? "已选中；" : "")x=\(room.x);y=\(room.y);width=\(room.width);depth=\(room.depth)"
        }
        return selected ? "已选中" : "点选后可以调整大小"
    }

    private var roomLabel: some View {
        let height = floor.bounds.height
        let iconSize = interactive ? min(23, max(13, height * 0.32)) : min(15, max(9, height * 0.30))
        let textSize = interactive ? min(15, max(11, height * 0.22)) : min(10, max(8, height * 0.18))
        let compact = height < 52 || floor.bounds.width < 83
        return VStack(spacing: compact ? 1 : 4) {
            if compact && height >= 38 {
                Image(systemName: room.kind.symbol)
                    .font(.system(size: iconSize, weight: .medium, design: .rounded))
                    .symbolRenderingMode(.hierarchical)
            } else if !compact {
                ModelIllustration(name: room.kind.illustration)
                    .frame(height: max(31, min(110, height * 0.61)))
            }
            Text(room.name)
                .font(.system(size: textSize, weight: .semibold, design: .rounded))
                .lineLimit(1).minimumScaleFactor(0.8)
                .padding(.horizontal, compact ? 3 : 6).padding(.vertical, 2)
                .foregroundStyle(selected ? NestStyle.onAccent : NestStyle.ink)
                .background(selected ? NestStyle.accent : NestStyle.paper.opacity(0.96), in: Capsule())
        }
        .foregroundStyle(palette.ink)
        .frame(width: max(25, min(interactive ? 136 : 82, floor.bounds.width - 8)))
        .position(x: center.x - floor.bounds.minX, y: center.y - floor.bounds.minY - (compact ? 0 : 2))
    }

    var body: some View {
        Button(action: onSelect) {
            ZStack(alignment: .topLeading) {
                shape.fill(.clear)
                roomLabel
            }
            .frame(width: floor.bounds.width, height: floor.bounds.height)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .contentShape(shape)
        .highPriorityGesture(dragGesture, including: interactive ? .all : .none)
        .allowsHitTesting(interactive)
        .accessibilityHidden(!interactive)
        .accessibilityIdentifier("canvas-room-\(room.id.uuidString)")
        .accessibilityLabel(room.name)
        .accessibilityValue(accessibleValue)
        .accessibilityHint("拖动移动，点选后拖动圆点调整大小")
        .accessibilityActions {
            Button("选择房间", action: onSelect)
            Button("向左移动") { _ = onMove(room.id, room.x - 1, room.y) }
            Button("向右移动") { _ = onMove(room.id, room.x + 1, room.y) }
            Button("向前移动") { _ = onMove(room.id, room.x, room.y - 1) }
            Button("向后移动") { _ = onMove(room.id, room.x, room.y + 1) }
            if let onResize {
                Button("放大房间") { _ = onResize(room.id, min(12, room.width + 1), min(12, room.depth + 1)) }
                Button("缩小房间") { _ = onResize(room.id, max(2, room.width - 1), max(2, room.depth - 1)) }
            }
        }
        .onChange(of: session?.token) { old, new in if let old, old != new { onClear(old) } }
        .onChange(of: completion?.token) { _, new in if session == nil, let new { onClear(new) } }
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named(spaceName))
            .updating($session) { value, state, _ in
                if state == nil { state = MiniEditSession(room: room, scale: scale, generation: generation, cancelled: isZooming) }
                guard var active = state else { return }
                active.cancelled = active.cancelled || isZooming || active.generation != generation
                state = active
                completion = active
                guard !active.cancelled else { onClear(active.token); return }
                let delta = active.gridDelta(value.translation, tileWidth: tileWidth, tileHeight: tileHeight)
                var candidate = active.room
                candidate.x += delta.x
                candidate.y += delta.y
                onSelect()
                onPreview(MiniRoomPreview(token: active.token, room: candidate))
            }
            .onEnded { value in
                guard let active = completion else { return }
                defer { onClear(active.token) }
                guard !active.cancelled, !isZooming, active.generation == generation else { return }
                let delta = active.gridDelta(value.translation, tileWidth: tileWidth, tileHeight: tileHeight)
                guard delta.x != 0 || delta.y != 0 else { return }
                _ = onMove(room.id, active.room.x + delta.x, active.room.y + delta.y)
            }
    }
}

private enum MiniResizeEdge: String, CaseIterable, Identifiable {
    case width, depth, both
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .width: "arrow.up.left.and.arrow.down.right"
        case .depth: "arrow.up.right.and.arrow.down.left"
        case .both: "arrow.up.and.down.and.arrow.left.and.right"
        }
    }
    var label: String {
        switch self {
        case .width: "拉宽或收窄"
        case .depth: "拉长或缩短"
        case .both: "拉动调整房间大小"
        }
    }
    func point(in floor: MiniFloor) -> CGPoint {
        switch self {
        case .width: floor.points[1]
        case .depth: floor.points[3]
        case .both: floor.points[2]
        }
    }
    func resized(_ session: MiniEditSession, translation: CGSize, tileWidth: CGFloat, tileHeight: CGFloat) -> RoomUnit {
        let delta = session.gridDelta(translation, tileWidth: tileWidth, tileHeight: tileHeight)
        var room = session.room
        if self != .depth { room.width = min(12, max(2, room.width + delta.x)) }
        if self != .width { room.depth = min(12, max(2, room.depth + delta.y)) }
        return room
    }
}

private struct MiniResizeKnob: View {
    let room: RoomUnit
    let edge: MiniResizeEdge
    let scale: CGFloat
    let tileWidth: CGFloat
    let tileHeight: CGFloat
    let spaceName: String
    let generation: Int
    let isZooming: Bool
    let accent: Color
    let onPreview: (MiniRoomPreview) -> Void
    let onClear: (UUID) -> Void
    let onResize: (UUID, Int, Int) -> Bool

    @GestureState private var session: MiniEditSession?
    @State private var completion: MiniEditSession?

    var body: some View {
        Button {
            _ = onResize(room.id, min(12, room.width + (edge == .depth ? 0 : 1)),
                         min(12, room.depth + (edge == .width ? 0 : 1)))
        } label: {
            Image(systemName: edge.symbol)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(accent)
                .frame(width: 27, height: 27)
                .background(NestStyle.paper, in: Circle())
                .overlay(Circle().strokeBorder(accent.opacity(0.20), lineWidth: 1.5))
                .shadow(color: accent.opacity(0.18), radius: 5, y: 3)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .highPriorityGesture(dragGesture)
        .accessibilityIdentifier("resize-\(edge.rawValue)-\(room.id.uuidString)")
        .accessibilityLabel(edge.label)
        .accessibilityHint("拖动圆点，或者上下轻扫调整")
        .accessibilityAdjustableAction { direction in
            let increment = direction == .increment ? 1 : -1
            let width = min(12, max(2, room.width + (edge == .depth ? 0 : increment)))
            let depth = min(12, max(2, room.depth + (edge == .width ? 0 : increment)))
            _ = onResize(room.id, width, depth)
        }
        .onChange(of: session?.token) { old, new in if let old, old != new { onClear(old) } }
        .onChange(of: completion?.token) { _, new in if session == nil, let new { onClear(new) } }
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named(spaceName))
            .updating($session) { value, state, _ in
                if state == nil { state = MiniEditSession(room: room, scale: scale, generation: generation, cancelled: isZooming) }
                guard var active = state else { return }
                active.cancelled = active.cancelled || isZooming || active.generation != generation
                state = active
                completion = active
                guard !active.cancelled else { onClear(active.token); return }
                let candidate = edge.resized(active, translation: value.translation, tileWidth: tileWidth, tileHeight: tileHeight)
                onPreview(MiniRoomPreview(token: active.token, room: candidate))
            }
            .onEnded { value in
                guard let active = completion else { return }
                defer { onClear(active.token) }
                guard !active.cancelled, !isZooming, active.generation == generation else { return }
                let candidate = edge.resized(active, translation: value.translation, tileWidth: tileWidth, tileHeight: tileHeight)
                _ = onResize(room.id, candidate.width, candidate.depth)
            }
    }
}

private struct MiniViewport {
    let size: CGSize
    let scale: CGFloat
    let center: CGPoint
    let pan: CGSize
    let tileWidth: CGFloat
    let tileHeight: CGFloat

    // Reserve the entire 44-point handle and a small margin at each edge.
    var adjustmentBounds: CGRect { CGRect(origin: .zero, size: size).insetBy(dx: 30, dy: 30) }

    func point(x: CGFloat, y: CGFloat) -> CGPoint {
        let point = CGPoint(x: (x - y) * tileWidth / 2, y: (x + y) * tileHeight / 2)
        return CGPoint(x: size.width / 2 + pan.width + (point.x - center.x) * scale,
                       y: size.height / 2 + pan.height + (point.y - center.y) * scale)
    }
    func floor(_ room: RoomUnit) -> MiniFloor {
        MiniFloor(points: [point(x: CGFloat(room.x), y: CGFloat(room.y)),
                           point(x: CGFloat(room.x + room.width), y: CGFloat(room.y)),
                           point(x: CGFloat(room.x + room.width), y: CGFloat(room.y + room.depth)),
                           point(x: CGFloat(room.x), y: CGFloat(room.y + room.depth))])
    }
}

private struct MiniFloor {
    let points: [CGPoint]
    var bounds: CGRect {
        let minX = points.map(\.x).min() ?? 0, maxX = points.map(\.x).max() ?? 0
        let minY = points.map(\.y).min() ?? 0, maxY = points.map(\.y).max() ?? 0
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}

private struct MiniFloorShape: Shape {
    let points: [CGPoint]
    var radius: CGFloat
    func path(in rect: CGRect) -> Path { miniRoundedPolygon(points, radius: radius) }
}

private struct MiniRoomDrawing: View {
    let room: RoomUnit
    let viewport: MiniViewport
    let palette: MiniPalette
    let invalid: Bool
    let lifted: Bool

    var body: some View {
        Canvas { context, _ in
            let floor = viewport.floor(room)
            let radius = 17 * viewport.scale
            let thickness = 13 * viewport.scale
            let lowered = floor.points.map { CGPoint(x: $0.x, y: $0.y + thickness) }
            let shape = miniRoundedPolygon(floor.points, radius: radius)
            let base = miniRoundedPolygon(lowered, radius: radius)
            context.drawLayer { layer in
                layer.addFilter(.shadow(color: .black.opacity(lifted ? 0.15 : 0.085),
                                        radius: (lifted ? 15 : 10) * viewport.scale,
                                        x: 0, y: (lifted ? 14 : 10) * viewport.scale))
                layer.fill(base, with: .color(palette.side))
            }
            // A rounded underside gives each room the feel of a small toy block.
            context.fill(base, with: .color(palette.side))
            context.stroke(base, with: .color(palette.side), lineWidth: max(1, thickness))
            context.fill(shape, with: .linearGradient(
                Gradient(colors: [palette.top, palette.top.mix(with: .white, by: 0.12)]),
                startPoint: CGPoint(x: floor.bounds.midX, y: floor.bounds.minY),
                endPoint: CGPoint(x: floor.bounds.midX, y: floor.bounds.maxY)))
            context.stroke(shape, with: .color(NestStyle.paper.opacity(0.82)), lineWidth: max(1, 1.6 * viewport.scale))
            // Continuous raised back walls keep the editable plan recognisably spatial.
            if floor.points.count == 4 {
                let h = 28 * viewport.scale
                for pair in [(floor.points[0], floor.points[1]), (floor.points[0], floor.points[3])] {
                    var wall = Path()
                    wall.move(to: pair.0); wall.addLine(to: pair.1)
                    wall.addLine(to: CGPoint(x: pair.1.x, y: pair.1.y - h))
                    wall.addLine(to: CGPoint(x: pair.0.x, y: pair.0.y - h)); wall.closeSubpath()
                    context.fill(wall, with: .color(palette.top.mix(with: .white, by: 0.24)))
                    context.stroke(wall, with: .color(palette.side.opacity(0.5)), lineWidth: max(0.7, viewport.scale))
                }
                var threshold = Path()
                let p = floor.points[2], q = floor.points[3]
                let start = CGPoint(x: p.x * 0.72 + q.x * 0.28, y: p.y * 0.72 + q.y * 0.28)
                threshold.move(to: start)
                threshold.addLine(to: CGPoint(x: start.x - 12 * viewport.scale, y: start.y - 7 * viewport.scale))
                threshold.addQuadCurve(to: CGPoint(x: start.x - 21 * viewport.scale, y: start.y + 1 * viewport.scale), control: CGPoint(x: start.x - 22 * viewport.scale, y: start.y - 9 * viewport.scale))
                context.stroke(threshold, with: .color(palette.ink.opacity(0.55)), lineWidth: max(0.7, viewport.scale))
            }
            if invalid {
                context.stroke(shape, with: .color(NestStyle.berry), lineWidth: 3)
            }
        }
    }
}

private struct MiniPalette {
    let top: Color
    let side: Color
    let ink: Color
    init(kind: RoomKind, dark: Bool) {
        let components: (Double, Double, Double)
        switch kind {
        case .bedroom: components = (0.96, 0.78, 0.72)
        case .living: components = (0.77, 0.85, 0.69)
        case .bathroom: components = (0.70, 0.84, 0.91)
        case .kitchen, .dining: components = (0.97, 0.88, 0.64)
        case .workspace: components = (0.83, 0.77, 0.93)
        case .balcony: components = (0.73, 0.88, 0.78)
        case .hall: components = (0.94, 0.83, 0.67)
        case .custom: components = (0.87, 0.82, 0.91)
        }
        let base = Color(red: components.0, green: components.1, blue: components.2)
        let wood = Color(red: 0.96, green: 0.86, blue: 0.70)
        let shade = Color(red: 0.22, green: 0.19, blue: 0.15)
        top = dark ? base.mix(with: shade, by: 0.79) : base.mix(with: wood, by: 0.48)
        side = dark ? base.mix(with: shade, by: 0.91) : base.mix(with: shade, by: 0.20)
        ink = NestStyle.ink
    }
}

private func miniRoundedPolygon(_ points: [CGPoint], radius: CGFloat) -> Path {
    Path { path in
        guard points.count > 2 else { return }
        func near(_ vertex: CGPoint, toward other: CGPoint) -> CGPoint {
            let dx = other.x - vertex.x, dy = other.y - vertex.y
            let length = hypot(dx, dy)
            let portion = min(max(0, radius), length * 0.38) / max(0.001, length)
            return CGPoint(x: vertex.x + dx * portion, y: vertex.y + dy * portion)
        }
        let firstStart = near(points[0], toward: points[points.count - 1])
        path.move(to: firstStart)
        for index in points.indices {
            let vertex = points[index]
            let previous = points[(index + points.count - 1) % points.count]
            let next = points[(index + 1) % points.count]
            path.addLine(to: near(vertex, toward: previous))
            path.addQuadCurve(to: near(vertex, toward: next), control: vertex)
        }
        path.closeSubpath()
    }
}
