import SwiftUI

struct WardrobeFrontView: View {
    let furniture: FurniturePlacement
    @Binding var selection: StorageSlot?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .caption) private var cabinetHeight: CGFloat = 215
    @State private var openZones: Set<Zone> = []
    private var selectedSlot: Slot? { Slot.allCases.first { $0.storage == selection } }

    private func location(_ slot: Slot) -> String {
        let area = slot.zone == .shared ? "左侧衣区" : "右侧层架区"
        return area + " · " + furniture.title(for: slot.storage)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("收纳格位")
                    .font(.system(.headline, design: .rounded))
                    .foregroundStyle(NestStyle.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("wardrobe-front-example")
                Text("点柜门，查看里面的格位")
                    .font(.subheadline)
                    .foregroundStyle(NestStyle.muted)
            }

            cabinet
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 11)
                .background {
                    ZStack(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 20)
                            .fill(NestStyle.accent.opacity(0.09).gradient)
                        Ellipse()
                            .fill(Palette.shadow.opacity(0.16))
                            .frame(height: 8)
                            .blur(radius: 5)
                            .padding(.horizontal, 30)
                            .padding(.bottom, 8)
                    }
                    .accessibilityHidden(true)
                }

            HStack(spacing: 6) {
                ForEach(Door.allCases) { door in
                    doorControl(door)
                }
            }

            if let selectedSlot {
                Label(location(selectedSlot), systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(NestStyle.ink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(NestStyle.moss.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityLabel("已选格位：\(location(selectedSlot))")
                    .accessibilityIdentifier("wardrobe-selected-location")
            }
        }
        .padding(14)
        .frame(maxWidth: 540)
        .onChange(of: selection, initial: true) { _, _ in
            if let selectedSlot { openZones.insert(selectedSlot.zone) }
        }
        .background(NestStyle.paper, in: RoundedRectangle(cornerRadius: 22))
        .overlay {
            RoundedRectangle(cornerRadius: 22)
                .strokeBorder(NestStyle.ink.opacity(0.10), lineWidth: 1)
                .allowsHitTesting(false)
        }
    }

    private var cabinet: some View {
        VStack(spacing: 0) {
            rail(height: 8)
            GeometryReader { geometry in
                let inset: CGFloat = 5
                let gap: CGFloat = 4
                let doorWidth = max(0, (geometry.size.width - 2 * inset - 2 * gap) / 3)

                ZStack {
                    HStack(spacing: gap) {
                        sharedInterior.frame(width: 2 * doorWidth + gap)
                        shelfInterior.frame(width: doorWidth)
                    }
                    .padding(.horizontal, inset)
                    .padding(.vertical, 3)
                    .background(Palette.frame)

                    HStack(spacing: gap) {
                        ForEach(Door.allCases) { door in
                            visualDoor(door)
                                .frame(width: doorWidth)
                        }
                    }
                    .padding(.horizontal, inset)
                    .padding(.vertical, 3)
                }
            }
            .frame(height: cabinetHeight)

            rail(height: 7)
            HStack {
                foot
                Spacer()
                foot
            }
            .padding(.horizontal, 14)
            .accessibilityHidden(true)
        }
        .frame(maxWidth: 400)
    }

    private var sharedInterior: some View {
        ZStack {
            interiorSurface
            if openZones.contains(.shared) {
                VStack(spacing: 0) {
                    slotButton(.top, symbol: "tray")
                        .frame(height: max(48, cabinetHeight * 0.25))
                    shelfEdge
                    slotButton(.hang, symbol: "hanger")
                        .overlay(alignment: .top) {
                            Capsule()
                                .fill(Palette.hardware.gradient)
                                .frame(height: 4)
                                .padding(.horizontal, 15)
                                .padding(.top, 13)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                }
            }
        }
    }

    private var shelfInterior: some View {
        ZStack {
            interiorSurface
            if openZones.contains(.shelves) {
                VStack(spacing: 0) {
                    slotButton(.first, symbol: nil)
                    shelfEdge
                    slotButton(.second, symbol: nil)
                    shelfEdge
                    slotButton(.third, symbol: nil)
                }
            }
        }
    }

    private var interiorSurface: some View {
        ZStack {
            LinearGradient(colors: [Palette.inset, Palette.wood, Palette.paleWood], startPoint: .top, endPoint: .bottomTrailing)
            WardrobeGrain(orientation: .vertical, color: Palette.frame.opacity(0.12))
        }
        .accessibilityHidden(true)
    }

    private var shelfEdge: some View {
        Rectangle()
            .fill(LinearGradient(colors: [Palette.paleWood, Palette.trim, Palette.frame], startPoint: .top, endPoint: .bottom))
            .frame(height: 5)
            .shadow(color: Palette.shadow.opacity(0.36), radius: 2, y: 2)
            .accessibilityHidden(true)
    }

    private var foot: some View {
        RoundedRectangle(cornerRadius: 2)
            .fill(Palette.frame.gradient)
            .frame(width: 13, height: 7)
    }

    private func rail(height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(LinearGradient(colors: [Palette.paleWood, Palette.trim, Palette.frame], startPoint: .top, endPoint: .bottom))
            .frame(height: height)
            .overlay {
                WardrobeGrain(orientation: .horizontal, color: Palette.frame.opacity(0.15))
                    .allowsHitTesting(false)
            }
            .accessibilityHidden(true)
    }

    private func visualDoor(_ door: Door) -> some View {
        let isOpen = openZones.contains(door.zone)
        return Button { toggle(door.zone) } label: {
            WardrobeDoorPanel(handleOnLeading: door == .middle)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .rotation3DEffect(.degrees(isOpen && !reduceMotion ? (door == .middle ? 84 : -84) : 0),
                          axis: (x: 0, y: 1, z: 0), anchor: door == .middle ? .trailing : .leading, perspective: 0.24)
        .opacity(isOpen ? 0 : 1)
        .allowsHitTesting(!isOpen)
        .accessibilityHidden(true)
    }

    private func doorControl(_ door: Door) -> some View {
        let isOpen = openZones.contains(door.zone)
        return Button { toggle(door.zone) } label: {
            VStack(spacing: 3) {
                Text(door.title)
                    .font(.subheadline.weight(.semibold))
                Text(isOpen ? "已打开" : "已关闭")
                    .font(.caption2)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 3)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, minHeight: 44)
            .foregroundStyle(NestStyle.ink)
            .background(isOpen ? NestStyle.accent.opacity(0.19) : NestStyle.canvas, in: RoundedRectangle(cornerRadius: 11))
            .contentShape(Rectangle())
        }
        .buttonStyle(NestSpringButton())
        .accessibilityLabel(door.title)
        .accessibilityValue(isOpen ? "已打开" : "已关闭")
        .accessibilityHint(door.zone == .shared ? "左门和中门共用一个区域" : "打开右侧层架区")
        .accessibilityIdentifier("wardrobe-door-\(door.rawValue)")
    }

    private func slotButton(_ slot: Slot, symbol: String?) -> some View {
        let isSelected = selectedSlot == slot
        return Button {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) {
                selection = slot.storage
            }
        } label: {
            VStack(spacing: 3) {
                if let icon = isSelected ? "checkmark.circle.fill" : symbol {
                    Image(systemName: icon).font(.caption.weight(.semibold)).accessibilityHidden(true)
                }
                Text(furniture.title(for: slot.storage))
                    .font(.caption.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(Palette.slotLabel)
            .padding(.horizontal, 2)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, minHeight: 44, maxHeight: .infinity)
            .background {
                RoundedRectangle(cornerRadius: 5)
                    .fill(isSelected ? Palette.selection : .white.opacity(0.18))
                    .overlay {
                        RoundedRectangle(cornerRadius: 5)
                            .strokeBorder(isSelected ? Palette.hardware : .clear, lineWidth: 1.5)
                    }
                    .padding(4)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(NestSpringButton())
        .accessibilityLabel(location(slot))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("wardrobe-slot-\(slot.rawValue)")
    }

    private func toggle(_ zone: Zone) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.30)) {
            if openZones.remove(zone) != nil {
                if selectedSlot?.zone == zone { selection = nil }
            } else {
                openZones.insert(zone)
            }
        }
    }

    private enum Zone: Hashable { case shared, shelves }

    private enum Door: String, CaseIterable, Identifiable {
        case left, middle, right

        var id: Self { self }
        var zone: Zone { self == .right ? .shelves : .shared }

        var title: String {
            switch self {
            case .left: "左门"
            case .middle: "中门"
            case .right: "右门"
            }
        }
    }

    private enum Slot: String, CaseIterable {
        case top, hang
        case first = "right-1"
        case second = "right-2"
        case third = "right-3"

        var storage: StorageSlot {
            switch self {
            case .top: .wardrobeTop
            case .hang: .wardrobeHanging
            case .first: .wardrobeShelf1
            case .second: .wardrobeShelf2
            case .third: .wardrobeShelf3
            }
        }

        var zone: Zone { self == .top || self == .hang ? .shared : .shelves }
    }
}

