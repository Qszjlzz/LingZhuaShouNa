import SwiftUI
import UIKit

/// Only this image's fitted rectangle is used for drawing, tapping and dragging.
struct PhotoGuideCanvas: View {
    enum Mode { case overview, step, original, layout, editor }
    let data: Data
    let marks: [PhotoMark]
    var mode: Mode = .overview
    var clearArea: CGRect?
    var maximumHeight: CGFloat = 396
    var onPick: ((UUID) -> Void)?
    var onDraw: ((CGPoint, CGPoint, Bool) -> Void)?

    @State private var thumbnail: UIImage?

    private var spokenLabel: String {
        switch mode {
        case .original: "整理前原图"
        case .overview: "共 \(marks.count) 处标记"
        case .step: marks.first?.destination == nil ? "橙色箭头指向本步要看的物品" : "橙圈为起点，绿箭头指向建议位置"
        case .layout: "摆放示意，数字对应步骤"
        case .editor: "点按定位，拖动画圈"
        }
    }

    var body: some View {
        Group {
            if let thumbnail {
                Image(uiImage: thumbnail).resizable().scaledToFit()
                    .accessibilityLabel(spokenLabel)
                    .overlay {
                        GeometryReader { proxy in
                            if mode != .original {
                                let size = proxy.size
                                let drawing = PhotoInk(size: size)
                                Canvas { context, _ in
                                    if let clearArea { drawing.drawArea(clearArea, in: &context) }
                                    for mark in marks {
                                        drawing.draw(mark, mode: mode, in: &context)
                                    }
                                    if mode == .overview || mode == .layout {
                                        drawing.drawNumbers(marks, mode: mode, in: &context)
                                    }
                                }
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                                if let onPick {
                                    ForEach(marks.sorted { $0.box.width * $0.box.height > $1.box.width * $1.box.height }) { mark in
                                        let rect = drawing.frame(mark, mode: mode)
                                        Button {
                                            onPick(mark.id)
                                        } label: {
                                            Color.clear.frame(width: max(44, rect.width), height: max(44, rect.height))
                                                .contentShape(.ellipse)
                                        }
                                        .buttonStyle(.plain)
                                        .position(x: rect.midX, y: rect.midY)
                                        .accessibilityLabel("第 \(mark.number) 步，\(mark.name)" + (mark.done ? "，已完成" : mode == .step ? "，调整标记" : "，从这一步开始"))
                                        .accessibilityIdentifier("guide-spot-\(mark.number)")
                                    }
                                }
                                if let onDraw {
                                    PhotoDrawingSurface(draw: onDraw)
                                        .frame(width: size.width, height: size.height)
                                        .accessibilityHidden(true)
                                }
                            }
                        }
                    }
                    .clipShape(.rect(cornerRadius: 19))
                    .frame(maxHeight: maximumHeight)
            } else {
                Label("照片暂时无法显示", systemImage: "photo.badge.exclamationmark")
                    .foregroundStyle(.secondary).frame(minHeight: 140)
            }
        }
        .frame(maxWidth: .infinity)
        .onChange(of: data, initial: true) { _, next in
            thumbnail = LibraryImageData.thumbnail(next, maxPixel: 1600)
        }
    }
}

/// A stroke that begins in the photo owns the drag. The enclosing sheet and
/// its scroll view can still be scrolled by starting anywhere outside the photo.
private struct PhotoDrawingSurface: UIViewRepresentable {
    var draw: (CGPoint, CGPoint, Bool) -> Void

    func makeUIView(context: Context) -> TouchView { TouchView(draw: draw) }

    func updateUIView(_ view: TouchView, context: Context) { view.draw = draw }

    final class TouchView: UIView {
        var draw: (CGPoint, CGPoint, Bool) -> Void
        private var start: CGPoint?

        init(draw: @escaping (CGPoint, CGPoint, Bool) -> Void) {
            self.draw = draw
            super.init(frame: .zero)
            backgroundColor = .clear
            isMultipleTouchEnabled = false
            let stroke = UILongPressGestureRecognizer(target: self, action: #selector(handle(_:)))
            stroke.minimumPressDuration = 0
            stroke.allowableMovement = .greatestFiniteMagnitude
            stroke.numberOfTouchesRequired = 1
            addGestureRecognizer(stroke)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { nil }

        @objc private func handle(_ gesture: UILongPressGestureRecognizer) {
            guard bounds.width > 0, bounds.height > 0 else { return }
            let current = PhotoInk(size: bounds.size).normalized(gesture.location(in: self))
            switch gesture.state {
            case .began:
                start = current
            case .changed:
                if let start { draw(start, current, false) }
            case .ended:
                if let start { draw(start, current, true) }
                start = nil
            case .failed, .cancelled:
                start = nil
            default: break
            }
        }
    }
}

struct PhotoInk {
    let size: CGSize
    static let orange = Color(red: 1, green: 0.48, blue: 0.12)
    static let green = Color(red: 0.08, green: 0.54, blue: 0.34)
    private static let badge = Color(red: 0.75, green: 0.29, blue: 0.035)

