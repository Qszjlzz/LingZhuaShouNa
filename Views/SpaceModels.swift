import SwiftUI

extension RoomKind {
    var illustration: String {
        switch self {
        case .bedroom: "Model-bedroom"
        case .workspace: "Model-workspace"
        case .kitchen, .dining: "Model-kitchen"
        case .bathroom: "Model-bathroom"
        default: "Model-living"
        }
    }
}

struct ModelIllustration: View {
    let name: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        Image(name).resizable().scaledToFit().accessibilityHidden(true)
            .id(name)
            .transition(reduceMotion ? .identity : .opacity.combined(with: .scale(scale: 0.94)))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: name)
            .allowsHitTesting(false)
    }
}

/// Coordinates supplied alongside the nine different dorm renders are percentages of the original art.
struct DormIllustration: View {
    struct Bed: Decodable {
        var point: [CGFloat]
        var corners: [[CGFloat]]
    }
    static let maps: [String: [Bed]] = {
        guard let data = NSDataAsset(name: "BedPositions")?.data else { return [:] }
        return (try? JSONDecoder().decode([String: [Bed]].self, from: data)) ?? [:]
    }()
    let scene: SceneConfiguration
    var choose: ((Int) -> Void)?
    var body: some View {
        let beds = Self.maps[scene.dormModel] ?? []
        ModelIllustration(name: "Dorm-" + scene.dormModel)
            .overlay {
                GeometryReader { area in
                    ForEach(beds.indices, id: \.self) { index in
                        let bed = beds[index]
                        let active = scene.bedFrame == index + 1
                        let spot = scene.bedStyle == .bunk ? index * 2 + (scene.selectedSpot.isMultiple(of: 2) ? 2 : 1) : index + 1
                        if active {
                            Path { path in
                                for (i, corner) in bed.corners.enumerated() {
                                    let p = point(corner, area.size)
                                    if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
                                }
                                path.closeSubpath()
                            }.fill(NestStyle.moss.opacity(0.22))
                            .stroke(NestStyle.moss, style: StrokeStyle(lineWidth: 3, lineJoin: .round))
                            .allowsHitTesting(false)
                        }
                        Button { choose?(spot) } label: {
                            Text(active ? "我" : String(index + 1)).font(.subheadline.bold())
                                .foregroundStyle(active ? NestStyle.onAccent : NestStyle.ink)
                                .frame(width: 30, height: 30)
                                .background(active ? NestStyle.accent : NestStyle.paper, in: Circle())
                                .overlay(Circle().stroke(NestStyle.paper, lineWidth: 1.5))
                                .shadow(color: .black.opacity(0.12), radius: 3, y: 2)
                                .frame(width: 44, height: 44).contentShape(Circle())
                        }.buttonStyle(NestSpringButton()).disabled(choose == nil)
                            .accessibilityLabel(scene.spotTitle(for: spot))
                            .accessibilityAddTraits(active ? .isSelected : [])
                            .accessibilityIdentifier("scene-spot-\(spot)")
                            .accessibilityHidden(choose == nil)
                            .position(point(bed.point, area.size))
                    }
                }
            }
    }
    private func point(_ values: [CGFloat], _ size: CGSize) -> CGPoint {
        CGPoint(x: values[0] * size.width / 100, y: values[1] * size.height / 100)
    }
}

/// Project rooms onto a shared tilted plane in floor-plan order. The sight line and footprint
/// are the same during setup, confirmation and re-opening the saved habitat.
struct HomeIllustration: View {
    let rooms: [RoomUnit]
    var selected: String? = nil
    var named = true
    var isDusk = false
    var choose: ((RoomUnit) -> Void)? = nil
    var exchange: ((RoomUnit, RoomUnit) -> Void)? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var dragging: DragGesture.Value?
    @Namespace private var space

    private struct Piece: Identifiable {
        let room: RoomUnit
        var center: CGPoint
        var side: CGFloat
        var id: UUID { room.id }
    }

