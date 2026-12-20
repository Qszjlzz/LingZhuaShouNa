import SwiftUI
import UIKit

/// The warm orange starts or saves a journey. Green confirms a step.
struct OrganizingActionButton: ButtonStyle {
    var confirms = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16).padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(confirms ? NestStyle.onAccent : NestStyle.adaptive(light: 0x382012, dark: 0x3c2113))
            .background(confirms ? NestStyle.actionFill : NestStyle.adaptive(light: 0xf3a261, dark: 0xf4b178), in: Capsule())
            .opacity(enabled ? (configuration.isPressed ? 0.78 : 1) : 0.45)
    }
}

/// A diagram must never move an unverified object or imply an unrecorded location.
enum OrganizingIllustratedPlacement: Equatable {
    case surface(OrganizingPosition)
    case container(OrganizingPosition)
    case stays
    case unspecified
    case check

    init(_ stage: OrganizingStage) {
        if stage.needsReview { self = .check }
        else if stage.wantsPlacement { self = .unspecified }
        else if stage.position.needsConfirmation { self = .container(stage.position) }
        else if let point = stage.destination { self = .surface(PhotoLayout.zone(point)) }
        else if OrganizingPosition.visible.contains(stage.position) { self = .surface(stage.position) }
        else { self = .stays }
    }

    var positioned: Bool {
        switch self {
        case .surface, .container: true
        case .stays, .unspecified, .check: false
        }
    }

    var caption: String {
        switch self {
        case .surface(let position), .container(let position): position.shortName
        case .stays: "留在原处"
        case .unspecified: "待选位置"
        case .check: "核对物品"
        }
    }
}

private extension OrganizingGroup {
    var diagramTint: Color {
        switch self {
        case .study, .storage: NestStyle.apricot
        case .equipment, .drinks: NestStyle.adaptive(light: 0xe1ebee, dark: 0x354952)
        case .care, .clothes: NestStyle.lilac
        case .plants, .daily: NestStyle.leaf
        case .bin, .sorting, .other: NestStyle.sand
        }
    }
}

/// Reuse individual illustrations only on the step they actually describe.
struct OrganizingObjectArt: View {
    let stage: OrganizingStage
    var compact = false

    private var illustration: String? {
        if stage.title.contains("笔记本"), stage.group == .study { return "Item-notebook" }
        if stage.title.contains("纸巾") { return "ArrangementEssentials" }
        if stage.title.contains("耳机") { return "Item-headphones" }
        if stage.group == .drinks, stage.title.contains("杯") { return "Item-cup" }
        switch stage.group {
        case .study: return stage.title == "笔" || stage.title == "纸张" ? nil : "ArrangementBooks"
        case .daily where stage.title == OrganizingGroup.daily.rawValue: return "ArrangementEssentials"
        case .care: return "ArrangementCare"
        case .clothes: return "Item-shirt"
        case .storage: return "Item-box"
        default: return nil
        }
    }

    private var symbol: String {
        switch stage.title {
        case "手机": "iphone"
        case "显示屏": "display"
        case "键盘": "keyboard"
        case "鼠标": "computermouse"
        case "笔": "pencil"
        case "纸张": "doc.text"
        case "线缆": "cable.connector"
        default: stage.group.symbol
        }
    }