    func normalized(_ point: CGPoint) -> CGPoint {
        CGPoint(x: min(1, max(0, point.x / max(size.width, 1))),
                y: min(1, max(0, point.y / max(size.height, 1))))
    }

    private func scaled(_ rect: CGRect) -> CGRect {
        rect.applying(.init(scaleX: size.width, y: size.height))
    }

    func frame(_ mark: PhotoMark, mode: PhotoGuideCanvas.Mode) -> CGRect {
        let original = scaled(mark.box)
        if mode == .layout, let destination = mark.destination {
            let x = destination.x * size.width, y = destination.y * size.height
            return CGRect(x: x - 15, y: y - 15, width: 30, height: 30)
        }
        let width = max(original.width + 4, 16), height = max(original.height + 4, 16)
        return CGRect(x: original.midX - width / 2, y: original.midY - height / 2, width: width, height: height)
            .intersection(CGRect(origin: .zero, size: size).insetBy(dx: 2.6, dy: 2.6))
    }

    func drawArea(_ area: CGRect, in context: inout GraphicsContext) {
        let path = Path(roundedRect: scaled(area), cornerRadius: 10)
        context.fill(path, with: .color(.white.opacity(0.23)))
        stroke(path, color: .init(red: 0.22, green: 0.4, blue: 0.75), width: 2, dash: [6, 4], in: &context)
    }

    func draw(_ mark: PhotoMark, mode: PhotoGuideCanvas.Mode, in context: inout GraphicsContext) {
        let rect = frame(mark, mode: mode)
        guard !rect.isEmpty else { return }
        let layout = mode == .layout
        let atTarget = layout && mark.destination != nil
        let finished = mark.done && !layout
        let color = finished || atTarget ? Self.green : Self.orange
        let outline = Path(ellipseIn: rect)
        stroke(outline, color: color, width: mode == .step ? 3.2 : 2.5, in: &context)
        if mode == .step || mode == .editor, let point = mark.destination {
            drawArrow(from: rect, to: CGPoint(x: point.x * size.width, y: point.y * size.height), in: &context)
        } else if mode == .step, let pointer = pointer(toward: rect) {
            var path = Path()
            path.move(to: pointer.start)
            path.addLine(to: pointer.tip)
            let angle = atan2(pointer.tip.y - pointer.start.y, pointer.tip.x - pointer.start.x)
            for a in [angle - 0.60, angle + 0.60] {
                path.move(to: pointer.tip)
                path.addLine(to: CGPoint(x: pointer.tip.x - cos(a) * 10, y: pointer.tip.y - sin(a) * 10))
            }
            stroke(path, color: Self.orange, width: 3.5, in: &context)
        }
    }

    /// An inward pointer identifies an object to check. It has no landing ring.
    /// Pick the longest visible approach so even an object at the edge can be found.
    func pointer(toward rect: CGRect) -> (start: CGPoint, tip: CGPoint)? {
        guard !rect.isEmpty else { return nil }
        var best: (start: CGPoint, tip: CGPoint)?
        var mostRoom: CGFloat = 0
        let center = CGPoint(x: rect.midX, y: rect.midY)
        for i in [5, 7, 3, 1, 4, 0, 6, 2] {
            let angle = CGFloat(i) * .pi / 4
            let dx = cos(angle), dy = sin(angle)
            let edge = 1 / hypot(dx / (rect.width / 2), dy / (rect.height / 2)) + 5
            let tip = CGPoint(x: center.x + dx * edge, y: center.y + dy * edge)
            let roomX = abs(dx) < 0.01 ? CGFloat.infinity : ((dx > 0 ? size.width - 11 : 11) - tip.x) / dx
            let roomY = abs(dy) < 0.01 ? CGFloat.infinity : ((dy > 0 ? size.height - 11 : 11) - tip.y) / dy
            let room = min(41, roomX, roomY)
            guard room >= 14, room > mostRoom else { continue }
            best = (.init(x: tip.x + dx * room, y: tip.y + dy * room), tip)
            mostRoom = room
        }
        return best
    }

    /// Put labels above every outline. Adjacent small objects often share one
    /// corner, so try the remaining quadrants before allowing overlap.
    func numberCenters(_ marks: [PhotoMark], mode: PhotoGuideCanvas.Mode) -> [CGPoint] {
        var placed = [CGPoint]()
        for mark in marks {
            let rect = frame(mark, mode: mode)
            let target = mode == .layout && mark.destination != nil
            var candidates = target ? [CGPoint(x: rect.midX, y: rect.midY)] : []
            for side in [CGPoint(x: -0.35, y: -0.35), .init(x: 0.35, y: -0.35),
                         .init(x: -0.35, y: 0.35), .init(x: 0.35, y: 0.35),
                         .init(x: 0, y: -0.50), .init(x: 0, y: 0.50),
                         .init(x: -0.50, y: 0), .init(x: 0.50, y: 0)] {
                let x = rect.midX + side.x * max(24, rect.width)
                let y = rect.midY + side.y * max(24, rect.height)
                candidates.append(CGPoint(x: max(12, min(size.width - 12, x)), y: max(12, min(size.height - 12, y))))
            }
            var chosen = candidates[0]
            var best: CGFloat = -1
            for point in candidates {
                let distance = placed.map { hypot($0.x - point.x, $0.y - point.y) }.min() ?? 23
                if distance > best { chosen = point; best = distance }
                if distance >= 23 { break }
            }
            placed.append(chosen)
        }
        return placed
    }