    private func projection(in size: CGSize) -> [Piece] {
        guard !rooms.isEmpty else { return [] }
        // Keep every area legible in the illustration. The other mode uses the absolute
        // floor plan with furniture. Both use the stored room IDs, size and ordering.
        let ordered = rooms.sorted { a, b in a.y != b.y ? a.y < b.y : a.x < b.x }
        let columns = Int(ceil(sqrt(Double(ordered.count))))
        var points = [Piece]()
        for start in stride(from: 0, to: ordered.count, by: columns) {
            let line = ordered.dropFirst(start).prefix(columns)
            let weights: [CGFloat] = line.map { room in
                let base: CGFloat = switch room.kind {
                case .living: 8
                case .bedroom: 6
                case .bathroom: 3
                case .kitchen: 4
                default: 5
                }
                return max(0.72, min(1.46, CGFloat(room.width) / base))
            }
            let total = weights.reduce(0, +)
            let z = CGFloat(start / columns)
            var offset: CGFloat = 0
            for (room, weight) in zip(line, weights) {
                let width = CGFloat(columns) * weight / total
                let x = offset + width / 2
                offset += width
                let center = CGPoint(x: 4.18 * x - 1.35 * z, y: 1.03 * x + 4.02 * z)
                points.append(Piece(room: room, center: center, side: 3.42 * min(1.09, sqrt(width)) * (0.84 + 0.16 * weight)))
            }
        }
        let bounds = points.reduce(CGRect.null) { rect, p in
            rect.union(CGRect(x: p.center.x - p.side * 0.65, y: p.center.y - p.side * 0.74, width: p.side * 1.30, height: p.side * 1.37))
        }
        let s = min(size.width / bounds.width, size.height / bounds.height)
        return points.map { p in
            let pos = CGPoint(x: size.width / 2 + (p.center.x - bounds.midX) * s,
                              y: size.height / 2 + (p.center.y - bounds.midY) * s)
            return Piece(room: p.room, center: pos, side: p.side * s)
        }
    }

    private func nearest(_ location: CGPoint, _ pieces: [Piece]) -> Piece? {
        func distance(_ p: Piece) -> CGFloat { hypot(p.center.x - location.x, p.center.y - location.y) }
        guard let piece = pieces.min(by: { distance($0) < distance($1) }),
              distance(piece) <= max(24, piece.side * 0.73) else { return nil }
        return piece
    }

    var body: some View {
        GeometryReader { area in
            let pieces = projection(in: area.size)
            let from = dragging.flatMap { nearest($0.startLocation, pieces) }
            let to = dragging.flatMap { nearest($0.location, pieces) }
            ZStack {
                ForEach(pieces) { piece in
                    let moving = from?.id == piece.id
                    let active = selected == piece.room.name || to?.id == piece.id
                    Button { choose?(piece.room) } label: {
                        ZStack(alignment: .bottom) {
                            ModelIllustration(name: piece.room.kind.illustration)
                                .colorMultiply(isDusk ? Color(red: 0.93, green: 0.88, blue: 0.97) : .white)
                                .frame(width: piece.side * 1.5, height: piece.side * 1.64)
                                .shadow(color: active ? NestStyle.moss.opacity(0.6) : .clear, radius: 7)
                                .offset(y: -piece.side * 0.08)
                                .frame(width: piece.side, height: piece.side)
                            if named {
                                Text(piece.room.name).lineLimit(1).minimumScaleFactor(0.72)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(active ? NestStyle.onAccent : NestStyle.ink)
                                    .padding(.horizontal, 9).padding(.vertical, 5)
                                    .background(active ? NestStyle.accent : NestStyle.paper.opacity(0.96), in: Capsule())
                                    .shadow(color: .black.opacity(0.08), radius: 3, y: 2)
                                    .frame(maxWidth: max(54, piece.side))
                                    .offset(y: -piece.side * 0.07)
                            }
                        }.contentShape(Rectangle())
                    }.buttonStyle(NestSpringButton())
                        .accessibilityLabel(piece.room.name)
                        .accessibilityIdentifier("model-room-" + piece.room.name)
                        .accessibilityAddTraits(active ? .isSelected : [])
                        .disabled(choose == nil)
                        .scaleEffect(reduceMotion ? 1 : moving ? 1.06 : active ? 1.035 : 1)
                        .opacity(moving ? 0.83 : 1)
                        .position(piece.center)
                        .offset(moving ? dragging?.translation ?? .zero : .zero)
                        .zIndex(moving ? 9999 : Double(piece.center.y))
                }
            }
            .coordinateSpace(name: space)
            .highPriorityGesture(DragGesture(minimumDistance: 10, coordinateSpace: .named(space))
                .updating($dragging) { value, state, _ in state = value }
                .onEnded { value in
                    guard let a = nearest(value.startLocation, pieces), let b = nearest(value.location, pieces), a.id != b.id else { return }
                    exchange?(a.room, b.room)
                }, isEnabled: exchange != nil)
            .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: rooms.map(\.name))
        }
    }
}

struct ConfiguredModel: View {
    let scene: SceneConfiguration
    var pick: ((Int) -> Void)? = nil
    var body: some View {
        if scene.kind == .dorm {
            DormIllustration(scene: scene, choose: pick)
        } else {
            ModelIllustration(name: scene.workModel)
        }
    }
}