private struct WardrobeDoorPanel: View {
    let handleOnLeading: Bool

    var body: some View {
        let panel = RoundedRectangle(cornerRadius: 5)
        panel
            .fill(LinearGradient(colors: [Palette.lacquerLight, Palette.lacquer, Palette.paleWood],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                WardrobeGrain(orientation: .vertical, color: Palette.trim.opacity(0.17))
                    .clipShape(panel)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 4)
                    .strokeBorder(Palette.trim.opacity(0.48), lineWidth: 1)
                    .padding(7)
            }
            .overlay {
                panel.strokeBorder(.white.opacity(0.66), lineWidth: 1)
            }
            .overlay(alignment: handleOnLeading ? .leading : .trailing) {
                Capsule()
                    .fill(Palette.hardware.gradient)
                    .frame(width: 4, height: 22)
                    .overlay {
                        Capsule()
                            .fill(Palette.paleWood.opacity(0.72))
                            .frame(width: 1, height: 16)
                    }
                    .shadow(color: Palette.shadow.opacity(0.40), radius: 1.5, x: 1, y: 2)
                    .padding(.horizontal, 12)
            }
            .shadow(color: Palette.shadow.opacity(0.2), radius: 2, x: 1, y: 1)
    }
}

private struct WardrobeGrain: View {
    let orientation: Axis
    let color: Color