    func drawNumbers(_ marks: [PhotoMark], mode: PhotoGuideCanvas.Mode, in context: inout GraphicsContext) {
        for (mark, center) in zip(marks, numberCenters(marks, mode: mode)) {
            let green = mode == .layout ? mark.destination != nil : mark.done
            let disk = Path(ellipseIn: CGRect(x: center.x - 10, y: center.y - 10, width: 20, height: 20))
            context.fill(disk, with: .color(green ? Self.green : Self.badge))
            context.stroke(disk, with: .color(.white), lineWidth: 1.7)
            let label = Text(String(mark.number)).font(.system(size: mark.number < 100 ? 11 : 9, weight: .heavy, design: .rounded)).foregroundStyle(.white)
            context.draw(label, at: center)
        }
    }

    private func stroke(_ path: Path, color: Color, width: CGFloat, dash: [CGFloat] = [], in context: inout GraphicsContext) {
        context.stroke(path, with: .color(.white), style: .init(lineWidth: width + 2.8, lineCap: .round, lineJoin: .round, dash: dash))
        context.stroke(path, with: .color(color), style: .init(lineWidth: width, lineCap: .round, lineJoin: .round, dash: dash))
    }

    private func drawArrow(from source: CGRect, to point: CGPoint, in context: inout GraphicsContext) {
        let start = CGPoint(x: source.midX, y: source.midY)
        let dx = point.x - start.x, dy = point.y - start.y
        let distance = max(1, hypot(dx, dy))
        let bend = (dx < 0 ? 1.0 : -1.0) * min(46, max(22, distance * 0.21))
        let control = CGPoint(x: min(size.width - 12, max(12, start.x + dx / 2 - dy / distance * bend)),
                              y: min(size.height - 12, max(12, start.y + dy / 2 + dx / distance * bend)))
        let theta = atan2(control.y - start.y, control.x - start.x)
        let reach = 1 / hypot(cos(theta) / (source.width / 2), sin(theta) / (source.height / 2)) + 3
        let origin = CGPoint(x: start.x + cos(theta) * reach, y: start.y + sin(theta) * reach)
        let angle = atan2(point.y - control.y, point.x - control.x)
        let radius = max(7, min(14, distance * 0.13))
        let end = CGPoint(x: point.x - cos(angle) * (radius + 1), y: point.y - sin(angle) * (radius + 1))
        let landing = Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2))
        context.fill(landing, with: .color(Self.green.opacity(0.22)))
        stroke(landing, color: Self.green, width: 2.2, dash: [4, 4], in: &context)
        var arrow = Path()
        arrow.move(to: origin)
        arrow.addQuadCurve(to: end, control: control)
        let length = min(12, max(7, distance * 0.13))
        let spread: CGFloat = 0.62
        for direction in [angle + spread, angle - spread] {
            arrow.move(to: end)
            arrow.addLine(to: CGPoint(x: end.x - cos(direction) * length, y: end.y - sin(direction) * length))
        }
        stroke(arrow, color: Self.green, width: 3.8, in: &context)
    }
}

struct PhotoZoomView: View {
    let data: Data
    let marks: [PhotoMark]
    let mode: PhotoGuideCanvas.Mode
    let clearArea: CGRect?
    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1
    var initiallyHidden = false
    @State private var hidden = false

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                ScrollView([.horizontal, .vertical]) {
                    PhotoGuideCanvas(data: data, marks: marks, mode: hidden ? .original : mode,
                                     clearArea: clearArea, maximumHeight: proxy.size.height * scale)
                        .frame(width: proxy.size.width * scale, height: proxy.size.height * scale)
                }
            }
            .background(NestStyle.canvas)
            .navigationTitle("查看照片").navigationBarTitleDisplayMode(.inline)
            .onAppear { hidden = initiallyHidden }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
                ToolbarItemGroup(placement: .bottomBar) {
                    Button("缩小", systemImage: "minus.magnifyingglass") { scale = max(1, scale - 0.5) }.disabled(scale <= 1)
                    Button(Double(scale).formatted(.percent)) { scale = 1 }
                    Button("放大", systemImage: "plus.magnifyingglass") { scale = min(3, scale + 0.5) }.disabled(scale >= 3)
                    Spacer()
                    Button(hidden ? "显示标记" : "隐藏标记", systemImage: hidden ? "eye" : "eye.slash") { hidden.toggle() }
                }
            }
        }
    }
}