    var body: some View {
        Group {
            if let illustration {
                Image(illustration).resizable().scaledToFit()
            } else {
                Image(systemName: symbol).font(.system(size: compact ? 24 : 34, weight: .medium))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(NestStyle.ink)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Bounding boxes are normalized to the upright photo, as in PhotoGuideCanvas.
enum OrganizingDetailPhoto {
    static func cropRect(_ box: CGRect, pixels: CGSize) -> CGRect? {
        guard pixels.width > 0, pixels.height > 0, !box.isEmpty else { return nil }
        let bounds = CGRect(origin: .zero, size: pixels)
        let region = box.applying(.init(scaleX: pixels.width, y: pixels.height)).intersection(bounds)
        guard !region.isEmpty else { return nil }
        let inset = max(region.width, region.height) * 0.08
        return region.insetBy(dx: -inset, dy: -inset).integral.intersection(bounds)
    }

    static func crop(_ data: Data, box: CGRect?) -> UIImage? {
        guard let box, let source = LibraryImageData.thumbnail(data, maxPixel: 1200)?.cgImage,
              let rect = cropRect(box, pixels: CGSize(width: source.width, height: source.height)),
              let detail = source.cropping(to: rect) else { return nil }
        return UIImage(cgImage: detail)
    }
}

/// A single illustration for the current action, with the focus and destination kept distinct.
struct OrganizingStepIllustration: View {
    let stage: OrganizingStage
    let kind: OrganizingKind
    let image: Data
    let shelf: VerifiedShelf?
    @State private var detail: UIImage?
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let placement = OrganizingIllustratedPlacement(stage)
        let destination = placement == .container(.shelf) ? shelf?.diagramTitle ?? placement.caption : placement.caption
        let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            Group {
                if let detail {
                    Image(uiImage: detail).resizable().scaledToFit()
                        .frame(maxWidth: 108, maxHeight: 82)
                        .clipShape(.rect(cornerRadius: 12))
                        .accessibilityHidden(true)
                } else {
                    OrganizingObjectArt(stage: stage)
                        .frame(width: 58, height: 53)
                        .frame(width: 76, height: 76)
                        .background(stage.group.diagramTint, in: .rect(cornerRadius: 17))
                }
            }
            .onChange(of: stage.photograph?.box, initial: true) { _, box in
                detail = OrganizingDetailPhoto.crop(image, box: box)
            }
            .onChange(of: stage.photograph?.photo) { _, _ in
                detail = OrganizingDetailPhoto.crop(image, box: stage.photograph?.box)
            }
            Image(systemName: placement.positioned ? (type.isAccessibilitySize ? "arrow.down" : "arrow.right")
                  : placement == .stays ? "equal" : "ellipsis")
                .font(.title3.weight(.semibold)).foregroundStyle(NestStyle.gold)
            VStack(spacing: 5) {
                switch placement {
                case .surface(let position):
                    smallSurface(selected: position)
                case .container(let position):
                    if position == .shelf, let shelf {
                        OrganizingShelfDiagram(slot: shelf).frame(maxWidth: 124).frame(height: 62)
                    } else {
                        smallContainer(position)
                    }
                case .stays, .unspecified, .check:
                    Image(systemName: placement == .stays ? "pin.circle" : placement == .check
                          ? "viewfinder" : "plus.viewfinder")
                        .font(.system(size: 29, weight: .medium))
                        .foregroundStyle(NestStyle.muted)
                        .frame(height: 46)
                }
                Text(destination)
                    .font(.caption.weight(.semibold)).foregroundStyle(NestStyle.ink)
                    .multilineTextAlignment(.center)
            }.frame(maxWidth: type.isAccessibilitySize ? .infinity : 150)
        }
        .frame(maxWidth: .infinity)
        .padding(11)
        .background(NestStyle.wash, in: .rect(cornerRadius: 17))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("摆放图解，\(stage.title)，\(destination)")
        .accessibilityIdentifier(stage.destination != nil && placement.positioned ? "guide-arrow" : "organizing-step-illustration")
    }

    private func smallSurface(selected: OrganizingPosition) -> some View {
        VStack(spacing: 3) {
            ForEach(0..<2) { row in
                HStack(spacing: 3) {
                    ForEach(Array(OrganizingPosition.visible[(row * 2)..<(row * 2 + 2)])) { position in
                        let isSelected = position == selected
                        RoundedRectangle(cornerRadius: 5)
                            .fill(isSelected ? stage.group.diagramTint : NestStyle.paper)
                            .overlay {
                                if isSelected {
                                    Image(systemName: "mappin.circle.fill").font(.subheadline.weight(.bold))
                                        .symbolRenderingMode(.palette).foregroundStyle(NestStyle.onAccent, NestStyle.moss)
                                }
                            }
                    }
                }
            }
        }
        .padding(5).frame(maxWidth: 124).frame(height: 62)
        .background(NestStyle.wood, in: .rect(cornerRadius: 9))
        .overlay(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 1).fill(NestStyle.woodEdge).frame(height: 2).padding(.horizontal, 6)
        }
    }

    private func smallContainer(_ position: OrganizingPosition) -> some View {
        let icon: String = switch position {
        case .drawer: "tray"
        case .tray: "shippingbox"
        case .shelf: "square.split.2x2"
        case .hanging: "hanger"
        default: kind == .desk ? "table.furniture" : "cabinet"
        }
        return Image(systemName: icon).font(.title2.weight(.medium))
            .foregroundStyle(NestStyle.ink)
            .frame(width: 95, height: 47)
            .background(stage.group.diagramTint, in: .rect(cornerRadius: 10))
    }
}

private extension VerifiedShelf {
    var diagramTitle: String { "上数第 \(level) 层 · 左起第 \(column) 格" }
}

/// Only the chosen level has confirmed subdivisions.
private struct OrganizingShelfDiagram: View {
    let slot: VerifiedShelf