    var body: some View {
        Canvas { context, size in
            let width = orientation == .vertical ? size.width : size.height
            let length = orientation == .vertical ? size.height : size.width
            func point(_ offset: CGFloat, _ run: CGFloat) -> CGPoint {
                orientation == .vertical ? CGPoint(x: offset, y: run) : CGPoint(x: run, y: offset)
            }
            var lines = Path()
            for index in 1...7 {
                let offset = width * CGFloat(index) / 8
                let ripple = (index.isMultiple(of: 2) ? -1 : 1) * min(CGFloat(3), width * 0.045)
                lines.move(to: point(offset, 0))
                lines.addCurve(to: point(offset - ripple / 2, length),
                               control1: point(offset + 2 * ripple, length * 0.37),
                               control2: point(offset - ripple, length * 0.76))
            }
            context.stroke(lines, with: .color(color), lineWidth: 0.6)
        }
        .accessibilityHidden(true)
    }
}

private enum Palette {
    // The wood and selection surfaces stay light in both appearances.
    static let slotLabel = Color(red: 0.25, green: 0.15, blue: 0.09)
    static let shadow = Color(red: 0.32, green: 0.21, blue: 0.13)
    static let frame = Color(red: 0.55, green: 0.39, blue: 0.25)
    static let hardware = Color(red: 0.51, green: 0.36, blue: 0.22)
    static let trim = Color(red: 0.72, green: 0.56, blue: 0.37)
    static let inset = Color(red: 0.72, green: 0.54, blue: 0.37)
    static let wood = Color(red: 0.81, green: 0.67, blue: 0.50)
    static let paleWood = Color(red: 0.91, green: 0.81, blue: 0.66)
    static let lacquer = Color(red: 0.97, green: 0.91, blue: 0.79)
    static let lacquerLight = Color(red: 0.99, green: 0.96, blue: 0.89)
    static let selection = Color(red: 0.99, green: 0.83, blue: 0.58)
}