    var body: some View {
        Canvas { context, size in
            let h = size.height / CGFloat(slot.levels)
            let w = size.width / CGFloat(slot.columns)
            let gap = min(1.5, min(h, w) * 0.12)
            for row in 0..<slot.levels {
                let current = row + 1 == slot.level
                for col in 0..<(current ? slot.columns : 1) {
                    let rect = CGRect(x: CGFloat(col) * w, y: CGFloat(row) * h,
                                      width: current ? w : size.width, height: h).insetBy(dx: gap, dy: gap)
                    let chosen = current && col + 1 == slot.column
                    context.fill(Path(roundedRect: rect, cornerRadius: min(4, min(w, h) / 5)),
                                 with: .color(chosen ? NestStyle.moss : NestStyle.paper))
                }
            }
        }.padding(4).background(NestStyle.wood, in: .rect(cornerRadius: 9))
    }
}

/// Each view of a surface uses only coordinates measured on that photograph.
struct OrganizingPicturePlan {
    struct Item: Identifiable {
        let stage: OrganizingStage
        let placement: OrganizingIllustratedPlacement
        var id: UUID { stage.id }
        var angle: OrganizingPhoto { stage.photograph?.photo ?? .original }
        var point: CGPoint? {
            switch placement {
            case .stays:
                guard let box = stage.photograph?.box else { return nil }
                return CGPoint(x: box.midX, y: box.midY)
            case .surface(let position):
                if let target = stage.destination { return target }
                return CGPoint(x: position == .leftBack || position == .leftFront ? 0.25 : 0.75,
                               y: position == .leftBack || position == .rightBack ? 0.42 : 0.82)
            default: return nil
            }
        }

        func caption(shelf: VerifiedShelf?) -> String {
            if placement == .container(.shelf), let shelf { return shelf.diagramTitle }
            if placement == .stays { return "原位" }
            return placement.caption
        }
    }

    let items: [Item]
    let omitted: Int

    init(_ session: OrganizingSession, completedOnly: Bool) {
        let stages = session.stages.filter { !completedOnly || $0.status == .done }
        items = stages.compactMap { stage in
            let placement = OrganizingIllustratedPlacement(stage)
            if placement == .stays {
                guard let observation = stage.photograph, let box = observation.box,
                      !box.isEmpty, PhotoLayout.bounds.contains(box) else { return nil }
            } else if !placement.positioned { return nil }
            return Item(stage: stage, placement: placement)
        }
        omitted = stages.count - items.count
    }

    func surface(_ angle: OrganizingPhoto) -> [Item] {
        items.filter { $0.angle == angle && $0.point != nil }
    }

    var stored: [Item] { items.filter { $0.point == nil } }

    /// Separate neighbouring pictures without reversing their order or moving a picture
    /// across the middle of the surface. Keep the more precise ring on the actual photo.
    static func centers(_ ordered: [CGFloat], width: CGFloat, cell: CGFloat) -> [CGFloat]? {
        guard !ordered.isEmpty, width > 0, cell > 0, cell * CGFloat(ordered.count) <= width else { return nil }
        var centers: [CGFloat] = []
        for (index, x) in ordered.enumerated() {
            let edge = cell / 2
            let lower = max((centers.last ?? -edge) + cell, x < 0.5 ? edge : width / 2)
            let upper = min(width - edge - CGFloat(ordered.count - index - 1) * cell, x < 0.5 ? width / 2 : width - edge)
            guard lower <= upper else { return nil }
            centers.append(min(upper, max(lower, x * width)))
        }
        return centers
    }
}

/// A local illustration. Only separate, user-selected photos can act as a finish photo.
struct OrganizingPlacementPicture: View {
    typealias Item = OrganizingPicturePlan.Item
    let session: OrganizingSession
    let original: Data
    let completedOnly: Bool
    @Environment(\.dynamicTypeSize) private var type
    @State private var first: CGImage?
    @State private var extra: CGImage?
    @State private var available: CGFloat = 0
    @ScaledMetric(relativeTo: .caption) private var cell: CGFloat = 78

    var body: some View {
        let plan = OrganizingPicturePlan(session, completedOnly: completedOnly)
        VStack(alignment: .leading, spacing: 10) {
            if plan.items.isEmpty {
                Label(completedOnly ? "还没有记录摆放位置" : "核对物品并选好去处后，就能看到摆法。", systemImage: "mappin.and.ellipse")
                    .font(.subheadline)
                    .frame(maxWidth: .infinity, minHeight: 64)
                    .padding(12).background(NestStyle.wash, in: .rect(cornerRadius: 15))
            } else {
                let main = plan.surface(.original)
                let supplement = plan.surface(.supplement)
                if !main.isEmpty { board(main, angle: supplement.isEmpty ? nil : "原照") }
                if !supplement.isEmpty { board(supplement, angle: "补拍") }
                if !plan.stored.isEmpty { entries(plan.stored) }
                if plan.omitted > 0 {
                    Text(completedOnly ? "另有 \(plan.omitted) \(session.unitName)未记录位置" : "图中只显示已知位置的物品")
                        .font(.caption).foregroundStyle(NestStyle.muted)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { available = $0 }
        .onChange(of: original, initial: true) { _, value in
            first = LibraryImageData.thumbnail(value, maxPixel: 980)?.cgImage
        }
        .onChange(of: session.supplement, initial: true) { _, value in
            extra = value.flatMap { LibraryImageData.thumbnail($0, maxPixel: 980)?.cgImage }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenLayout(plan))
        .accessibilityIdentifier("organizing-placement-picture")
    }

    private func spokenLayout(_ plan: OrganizingPicturePlan) -> String {
        if plan.items.isEmpty { return "摆放示意，还没有记录摆放位置" }
        return "摆放示意。" + plan.items.map { item in
            (item.angle == .supplement ? "补拍，" : "") + item.stage.title + "，" + item.caption(shelf: session.shelfSlot)
        }.joined(separator: "。")
    }

    private func row(_ items: [Item], front: Bool) -> [Item] {
        items.filter { item in
            guard let p = item.point else { return false }
            return [OrganizingPosition.leftFront, .rightFront].contains(PhotoLayout.zone(p)) == front
        }.sorted { ($0.point?.x ?? 0) < ($1.point?.x ?? 0) }
    }

    private func centers(_ items: [Item]) -> [CGFloat]? {
        if items.isEmpty { return [] }
        return OrganizingPicturePlan.centers(items.compactMap { $0.point?.x }, width: available - 16, cell: cell)
    }

    @ViewBuilder private func board(_ items: [Item], angle: String?) -> some View {
        let back = row(items, front: false)
        let front = row(items, front: true)
        VStack(alignment: .leading, spacing: 6) {
            if let angle { Text(angle).font(.caption.weight(.medium)).foregroundStyle(NestStyle.muted) }
            if !type.isAccessibilitySize, items.contains(where: { $0.placement.positioned }),
               let upper = centers(back), let lower = centers(front) {
                VStack(spacing: 4) {
                    band(back, centers: upper)
                    Divider().overlay(NestStyle.woodEdge.opacity(0.65))
                    band(front, centers: lower)
                }
                .padding(8)
                .background(LinearGradient(colors: [NestStyle.wood.opacity(0.68), NestStyle.wood],
                                           startPoint: .top, endPoint: .bottom), in: .rect(cornerRadius: 15))
                .padding(.bottom, 4)
                .background(NestStyle.woodEdge, in: .rect(cornerRadius: 15))
            } else { entries(items) }
        }
    }

    private func band(_ items: [Item], centers: [CGFloat]) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                let stationary = item.placement == .stays
                VStack(spacing: 3) {
                    miniature(item)
                    Text(item.stage.title).font(.caption.weight(.semibold)).lineLimit(1)
                    Text(item.caption(shelf: session.shelfSlot)).font(.caption2)
                        .foregroundStyle(stationary ? NestStyle.muted : NestStyle.actionTint)
                }
                .frame(width: cell - 5, height: cell * 1.12)
                .background(stationary ? NestStyle.wash : NestStyle.paper, in: .rect(cornerRadius: 12))
                .overlay {
                    if !stationary {
                        RoundedRectangle(cornerRadius: 12).strokeBorder(NestStyle.moss, style: .init(lineWidth: 1.5, dash: [4, 3]))
                    }
                }
                .offset(x: centers[index] - (cell - 5) / 2)
            }
        }.frame(maxWidth: .infinity, minHeight: cell * 1.12, alignment: .leading)
    }

    private func entries(_ items: [Item]) -> some View {
        VStack(spacing: 8) {
            ForEach(items) { item in
                HStack(spacing: 10) {
                    miniature(item)
                    let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 3))
                                                           : AnyLayout(HStackLayout(spacing: 5))
                    layout {
                        Text(item.stage.title).font(.subheadline.weight(.medium))
                        if !type.isAccessibilitySize { Spacer(minLength: 0) }
                        Text(item.caption(shelf: session.shelfSlot)).font(.footnote).foregroundStyle(NestStyle.muted)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    if item.placement == .container(.shelf), let slot = session.shelfSlot, !type.isAccessibilitySize {
                        OrganizingShelfDiagram(slot: slot).frame(width: 62, height: 42)
                    }
                }.padding(9).background(NestStyle.wash, in: .rect(cornerRadius: 12))
            }
        }
    }

    private func miniature(_ item: Item) -> some View {
        let source = item.angle == .supplement ? extra : first
        return Group {
            if let source, let box = item.stage.photograph?.box,
               let rect = OrganizingDetailPhoto.cropRect(box, pixels: CGSize(width: source.width, height: source.height)),
               let crop = source.cropping(to: rect) {
                Image(decorative: crop, scale: 1).resizable().scaledToFit()
                    .clipShape(.rect(cornerRadius: 6))
            } else {
                OrganizingObjectArt(stage: item.stage, compact: true)
            }
        }.frame(width: 54, height: 39)
    }
}

/// Only the header owns the identifier. Fields and actions inside retain their own labels.
struct OrganizingDisclosure<Content: View>: View {
    let title: String
    let identifier: String
    var detail: String? = nil
    @ViewBuilder let content: () -> Content
    @State private var expanded = false
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { expanded.toggle() } label: {
                HStack(spacing: 8) {
                    let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 5))
                                                          : AnyLayout(HStackLayout(spacing: 8))
                    layout {
                        Text(title).multilineTextAlignment(.leading)
                        if let detail {
                            if !type.isAccessibilitySize { Spacer(minLength: 0) }
                            Text(detail).font(.footnote).monospacedDigit().foregroundStyle(NestStyle.muted)
                        }
                    }
                    if detail == nil || type.isAccessibilitySize { Spacer(minLength: 0) }
                    Image(systemName: expanded ? "chevron.down" : "chevron.right").font(.caption.bold())
                        .accessibilityHidden(true)
                }.frame(minHeight: 46).contentShape(.rect)
            }.buttonStyle(.plain).foregroundStyle(NestStyle.cinnamon)
                .accessibilityIdentifier(identifier)
                .accessibilityValue(expanded ? "已展开" : "已收起")
            if expanded { content().padding(.bottom, 8) }
        }
        .padding(.horizontal, 15).padding(.vertical, 6).nestPaperSurface()
    }
}
